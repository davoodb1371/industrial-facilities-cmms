using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using IndustrialFacilities.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class ReferencePlantTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public ReferencePlantTests(ApiFactory factory) => _factory = factory;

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
    public async Task Reference_plant_install_is_tenant_scoped_idempotent_and_non_destructive()
    {
        var request = new
        {
            siteId = ApiFactory.SiteA,
            familyCodes = new[] { "ROT", "FIR" },
            includeMaintenancePlans = true,
            includeForms = true
        };

        using var firstResponse = await _client.PostAsJsonAsync("/api/v1/reference-plant/install", request);
        Assert.Equal(HttpStatusCode.OK, firstResponse.StatusCode);
        using var firstDocument = JsonDocument.Parse(await firstResponse.Content.ReadAsStringAsync());
        var first = firstDocument.RootElement;
        Assert.True(first.GetProperty("assetsCreated").GetInt32() >= 10);
        Assert.True(first.GetProperty("plansCreated").GetInt32() > 0);
        Assert.True(first.GetProperty("formsCreated").GetInt32() >= 10);

        using var assetResponse = await _client.GetAsync("/api/v1/assets?siteId=" + ApiFactory.SiteA);
        Assert.Equal(HttpStatusCode.OK, assetResponse.StatusCode);
        using var assetsDocument = JsonDocument.Parse(await assetResponse.Content.ReadAsStringAsync());
        Assert.True(assetsDocument.RootElement.GetArrayLength() >= 10);

        using var plansResponse = await _client.GetAsync("/api/v1/preventive-maintenance/plans");
        Assert.Equal(HttpStatusCode.OK, plansResponse.StatusCode);
        using var plansDocument = JsonDocument.Parse(await plansResponse.Content.ReadAsStringAsync());
        Assert.True(plansDocument.RootElement.GetArrayLength() > 0);
        Assert.All(
            plansDocument.RootElement.EnumerateArray(),
            plan => Assert.True(
                plan.TryGetProperty("formTemplateId", out var formId) &&
                formId.ValueKind == JsonValueKind.String,
                "Reference maintenance plans should be linked to their executable form template."));

        using var formsResponse = await _client.GetAsync("/api/v1/forms/templates");
        Assert.Equal(HttpStatusCode.OK, formsResponse.StatusCode);
        using var formsDocument = JsonDocument.Parse(await formsResponse.Content.ReadAsStringAsync());
        Assert.True(formsDocument.RootElement.GetArrayLength() >= 10);
        var pumpForm = formsDocument.RootElement.EnumerateArray()
            .Single(form => form.GetProperty("code").GetString() == "FM-EQ-CENTRIFUGAL-PUMP");
        var pumpFormId = pumpForm.GetProperty("id").GetGuid();
        var pumpMonthlyPlan = plansDocument.RootElement.EnumerateArray()
            .Single(plan => plan.GetProperty("code").GetString() == "RFPM-P-CHW-001-M");
        Assert.Equal(pumpFormId, pumpMonthlyPlan.GetProperty("formTemplateId").GetGuid());
        Assert.Contains(
            formsDocument.RootElement.EnumerateArray(),
            form => form.GetProperty("code").GetString() == "FM-INSP-LIFTING");
        Assert.Contains(
            formsDocument.RootElement.EnumerateArray(),
            form => form.GetProperty("code").GetString() == "FM-INSP-FIRE");

        using var secondResponse = await _client.PostAsJsonAsync("/api/v1/reference-plant/install", request);
        Assert.Equal(HttpStatusCode.OK, secondResponse.StatusCode);
        using var secondDocument = JsonDocument.Parse(await secondResponse.Content.ReadAsStringAsync());
        Assert.Equal(0, secondDocument.RootElement.GetProperty("assetsCreated").GetInt32());
        Assert.Equal(0, secondDocument.RootElement.GetProperty("plansCreated").GetInt32());
        Assert.Equal(0, secondDocument.RootElement.GetProperty("formsCreated").GetInt32());

        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var hiddenAssetsResponse = await tenantB.GetAsync("/api/v1/assets");
        using var hiddenAssets = JsonDocument.Parse(await hiddenAssetsResponse.Content.ReadAsStringAsync());
        Assert.Empty(hiddenAssets.RootElement.EnumerateArray());

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        Assert.True(await db.AuditEvents.AnyAsync(x =>
            x.TenantId == ApiFactory.TenantA &&
            x.EntityType == "ReferencePlant" &&
            x.EntityId == ApiFactory.SiteA &&
            x.Action == "Installed"));
    }

    [Fact]
    public async Task Retiring_reference_asset_preserves_history_and_disables_its_maintenance_plans()
    {
        using var install = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/install",
            new
            {
                siteId = ApiFactory.SiteA,
                familyCodes = new[] { "ROT" },
                includeMaintenancePlans = true,
                includeForms = false
            });
        Assert.Equal(HttpStatusCode.OK, install.StatusCode);

        using var assetsResponse = await _client.GetAsync("/api/v1/assets?siteId=" + ApiFactory.SiteA);
        using var assetsDocument = JsonDocument.Parse(await assetsResponse.Content.ReadAsStringAsync());
        var asset = assetsDocument.RootElement.EnumerateArray().First();
        var assetId = asset.GetProperty("id").GetGuid();
        var version = asset.GetProperty("version").GetInt32();

        using var retireResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets/" + assetId + "/retire",
            new { expectedVersion = version, reason = "تجهیز نمونه برای این کارخانه لازم نیست." });
        Assert.Equal(HttpStatusCode.OK, retireResponse.StatusCode);
        using var retiredDocument = JsonDocument.Parse(await retireResponse.Content.ReadAsStringAsync());
        Assert.Equal("retired", retiredDocument.RootElement.GetProperty("status").GetString());

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        Assert.False(await db.PreventiveMaintenancePlans.AnyAsync(x => x.AssetId == assetId && x.IsActive));
        Assert.True(await db.AuditEvents.AnyAsync(x =>
            x.TenantId == ApiFactory.TenantA &&
            x.EntityType == "Asset" &&
            x.EntityId == assetId &&
            x.Action == "Retired"));
    }

    [Fact]
    public async Task Reference_plant_cannot_be_installed_into_another_tenant_site()
    {
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/install",
            new
            {
                siteId = ApiFactory.SiteB,
                familyCodes = new[] { "ROT" },
                includeMaintenancePlans = true,
                includeForms = true
            });

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }
    [Fact]
    public async Task Standard_maintenance_library_is_attached_to_the_selected_existing_compressor_without_creating_sample_assets()
    {
        using var seed = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/install",
            new
            {
                siteId = ApiFactory.SiteA,
                familyCodes = new[] { "AIR" },
                includeMaintenancePlans = false,
                includeForms = false
            });
        Assert.Equal(HttpStatusCode.OK, seed.StatusCode);

        using var beforeAssetsResponse = await _client.GetAsync("/api/v1/assets?siteId=" + ApiFactory.SiteA);
        using var beforeAssetsDocument = JsonDocument.Parse(await beforeAssetsResponse.Content.ReadAsStringAsync());
        var compressor = beforeAssetsDocument.RootElement.EnumerateArray()
            .Single(x => x.GetProperty("code").GetString() == "AC-001");
        var compressorId = compressor.GetProperty("id").GetGuid();
        var assetCountBefore = beforeAssetsDocument.RootElement.GetArrayLength();

        using var install = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/assets/" + compressorId + "/install-maintenance",
            new { });
        Assert.Equal(HttpStatusCode.OK, install.StatusCode);
        using var installDocument = JsonDocument.Parse(await install.Content.ReadAsStringAsync());
        var result = installDocument.RootElement;
        Assert.Equal(compressorId, result.GetProperty("assetId").GetGuid());
        Assert.Equal("AC-001", result.GetProperty("assetCode").GetString());
        Assert.True(result.GetProperty("plansCreated").GetInt32() > 0);
        Assert.True(result.GetProperty("formsCreated").GetInt32() > 0);

        using var afterAssetsResponse = await _client.GetAsync("/api/v1/assets?siteId=" + ApiFactory.SiteA);
        using var afterAssetsDocument = JsonDocument.Parse(await afterAssetsResponse.Content.ReadAsStringAsync());
        Assert.Equal(assetCountBefore, afterAssetsDocument.RootElement.GetArrayLength());

        using var plansResponse = await _client.GetAsync("/api/v1/preventive-maintenance/plans");
        using var plansDocument = JsonDocument.Parse(await plansResponse.Content.ReadAsStringAsync());
        var compressorPlans = plansDocument.RootElement.EnumerateArray()
            .Where(x => x.GetProperty("assetId").GetGuid() == compressorId)
            .ToList();
        Assert.Equal(result.GetProperty("plansCreated").GetInt32(), compressorPlans.Count);
        Assert.All(compressorPlans, plan =>
        {
            Assert.True(plan.GetProperty("formTemplateId").ValueKind == JsonValueKind.String);
            Assert.False(plan.GetProperty("autoGenerateWorkOrder").GetBoolean());
        });

        using var secondInstall = await _client.PostAsJsonAsync(
            "/api/v1/reference-plant/assets/" + compressorId + "/install-maintenance",
            new { });
        Assert.Equal(HttpStatusCode.OK, secondInstall.StatusCode);
        using var secondDocument = JsonDocument.Parse(await secondInstall.Content.ReadAsStringAsync());
        Assert.Equal(0, secondDocument.RootElement.GetProperty("plansCreated").GetInt32());
        Assert.Equal(0, secondDocument.RootElement.GetProperty("formsCreated").GetInt32());
    }

    [Fact]
    public async Task Reference_catalog_returns_compressor_specs_and_maintenance_suggestions_without_creating_assets()
    {
        using var response = await _client.GetAsync("/api/v1/reference-plant/catalog");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);

        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var families = document.RootElement.GetProperty("families");
        var airFamily = families.EnumerateArray()
            .Single(family => family.GetProperty("code").GetString() == "AIR");
        var compressorTypes = airFamily.GetProperty("types");
        var compressor = compressorTypes.EnumerateArray()
            .Single(type => type.GetProperty("code").GetString() == "SCREW-COMPRESSOR");
        var pistonCompressor = compressorTypes.EnumerateArray()
            .Single(type => type.GetProperty("code").GetString() == "RECIPROCATING-COMPRESSOR");
        var centrifugalCompressor = compressorTypes.EnumerateArray()
            .Single(type => type.GetProperty("code").GetString() == "CENTRIFUGAL-COMPRESSOR");

        Assert.False(pistonCompressor.GetProperty("hasStandardMaintenance").GetBoolean());
        Assert.False(centrifugalCompressor.GetProperty("hasStandardMaintenance").GetBoolean());
        Assert.Contains(
            pistonCompressor.GetProperty("fields").EnumerateArray(),
            field => field.GetProperty("code").GetString() == "numberOfStages");
        Assert.Contains(
            centrifugalCompressor.GetProperty("fields").EnumerateArray(),
            field => field.GetProperty("code").GetString() == "ratedSpeedRpm");

        Assert.True(compressor.GetProperty("hasStandardMaintenance").GetBoolean());
        Assert.True(compressor.GetProperty("dailyOperatorRound").GetBoolean());
        Assert.True(compressor.GetProperty("overhaulEngineeringReview").GetBoolean());
        var capacityField = compressor.GetProperty("fields").EnumerateArray()
            .Single(field => field.GetProperty("code").GetString() == "capacityM3Min");
        Assert.True(capacityField.GetProperty("required").GetBoolean());
        var pressureField = compressor.GetProperty("fields").EnumerateArray()
            .Single(field => field.GetProperty("code").GetString() == "workingPressureBar");
        Assert.True(pressureField.GetProperty("required").GetBoolean());
        var powerField = compressor.GetProperty("fields").EnumerateArray()
            .Single(field => field.GetProperty("code").GetString() == "motorPowerKw");
        Assert.True(powerField.GetProperty("required").GetBoolean());
        var oilField = compressor.GetProperty("fields").EnumerateArray()
            .Single(field => field.GetProperty("code").GetString() == "oilType");
        Assert.False(oilField.GetProperty("required").GetBoolean());
        Assert.Contains(
            compressor.GetProperty("suggestedMaintenance").EnumerateArray(),
            cadence => cadence.GetProperty("code").GetString() == "M");
        Assert.Contains(
            compressor.GetProperty("suggestedForms").EnumerateArray(),
            form => form.GetProperty("code").GetString() == "FM-EQ-SCREW-COMPRESSOR");
        var relatedComponents = compressor.GetProperty("recommendedSystemComponents");
        Assert.Contains(
            relatedComponents.EnumerateArray(),
            item => item.GetProperty("typeCode").GetString() == "AIR-DRYER");
        Assert.Contains(
            relatedComponents.EnumerateArray(),
            item => item.GetProperty("typeCode").GetString() == "AIR-RECEIVER");
        Assert.Contains(
            relatedComponents.EnumerateArray(),
            item => item.GetProperty("typeCode").GetString() == "LINE-FILTER");

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        Assert.Equal(0, await db.Assets.CountAsync());
        Assert.Equal(0, await db.PreventiveMaintenancePlans.CountAsync());
        Assert.Equal(0, await db.ControlledFormTemplates.CountAsync());
    }


}
