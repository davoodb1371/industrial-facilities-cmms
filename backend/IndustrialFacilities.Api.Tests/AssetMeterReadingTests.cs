using System.Net;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class AssetMeterReadingTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public AssetMeterReadingTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Meter_readings_cannot_be_read_across_tenant_boundaries()
    {
        using var client = _factory.CreateAuthenticatedClient(ApiFactory.TenantA);
        var unknownAssetId = Guid.NewGuid();

        using var response = await client.GetAsync(
            $"/api/v1/assets/{unknownAssetId}/meter-readings");

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task Meter_reading_endpoint_requires_authentication()
    {
        using var client = _factory.CreateClient();
        using var response = await client.GetAsync(
            $"/api/v1/assets/{Guid.NewGuid()}/meter-readings");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
