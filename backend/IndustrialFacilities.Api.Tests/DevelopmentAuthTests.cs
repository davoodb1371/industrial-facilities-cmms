using System.Net;
using System.Net.Http.Json;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class DevelopmentAuthTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _factory;

    public DevelopmentAuthTests(ApiFactory factory) => _factory = factory;
    [Fact]
    public async Task Local_demo_login_rejects_an_invalid_password()
    {
        using var client = _factory.CreateClient();
        using var response = await client.PostAsJsonAsync(
            "/api/v1/dev-auth/login",
            new { username = "demo-admin", password = "wrong-password" });

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Local_demo_login_issues_a_short_lived_bearer_token_for_the_seeded_tenant()
    {
        using var client = _factory.CreateClient();
        using var response = await client.PostAsJsonAsync(
            "/api/v1/dev-auth/login",
            new { username = "demo-admin", password = "Demo-Only-2026!" });

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var payload = await response.Content.ReadFromJsonAsync<DevelopmentLoginResponse>();
        Assert.NotNull(payload);
        Assert.Equal("Bearer", payload.TokenType);
        Assert.False(string.IsNullOrWhiteSpace(payload.AccessToken));
        Assert.True(payload.ExpiresAtUtc > DateTimeOffset.UtcNow);
        Assert.Equal("demo-admin", payload.Username);
    }

    private sealed record DevelopmentLoginResponse(
        string AccessToken,
        string TokenType,
        DateTimeOffset ExpiresAtUtc,
        string Username);
}
