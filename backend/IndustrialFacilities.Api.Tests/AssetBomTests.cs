using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class AssetBomTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public AssetBomTests(ApiFactory factory) => _factory = factory;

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
    public async Task Asset_bom_supports_hierarchy_crud_and_tenant_isolation()
    {
        var assetId = await CreateAssetAsync();

        using var rootResponse = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/bom",
            new
            {
                partNumber = "COMP-ASSY-01",
                name = "مجموعه کمپرسور",
                quantity = 1m,
                unit = "مجموعه",
                isCritical = true,
                isConsumable = false,
                sortOrder = 0
            });
        Assert.Equal(HttpStatusCode.Created, rootResponse.StatusCode);
        using var rootDocument = JsonDocument.Parse(await rootResponse.Content.ReadAsStringAsync());
        var rootId = rootDocument.RootElement.GetProperty("id").GetGuid();

        using var childResponse = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/bom",
            new
            {
                parentItemId = rootId,
                partNumber = "BRG-6208",
                name = "بلبرینگ محور",
                quantity = 2m,
                unit = "عدد",
                isCritical = true,
                isConsumable = false,
                sortOrder = 1
            });
        Assert.Equal(HttpStatusCode.Created, childResponse.StatusCode);
        using var childDocument = JsonDocument.Parse(await childResponse.Content.ReadAsStringAsync());
        var childId = childDocument.RootElement.GetProperty("id").GetGuid();

        using var listResponse = await _client.GetAsync($"/api/v1/assets/{assetId}/bom");
        Assert.Equal(HttpStatusCode.OK, listResponse.StatusCode);
        using var listDocument = JsonDocument.Parse(await listResponse.Content.ReadAsStringAsync());
        Assert.Equal(2, listDocument.RootElement.GetArrayLength());
        Assert.Equal(rootId, listDocument.RootElement[1].GetProperty("parentItemId").GetGuid());

        using var blockedParentDelete = await _client.DeleteAsync(
            $"/api/v1/assets/{assetId}/bom/{rootId}");
        Assert.Equal(HttpStatusCode.Conflict, blockedParentDelete.StatusCode);

        using var updateResponse = await _client.PutAsJsonAsync(
            $"/api/v1/assets/{assetId}/bom/{childId}",
            new
            {
                parentItemId = rootId,
                partNumber = "BRG-6208-2RS",
                name = "بلبرینگ آب‌بنددار محور",
                quantity = 2m,
                unit = "عدد",
                isCritical = true,
                isConsumable = false,
                sortOrder = 1,
                expectedVersion = 1
            });
        Assert.Equal(HttpStatusCode.OK, updateResponse.StatusCode);
        using var updatedDocument = JsonDocument.Parse(await updateResponse.Content.ReadAsStringAsync());
        Assert.Equal(2, updatedDocument.RootElement.GetProperty("version").GetInt32());

        using var clearQuantityResponse = await _client.PutAsJsonAsync(
            $"/api/v1/assets/{assetId}/bom/{childId}",
            new
            {
                parentItemId = rootId,
                partNumber = "BRG-6208-2RS",
                name = "بلبرینگ آب‌بنددار محور",
                quantity = (decimal?)null,
                unit = "عدد",
                isCritical = true,
                isConsumable = false,
                sortOrder = 1,
                expectedVersion = 2
            });
        Assert.Equal(HttpStatusCode.OK, clearQuantityResponse.StatusCode);
        using var clearedQuantityDocument = JsonDocument.Parse(
            await clearQuantityResponse.Content.ReadAsStringAsync());
        Assert.Equal(
            JsonValueKind.Null,
            clearedQuantityDocument.RootElement.GetProperty("quantity").ValueKind);

        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var hiddenResponse = await tenantB.GetAsync($"/api/v1/assets/{assetId}/bom");
        Assert.Equal(HttpStatusCode.NotFound, hiddenResponse.StatusCode);

        using var removeChild = await _client.DeleteAsync($"/api/v1/assets/{assetId}/bom/{childId}");
        Assert.Equal(HttpStatusCode.NoContent, removeChild.StatusCode);
        using var removeRoot = await _client.DeleteAsync($"/api/v1/assets/{assetId}/bom/{rootId}");
        Assert.Equal(HttpStatusCode.NoContent, removeRoot.StatusCode);
    }

    [Fact]
    public async Task Asset_bom_rejects_zero_or_negative_quantity_and_unknown_parent()
    {
        var assetId = await CreateAssetAsync();

        using var invalidQuantity = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/bom",
            new
            {
                partNumber = "FILTER-01",
                name = "فیلتر",
                quantity = 0m,
                unit = "عدد",
                sortOrder = 0
            });
        Assert.Equal(HttpStatusCode.BadRequest, invalidQuantity.StatusCode);

        using var invalidParent = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/bom",
            new
            {
                parentItemId = Guid.NewGuid(),
                partNumber = "FILTER-02",
                name = "فیلتر دوم",
                quantity = 1m,
                unit = "عدد",
                sortOrder = 0
            });
        Assert.Equal(HttpStatusCode.BadRequest, invalidParent.StatusCode);
    }

    private async Task<Guid> CreateAssetAsync()
    {
        using var familyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "AIR", name = "سامانه هوای فشرده" });
        Assert.Equal(HttpStatusCode.Created, familyResponse.StatusCode);
        using var familyDocument = JsonDocument.Parse(await familyResponse.Content.ReadAsStringAsync());
        var familyId = familyDocument.RootElement.GetProperty("id").GetGuid();

        using var typeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{familyId}/types",
            new
            {
                code = "SCREW-COMPRESSOR",
                name = "کمپرسور اسکرو",
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        Assert.Equal(HttpStatusCode.Created, typeResponse.StatusCode);
        using var typeDocument = JsonDocument.Parse(await typeResponse.Content.ReadAsStringAsync());
        var typeId = typeDocument.RootElement.GetProperty("id").GetGuid();

        using var assetResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "AC-001",
                name = "کمپرسور هوای فشرده",
                siteId = ApiFactory.SiteA,
                assetTypeId = typeId,
                specifications = new { }
            });
        Assert.Equal(HttpStatusCode.Created, assetResponse.StatusCode);
        using var assetDocument = JsonDocument.Parse(await assetResponse.Content.ReadAsStringAsync());
        return assetDocument.RootElement.GetProperty("id").GetGuid();
    }

    [Fact]
    public async Task Asset_specific_reference_bom_can_be_imported_selectively_and_retried_without_duplicates()
    {
        var assetId = await CreateAssetAsync();

        using var optionsResponse = await _client.GetAsync(
            $"/api/v1/reference-plant/assets/{assetId}/bom-options");
        Assert.Equal(HttpStatusCode.OK, optionsResponse.StatusCode);
        using var optionsDocument = JsonDocument.Parse(await optionsResponse.Content.ReadAsStringAsync());
        var options = optionsDocument.RootElement.GetProperty("items");
        Assert.Contains(
            options.EnumerateArray(),
            item => item.GetProperty("code").GetString() == "OIL-FILTER");

        using var selectiveImport = await _client.PostAsJsonAsync(
            $"/api/v1/reference-plant/assets/{assetId}/install-bom",
            new
            {
                selectedCodes = new[] { "OIL-FILTER" },
                overrides = new[]
                {
                    new
                    {
                        code = "OIL-FILTER",
                        partNumber = "OEM-FILTER-01",
                        name = "فیلتر روغن مطابق سازنده",
                        quantity = 2m,
                        unit = "عدد"
                    }
                }
            });
        Assert.Equal(HttpStatusCode.OK, selectiveImport.StatusCode);
        using var selectiveDocument = JsonDocument.Parse(await selectiveImport.Content.ReadAsStringAsync());
        Assert.Equal(3, selectiveDocument.RootElement.GetProperty("created").GetInt32());

        using var fullRetry = await _client.PostAsJsonAsync(
            $"/api/v1/reference-plant/assets/{assetId}/install-bom",
            new { });
        Assert.Equal(HttpStatusCode.OK, fullRetry.StatusCode);
        using var retryDocument = JsonDocument.Parse(await fullRetry.Content.ReadAsStringAsync());
        Assert.True(retryDocument.RootElement.GetProperty("skippedExisting").GetInt32() >= 3);

        using var list = await _client.GetAsync($"/api/v1/assets/{assetId}/bom");
        using var listDocument = JsonDocument.Parse(await list.Content.ReadAsStringAsync());
        Assert.Contains(
            listDocument.RootElement.EnumerateArray(),
            item => item.GetProperty("partNumber").GetString() == "OEM-FILTER-01");
    }

}
