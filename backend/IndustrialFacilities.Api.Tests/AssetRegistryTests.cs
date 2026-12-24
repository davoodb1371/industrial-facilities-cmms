using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Features.Assets;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class AssetRegistryTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOptions = CreateJsonOptions();
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public AssetRegistryTests(ApiFactory factory)
    {
        _factory = factory;
    }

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
    public async Task Unauthenticated_user_cannot_read_assets()
    {
        using var unauthenticated = _factory.CreateClient();
        using var response = await unauthenticated.GetAsync("/api/v1/assets");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Asset_family_creation_is_tenant_scoped_and_audited()
    {
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new
            {
                code = "PUMP",
                name = "Ù¾Ù…Ù¾",
                description = "Ø®Ø§Ù†ÙˆØ§Ø¯Ù‡ ØªØ¬Ù‡ÛŒØ²Ø§Øª Ù¾Ù…Ù¾Ø§Ú˜"
            });

        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var created = await ReadJsonAsync<AssetFamilyResponse>(response);
        Assert.Equal("PUMP", created.Code);
        Assert.Equal("Ù¾Ù…Ù¾", created.Name);

        using var duplicateResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new
            {
                code = "pump",
                name = "Ù¾Ù…Ù¾ ØªÚ©Ø±Ø§Ø±ÛŒ"
            });
        Assert.Equal(HttpStatusCode.Conflict, duplicateResponse.StatusCode);


        using var otherTenant = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var otherResponse = await otherTenant.GetAsync("/api/v1/asset-families");
        var otherFamilies = await ReadJsonAsync<List<AssetFamilyResponse>>(otherResponse);
        Assert.Empty(otherFamilies);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var audit = await db.AuditEvents.SingleAsync(
            x => x.TenantId == ApiFactory.TenantA &&
                 x.EntityType == "AssetFamily" &&
                 x.EntityId == created.Id);

        Assert.Equal(ApiFactory.TestUser, audit.ActorUserId);
        Assert.Equal("Created", audit.Action);
    }

    [Fact]
    public async Task Dynamic_equipment_schema_accepts_valid_asset_specifications()
    {
        var assetTypeId = await CreatePumpTypeAsync();

        using var response = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-101",
                tagNumber = "P-101",
                name = "Ù¾Ù…Ù¾ Ø¢Ø¨ Ø®Ù†Ú©â€ŒÚ©Ù†",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                manufacturer = "Ù†Ù…ÙˆÙ†Ù‡ Ø³Ø§Ø²Ù†Ø¯Ù‡",
                model = "CP-100",
                status = "inService",
                criticality = "high",
                specifications = new
                {
                    powerKw = 15.5m,
                    flowM3H = 42.0m
                }
            });

        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var asset = await ReadJsonAsync<AssetResponse>(response);

        Assert.Equal("P-101", asset.Code);
        Assert.Equal(ApiFactory.SiteA, asset.SiteId);
        Assert.Equal(AssetStatus.InService, asset.Status);
        Assert.Equal(15.5m, asset.Specifications.GetProperty("powerKw").GetDecimal());
    }

    [Fact]
    public async Task Required_dynamic_specification_cannot_be_omitted()
    {
        var assetTypeId = await CreatePumpTypeAsync();

        using var response = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-102",
                name = "Ù¾Ù…Ù¾ Ø¨Ø¯ÙˆÙ† Ø§Ø·Ù„Ø§Ø¹Ø§Øª Ú©Ø§Ù…Ù„",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                specifications = new
                {
                    flowM3H = 30.0m
                }
            });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        Assert.False(await db.Assets.AnyAsync(x => x.TenantId == ApiFactory.TenantA && x.Code == "P-102"));
    }

    [Fact]
    public async Task Asset_cannot_reference_another_tenants_equipment_type()
    {
        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var familyResponse = await tenantB.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "PUMP", name = "Ù¾Ù…Ù¾" });
        var family = await ReadJsonAsync<AssetFamilyResponse>(familyResponse);

        using var typeResponse = await tenantB.PostAsJsonAsync(
            $"/api/v1/asset-families/{family.Id}/types",
            new
            {
                code = "CENTRIFUGAL",
                name = "Ù¾Ù…Ù¾ Ø³Ø§Ù†ØªØ±ÛŒÙÛŒÙˆÚ˜",
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        var assetType = await ReadJsonAsync<AssetTypeResponse>(typeResponse);

        using var response = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-999",
                name = "ØªØ¬Ù‡ÛŒØ² ØºÛŒØ±Ù…Ø¬Ø§Ø²",
                siteId = ApiFactory.SiteA,
                assetTypeId = assetType.Id,
                specifications = new { }
            });

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task Asset_update_uses_optimistic_concurrency_version()
    {
        var assetTypeId = await CreatePumpTypeAsync();
        using var createResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-103",
                name = "Ù¾Ù…Ù¾ Ø§ÙˆÙ„ÛŒÙ‡",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                specifications = new { powerKw = 5.0m }
            });
        var created = await ReadJsonAsync<AssetResponse>(createResponse);

        var updateBody = new
        {
            expectedVersion = 1,
            name = "Ù¾Ù…Ù¾ Ø§ØµÙ„Ø§Ø­â€ŒØ´Ø¯Ù‡",
            functionalLocationId = (Guid?)null,
            tagNumber = "P-103",
            description = "Ø¨Ù‡â€ŒØ±ÙˆØ²Ø±Ø³Ø§Ù†ÛŒâ€ŒØ´Ø¯Ù‡",
            manufacturer = "Ø³Ø§Ø²Ù†Ø¯Ù‡",
            model = "M-1",
            serialNumber = "SN-103",
            status = "standby",
            criticality = "medium",
            specifications = new { powerKw = 7.5m }
        };

        using var updateResponse = await _client.PutAsJsonAsync(
            $"/api/v1/assets/{created.Id}",
            updateBody);

        Assert.Equal(HttpStatusCode.OK, updateResponse.StatusCode);
        var updated = await ReadJsonAsync<AssetResponse>(updateResponse);
        Assert.Equal(2, updated.Version);
        Assert.Equal("Ù¾Ù…Ù¾ Ø§ØµÙ„Ø§Ø­â€ŒØ´Ø¯Ù‡", updated.Name);

        using var staleResponse = await _client.PutAsJsonAsync(
            $"/api/v1/assets/{created.Id}",
            updateBody);

        Assert.Equal(HttpStatusCode.Conflict, staleResponse.StatusCode);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var updateAudit = await db.AuditEvents.SingleAsync(
            x => x.TenantId == ApiFactory.TenantA &&
                 x.EntityType == "Asset" &&
                 x.EntityId == created.Id &&
                 x.Action == "Updated");
        using var auditDocument = JsonDocument.Parse(updateAudit.DetailsJson);
        Assert.Equal(1, auditDocument.RootElement.GetProperty("previousVersion").GetInt32());
        Assert.Equal(2, auditDocument.RootElement.GetProperty("newVersion").GetInt32());

    }


    [Fact]
    public async Task Site_and_functional_location_hierarchy_is_created_and_tenant_scoped()
    {
        using var siteResponse = await _client.PostAsJsonAsync(
            "/api/v1/sites",
            new
            {
                code = "PLANT-C",
                name = "Ú©Ø§Ø±Ø®Ø§Ù†Ù‡ Ø¢Ø²Ù…Ø§ÛŒØ´ÛŒ",
                description = "Ø³Ø§ÛŒØª ØªØ³Øª Ø¨Ø§Ù†Ú© ØªØ¬Ù‡ÛŒØ²Ø§Øª",
                timeZoneId = "Asia/Tehran"
            });

        Assert.Equal(HttpStatusCode.Created, siteResponse.StatusCode);
        var site = await ReadJsonAsync<SiteResponse>(siteResponse);
        Assert.Equal("PLANT-C", site.Code);
        Assert.Equal("Asia/Tehran", site.TimeZoneId);

        using var parentResponse = await _client.PostAsJsonAsync(
            $"/api/v1/sites/{site.Id}/locations",
            new
            {
                code = "UTIL",
                name = "ØªØ£Ø³ÛŒØ³Ø§Øª Ø¹Ù…ÙˆÙ…ÛŒ",
                description = "Ù…Ú©Ø§Ù† Ø³Ø·Ø­ Ø§ÙˆÙ„",
                parentLocationId = (Guid?)null
            });

        Assert.Equal(HttpStatusCode.Created, parentResponse.StatusCode);
        var parent = await ReadJsonAsync<FunctionalLocationResponse>(parentResponse);

        using var childResponse = await _client.PostAsJsonAsync(
            $"/api/v1/sites/{site.Id}/locations",
            new
            {
                code = "BOILER",
                name = "Ù…ÙˆØªÙˆØ±Ø®Ø§Ù†Ù‡ Ø¯ÛŒÚ¯",
                description = "Ù…Ú©Ø§Ù† ÙØ±Ø²Ù†Ø¯",
                parentLocationId = parent.Id
            });

        Assert.Equal(HttpStatusCode.Created, childResponse.StatusCode);
        var child = await ReadJsonAsync<FunctionalLocationResponse>(childResponse);
        Assert.Equal(parent.Id, child.ParentLocationId);

        using var listResponse = await _client.GetAsync($"/api/v1/sites/{site.Id}/locations");
        var locations = await ReadJsonAsync<List<FunctionalLocationResponse>>(listResponse);

        Assert.Equal(2, locations.Count);
        Assert.Contains(locations, x => x.Id == parent.Id);
        Assert.Contains(locations, x => x.Id == child.Id && x.ParentLocationId == parent.Id);

        using var otherTenant = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var otherTenantSitesResponse = await otherTenant.GetAsync("/api/v1/sites");
        var otherTenantSites = await ReadJsonAsync<List<SiteResponse>>(otherTenantSitesResponse);
        Assert.DoesNotContain(otherTenantSites, x => x.Id == site.Id);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var siteAudit = await db.AuditEvents.SingleAsync(
            x => x.TenantId == ApiFactory.TenantA &&
                 x.EntityType == "Site" &&
                 x.EntityId == site.Id);
        Assert.Equal("Created", siteAudit.Action);
    }

    [Fact]
    public async Task Asset_viewer_cannot_create_asset_family()
    {
        await _factory.SetMembershipRolesAsync(
            ApiFactory.TenantA,
            TenantRoleCodes.AssetViewer);
        using var viewer = _factory.CreateAuthenticatedClient(ApiFactory.TenantA);

        using var response = await viewer.PostAsJsonAsync(
            "/api/v1/asset-families",
            new
            {
                code = "PUMP",
                name = "Ù¾Ù…Ù¾"
            });

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }


    [Fact]
    public async Task Authenticated_user_without_tenant_membership_is_forbidden()
    {
        using var unassignedUser = _factory.CreateAuthenticatedClient(
            ApiFactory.TenantA,
            Guid.Parse("77777777-7777-4777-8777-777777777777"));

        using var response = await unassignedUser.GetAsync("/api/v1/assets");

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }

    [Fact]
    public async Task Revoked_tenant_membership_is_forbidden_on_the_next_request()
    {
        await _factory.SetMembershipActiveAsync(ApiFactory.TenantA, false);

        using var response = await _client.GetAsync("/api/v1/assets");

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }

    [Fact]
    public async Task Membership_roles_are_isolated_between_tenants()
    {
        await _factory.SetMembershipRolesAsync(
            ApiFactory.TenantA,
            TenantRoleCodes.AssetViewer);

        using var tenantAClient = _factory.CreateAuthenticatedClient(ApiFactory.TenantA);
        using var tenantBClient = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);

        using var tenantAWrite = await tenantAClient.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "PUMP", name = "Ù¾Ù…Ù¾" });
        using var tenantBWrite = await tenantBClient.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "PUMP", name = "Ù¾Ù…Ù¾" });

        Assert.Equal(HttpStatusCode.Forbidden, tenantAWrite.StatusCode);
        Assert.Equal(HttpStatusCode.Created, tenantBWrite.StatusCode);
    }

    [Fact]
    public async Task Dynamic_specification_rejects_values_with_wrong_data_type()
    {
        var assetTypeId = await CreatePumpTypeAsync();

        using var response = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-104",
                name = "Ù¾Ù…Ù¾ Ø¨Ø§ ØªÙˆØ§Ù† Ù†Ø§Ù…Ø¹ØªØ¨Ø±",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                specifications = new
                {
                    powerKw = "15.5 kW"
                }
            });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        Assert.False(await db.Assets.AnyAsync(
            x => x.TenantId == ApiFactory.TenantA && x.Code == "P-104"));
    }

    [Fact]
    public async Task Dynamic_specification_rejects_undefined_fields()
    {
        var assetTypeId = await CreatePumpTypeAsync();

        using var response = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-105",
                name = "Ù¾Ù…Ù¾ Ø¨Ø§ ÙÛŒÙ„Ø¯ ØªØ¹Ø±ÛŒÙâ€ŒÙ†Ø´Ø¯Ù‡",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                specifications = new
                {
                    powerKw = 15.5m,
                    voltageV = 400
                }
            });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task Combined_asset_type_lookup_returns_family_code_and_is_tenant_scoped()
    {
        await CreatePumpTypeAsync();

        using var response = await _client.GetAsync("/api/v1/asset-types");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var types = await ReadJsonAsync<List<AssetTypeResponse>>(response);
        var pumpType = types.Single(item => item.Code == "CENTRIFUGAL");
        Assert.Equal("PUMP", pumpType.FamilyCode);

        using var otherTenant = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var otherResponse = await otherTenant.GetAsync("/api/v1/asset-types");
        Assert.Equal(HttpStatusCode.OK, otherResponse.StatusCode);
        Assert.Empty(await ReadJsonAsync<List<AssetTypeResponse>>(otherResponse));
    }

    private async Task<Guid> CreatePumpTypeAsync()
    {
        using var familyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "PUMP", name = "Ù¾Ù…Ù¾" });

        Assert.Equal(HttpStatusCode.Created, familyResponse.StatusCode);
        var family = await ReadJsonAsync<AssetFamilyResponse>(familyResponse);

        using var typeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{family.Id}/types",
            new
            {
                code = "CENTRIFUGAL",
                name = "Ù¾Ù…Ù¾ Ø³Ø§Ù†ØªØ±ÛŒÙÛŒÙˆÚ˜",
                specificationSchema = new
                {
                    fields = new object[]
                    {
                        new
                        {
                            code = "powerKw",
                            label = "ØªÙˆØ§Ù†",
                            dataType = "decimal",
                            unit = "kW",
                            required = true
                        },
                        new
                        {
                            code = "flowM3H",
                            label = "Ø¯Ø¨ÛŒ",
                            dataType = "decimal",
                            unit = "m3/h",
                            required = false
                        }
                    }
                }
            });

        Assert.Equal(HttpStatusCode.Created, typeResponse.StatusCode);
        var type = await ReadJsonAsync<AssetTypeResponse>(typeResponse);
        return type.Id;
    }

    private static async Task<T> ReadJsonAsync<T>(HttpResponseMessage response)
    {
        response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<T>(JsonOptions))!;
    }

    private static JsonSerializerOptions CreateJsonOptions()
    {
        var options = new JsonSerializerOptions(JsonSerializerDefaults.Web);
        options.Converters.Add(new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
        return options;
    }
}
