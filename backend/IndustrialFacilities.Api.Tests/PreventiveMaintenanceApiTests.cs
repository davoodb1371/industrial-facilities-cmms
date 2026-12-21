using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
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
    public async Task Maintenance_plans_can_be_listed_for_one_asset_without_exposing_other_assets()
    {
        using var installReference = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/install",
            new
            {
                siteId = ApiFactory.SiteA,
                familyCodes = new[] { "AIR" },
                includeMaintenancePlans = false,
                includeForms = false
            });
        Assert.Equal(HttpStatusCode.OK, installReference.StatusCode);

        using var assetsResponse = await _client.GetAsync("/api/v1/assets?siteId=" + ApiFactory.SiteA);
        Assert.Equal(HttpStatusCode.OK, assetsResponse.StatusCode);
        using var assetsDocument = JsonDocument.Parse(await assetsResponse.Content.ReadAsStringAsync());
        var compressor = assetsDocument.RootElement.EnumerateArray()
            .Single(item => item.GetProperty("code").GetString() == "AC-001");
        var compressorId = compressor.GetProperty("id").GetGuid();
        var assetTypeId = compressor.GetProperty("assetTypeId").GetGuid();

        using var secondAssetResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "AC-SCOPED-TEST",
                name = "کمپرسور دوم برای آزمون دامنه",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                manufacturer = "Test OEM",
                model = "Test screw compressor",
                specifications = new
                {
                    capacityM3Min = 10.0m,
                    workingPressureBar = 7.0m,
                    motorPowerKw = 75.0m,
                    oilType = "OEM-approved lubricant"
                }
            });
        Assert.True(
            secondAssetResponse.StatusCode == HttpStatusCode.Created,
            await secondAssetResponse.Content.ReadAsStringAsync());
        using var secondAssetDocument = JsonDocument.Parse(await secondAssetResponse.Content.ReadAsStringAsync());
        var secondAssetId = secondAssetDocument.RootElement.GetProperty("id").GetGuid();

        using var installMaintenance = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/assets/" + compressorId + "/install-maintenance",
            new { });
        Assert.Equal(HttpStatusCode.OK, installMaintenance.StatusCode);

        using var scopedResponse = await _client.GetAsync(
            "/api/v1/preventive-maintenance/plans?assetId=" + compressorId);
        Assert.Equal(HttpStatusCode.OK, scopedResponse.StatusCode);
        using var scopedDocument = JsonDocument.Parse(await scopedResponse.Content.ReadAsStringAsync());
        var scopedPlans = scopedDocument.RootElement.EnumerateArray().ToArray();
        Assert.NotEmpty(scopedPlans);
        Assert.All(
            scopedPlans,
            item => Assert.Equal(compressorId, item.GetProperty("assetId").GetGuid()));

        using var secondAssetPlans = await _client.GetAsync(
            "/api/v1/preventive-maintenance/plans?assetId=" + secondAssetId);
        Assert.Equal(HttpStatusCode.OK, secondAssetPlans.StatusCode);
        using var secondAssetDocumentPlans = JsonDocument.Parse(await secondAssetPlans.Content.ReadAsStringAsync());
        Assert.Empty(secondAssetDocumentPlans.RootElement.EnumerateArray());

        using var unknownAssetPlans = await _client.GetAsync(
            "/api/v1/preventive-maintenance/plans?assetId=" + Guid.NewGuid());
        Assert.Equal(HttpStatusCode.NotFound, unknownAssetPlans.StatusCode);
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
    [Fact]
    public async Task Opted_in_due_plan_generates_one_work_order_and_never_duplicates_it()
    {
        using var installReference = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/install",
            new
            {
                siteId = ApiFactory.SiteA,
                familyCodes = new[] { "AIR" },
                includeMaintenancePlans = false,
                includeForms = false
            });
        Assert.Equal(HttpStatusCode.OK, installReference.StatusCode);

        using var assetsResponse = await _client.GetAsync("/api/v1/assets?siteId=" + ApiFactory.SiteA);
        Assert.Equal(HttpStatusCode.OK, assetsResponse.StatusCode);
        using var assetsDocument = JsonDocument.Parse(await assetsResponse.Content.ReadAsStringAsync());
        var compressor = assetsDocument.RootElement.EnumerateArray()
            .Single(item => item.GetProperty("code").GetString() == "AC-001");
        var compressorId = compressor.GetProperty("id").GetGuid();

        using var installLibrary = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/assets/" + compressorId + "/install-maintenance",
            new { });
        Assert.Equal(HttpStatusCode.OK, installLibrary.StatusCode);

        using var plansResponse = await _client.GetAsync("/api/v1/preventive-maintenance/plans");
        Assert.Equal(HttpStatusCode.OK, plansResponse.StatusCode);
        using var plansDocument = JsonDocument.Parse(await plansResponse.Content.ReadAsStringAsync());
        var plan = plansDocument.RootElement.EnumerateArray()
            .First(item => item.GetProperty("assetId").GetGuid() == compressorId);
        var planId = plan.GetProperty("id").GetGuid();
        var templateId = plan.GetProperty("formTemplateId").GetGuid();
        var dueOn = DateOnly.FromDateTime(DateTime.UtcNow.AddDays(-1));

        using var updatePlan = await _client.PutAsJsonAsync(
            "/api/v1/preventive-maintenance/plans/" + planId,
            new
            {
                code = plan.GetProperty("code").GetString(),
                title = plan.GetProperty("title").GetString(),
                description = plan.GetProperty("description").GetString(),
                frequency = plan.GetProperty("frequency").GetString(),
                intervalValue = plan.GetProperty("intervalValue").GetInt32(),
                nextDueOn = dueOn,
                leadTimeDays = 0,
                autoGenerateWorkOrder = true,
                isActive = true,
                expectedVersion = plan.GetProperty("version").GetInt32(),
                formTemplateId = templateId
            });
        Assert.Equal(HttpStatusCode.OK, updatePlan.StatusCode);

        using var generateFirst = await _client.PostAsync(
            "/api/v1/preventive-maintenance/generate-due",
            content: null);
        Assert.Equal(HttpStatusCode.OK, generateFirst.StatusCode);
        using var firstResult = JsonDocument.Parse(await generateFirst.Content.ReadAsStringAsync());
        Assert.Equal(1, firstResult.RootElement.GetProperty("generatedCount").GetInt32());
        var generatedWorkOrderId = firstResult.RootElement
            .GetProperty("workOrders")[0]
            .GetProperty("workOrderId")
            .GetGuid();

        using var generateAgain = await _client.PostAsync(
            "/api/v1/preventive-maintenance/generate-due",
            content: null);
        Assert.Equal(HttpStatusCode.OK, generateAgain.StatusCode);
        using var secondResult = JsonDocument.Parse(await generateAgain.Content.ReadAsStringAsync());
        Assert.Equal(0, secondResult.RootElement.GetProperty("generatedCount").GetInt32());

        using var workOrdersResponse = await _client.GetAsync("/api/v1/work-orders");
        Assert.Equal(HttpStatusCode.OK, workOrdersResponse.StatusCode);
        using var workOrdersDocument = JsonDocument.Parse(await workOrdersResponse.Content.ReadAsStringAsync());
        Assert.Single(
            workOrdersDocument.RootElement.EnumerateArray(),
            item => item.GetProperty("id").GetGuid() == generatedWorkOrderId);
    }

}