using System.Net;
using System.Net.Http.Json;
using IndustrialFacilities.Api.Security;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class PreventiveMaintenanceApiTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public PreventiveMaintenanceApiTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync()
    {
        await _factory.ResetDatabaseAsync();
        _client = _factory.CreateAuthenticatedClient();
    }

    public Task DisposeAsync()
    {
        _client.Dispose();
        return Task.CompletedTask;
    }

    [Fact]
    public async Task Unauthenticated_user_cannot_read_preventive_maintenance_plans()
    {
        using var client = _factory.CreateClient();
        using var response = await client.GetAsync("/api/v1/preventive-maintenance/plans");
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Maintenance_planner_can_list_tenant_preventive_maintenance_plans()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.MaintenancePlanner);
        using var response = await _client.GetAsync("/api/v1/preventive-maintenance/plans");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var plans = await response.Content.ReadFromJsonAsync<List<object>>();
        Assert.NotNull(plans);
        Assert.Empty(plans);
    }

    [Fact]
    public async Task Unauthenticated_user_cannot_read_preventive_maintenance_assets()
    {
        using var client = _factory.CreateClient();
        using var response = await client.GetAsync("/api/v1/preventive-maintenance/assets");
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Maintenance_planner_can_list_eligible_assets_for_preventive_plans()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.MaintenancePlanner);
        using var response = await _client.GetAsync("/api/v1/preventive-maintenance/assets");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Asset_viewer_cannot_create_preventive_maintenance_plan()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.AssetViewer);
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/preventive-maintenance/plans",
            new
            {
                code = "PM-VIEWER",
                title = "Viewer must not create plans",
                assetId = Guid.NewGuid(),
                frequency = "months",
                intervalValue = 1,
                firstDueOn = new DateOnly(2027, 1, 31),
                leadTimeDays = 7,
                autoGenerateWorkOrder = true
            });
        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }
}