using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

public sealed class HealthEndpointTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly HttpClient _client;

    public HealthEndpointTests(WebApplicationFactory<Program> factory)
    {
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task Liveness_endpoint_returns_ok()
    {
        using var response = await _client.GetAsync("/health/live");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("\"status\":\"ok\"", body, StringComparison.Ordinal);
        Assert.Contains("industrial-facilities-cmms-api", body, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Product_info_endpoint_returns_current_product_stage()
    {
        using var response = await _client.GetAsync("/api/v1/info");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("Industrial Facilities CMMS", body, StringComparison.Ordinal);
        Assert.Contains("tenant-membership-authorization", body, StringComparison.Ordinal);
    }
}
