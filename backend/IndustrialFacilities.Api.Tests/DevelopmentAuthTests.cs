using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using IndustrialFacilities.Api.Features.Development;
using Microsoft.Extensions.DependencyInjection;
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
        var remainingLifetime = payload.ExpiresAtUtc - DateTimeOffset.UtcNow;
        Assert.InRange(remainingLifetime, TimeSpan.FromHours(7), TimeSpan.FromHours(8));
        Assert.Equal("demo-admin", payload.Username);
    }

    private sealed record DevelopmentLoginResponse(
        string AccessToken,
        string TokenType,
        DateTimeOffset ExpiresAtUtc,
        string Username);

    [Fact]
    public async Task Demo_seeder_creates_a_queryable_pump_asset_and_preventive_plan()
    {
        await _factory.ResetDatabaseAsync();

        using (var scope = _factory.Services.CreateScope())
        {
            var seeder = scope.ServiceProvider.GetRequiredService<DevelopmentDemoSeeder>();
            await seeder.SeedAsync();
        }

        var demoTenantId = Guid.Parse("7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001");
        using var client = _factory.CreateAuthenticatedClient(
            demoTenantId,
            ApiFactory.TestUser);

        using var assetsResponse = await client.GetAsync(
            "/api/v1/preventive-maintenance/assets");
        Assert.Equal(HttpStatusCode.OK, assetsResponse.StatusCode);
        var assets = await assetsResponse.Content.ReadFromJsonAsync<List<JsonElement>>();
        Assert.NotNull(assets);
        Assert.Contains(assets, asset =>
            asset.GetProperty("code").GetString() == "P-101" &&
            asset.GetProperty("name").GetString() == "پمپ آب خنک‌کننده P-101");

        using var plansResponse = await client.GetAsync(
            "/api/v1/preventive-maintenance/plans");
        Assert.Equal(HttpStatusCode.OK, plansResponse.StatusCode);
        var plans = await plansResponse.Content.ReadFromJsonAsync<List<JsonElement>>();
        Assert.NotNull(plans);
        Assert.Contains(plans, plan => plan.GetProperty("code").GetString() == "PM-P101-30D");
    }
}
