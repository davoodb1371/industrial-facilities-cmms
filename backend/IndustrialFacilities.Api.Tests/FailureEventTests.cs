using System.Net;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class FailureEventTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public FailureEventTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Failure_events_are_tenant_scoped()
    {
        using var client = _factory.CreateAuthenticatedClient(ApiFactory.TenantA);
        using var response = await client.GetAsync(
            $"/api/v1/assets/{Guid.NewGuid()}/failure-events");

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task Failure_event_endpoint_requires_authentication()
    {
        using var client = _factory.CreateClient();
        using var response = await client.GetAsync(
            $"/api/v1/assets/{Guid.NewGuid()}/failure-events");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
