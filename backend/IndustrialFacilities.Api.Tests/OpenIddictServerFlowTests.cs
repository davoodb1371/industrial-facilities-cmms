using System.Net;
using System.Text.Json;
using Microsoft.Extensions.DependencyInjection;
using IndustrialFacilities.Api.Security;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class OpenIddictServerFlowTests : IClassFixture<OpenIddictServerApiFactory>, IAsyncLifetime
{
    private readonly OpenIddictServerApiFactory _factory;

    public OpenIddictServerFlowTests(OpenIddictServerApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task OIDC_host_registers_tenant_login_endpoint()
    {
        using var client = CreateHttpsClient();
        using var response = await client.GetAsync(
            "/account/login?returnUrl=%2Fconnect%2Fauthorize%3Fclient_id%3Ddaberia-android");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var html = await response.Content.ReadAsStringAsync();
        Assert.Contains("ورود سازمانی", html, StringComparison.Ordinal);
        Assert.Contains("__RequestVerificationToken", html, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Discovery_advertises_authorization_code_refresh_and_s256_pkce()
    {
        using var client = CreateHttpsClient();
        using var response = await client.GetAsync("/.well-known/openid-configuration");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var root = document.RootElement;

        Assert.Equal("https://localhost/", root.GetProperty("issuer").GetString());
        Assert.Contains(
            "https://localhost/connect/authorize",
            root.GetProperty("authorization_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "https://localhost/connect/token",
            root.GetProperty("token_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "https://localhost/connect/revoke",
            root.GetProperty("revocation_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "code",
            root.GetProperty("response_types_supported").EnumerateArray().Select(value => value.GetString()));
        Assert.Contains(
            "authorization_code",
            root.GetProperty("grant_types_supported").EnumerateArray().Select(value => value.GetString()));
        Assert.Contains(
            "refresh_token",
            root.GetProperty("grant_types_supported").EnumerateArray().Select(value => value.GetString()));
        Assert.Contains(
            "S256",
            root.GetProperty("code_challenge_methods_supported").EnumerateArray().Select(value => value.GetString()));
    }

    [Fact]
    public async Task Revocation_endpoint_accepts_public_native_client_and_returns_success_for_unknown_token()
    {
        await SeedClientsAsync();
        using var client = CreateHttpsClient();
        using var content = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["token"] = "not-a-valid-refresh-token",
            ["token_type_hint"] = "refresh_token"
        });

        using var response = await client.PostAsync("/connect/revoke", content);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Authorization_request_requires_pkce_and_redirects_unauthenticated_user_to_tenant_login()
    {
        await SeedClientsAsync();
        using var client = CreateHttpsClient();

        var query = new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = "daberia://oauth2redirect",
            ["scope"] = "openid daberia-api offline_access",
            ["state"] = "test-state",
            ["code_challenge"] = new string('A', 43),
            ["code_challenge_method"] = "S256"
        };
        using var form = new FormUrlEncodedContent(query);
        var authorizationUrl = "/connect/authorize?" + await form.ReadAsStringAsync();

        using var response = await client.GetAsync(authorizationUrl);

        Assert.Equal(HttpStatusCode.Redirect, response.StatusCode);
        Assert.StartsWith(
            "/account/login?returnUrl=",
            response.Headers.Location?.OriginalString,
            StringComparison.Ordinal);
        Assert.DoesNotContain("daberia-android", response.Headers.Location?.OriginalString ?? string.Empty, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Authorization_request_without_pkce_challenge_is_rejected()
    {
        await SeedClientsAsync();
        using var client = CreateHttpsClient();

        var query = new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = "daberia://oauth2redirect",
            ["scope"] = "openid daberia-api",
            ["state"] = "missing-pkce"
        };
        using var form = new FormUrlEncodedContent(query);
        var authorizationUrl = "/connect/authorize?" + await form.ReadAsStringAsync();

        using var response = await client.GetAsync(authorizationUrl);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    private async Task SeedClientsAsync()
    {
        using var scope = _factory.Services.CreateScope();
        await OpenIddictClientSeeder.SeedAsync(scope.ServiceProvider);
    }

    private HttpClient CreateHttpsClient() =>
        _factory.CreateClient(new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost"),
            AllowAutoRedirect = false,
            HandleCookies = true
        });
}
