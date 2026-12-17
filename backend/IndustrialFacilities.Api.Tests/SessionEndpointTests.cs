using System.Net;
using System.Text.Json;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class SessionEndpointTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public SessionEndpointTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Current_session_returns_the_authenticated_user_and_tenant()
    {
        using var client = _factory.CreateAuthenticatedClient();
        using var response = await client.GetAsync("/api/v1/session/me");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var root = document.RootElement;

        Assert.Equal(
            ApiFactory.TestUser,
            root.GetProperty("userId").GetGuid());
        Assert.Equal(
            ApiFactory.TenantA,
            root.GetProperty("tenantId").GetGuid());
    }

    [Fact]
    public async Task Current_session_requires_authentication()
    {
        using var client = _factory.CreateClient();
        using var response = await client.GetAsync("/api/v1/session/me");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
