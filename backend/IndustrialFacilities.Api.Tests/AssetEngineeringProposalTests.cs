using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class AssetEngineeringProposalTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public AssetEngineeringProposalTests(ApiFactory factory) => _factory = factory;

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
    public async Task Screw_compressor_proposal_creates_confirmed_children_and_reviewable_bom_without_guessing_quantities()
    {
        var assetId = await CreateScrewCompressorAsync();

        using var proposalResponse = await _client.GetAsync(
            $"/api/v1/assets/{assetId}/engineering-proposal");
        Assert.Equal(HttpStatusCode.OK, proposalResponse.StatusCode);
        using var proposalDocument = JsonDocument.Parse(
            await proposalResponse.Content.ReadAsStringAsync());
        var proposal = proposalDocument.RootElement;
        Assert.True(proposal.GetProperty("supported").GetBoolean());
        Assert.False(proposal.GetProperty("oemMatched").GetBoolean());
        Assert.Equal(5, proposal.GetProperty("subassemblies").GetArrayLength());
        Assert.Equal(6, proposal.GetProperty("bomItems").GetArrayLength());

        var request = new
        {
            expectedParentVersion = 1,
            confirmedSubassemblyKeys = new[] { "AIR-END", "ELECTRIC-MOTOR" },
            bomItemCodes = new[] { "AIR-FILTER-INLET", "OIL-FILTER" }
        };
        using var applyResponse = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/engineering-proposal/apply",
            request);
        Assert.Equal(HttpStatusCode.OK, applyResponse.StatusCode);
        using var applyDocument = JsonDocument.Parse(await applyResponse.Content.ReadAsStringAsync());
        Assert.Equal(2, applyDocument.RootElement.GetProperty("createdSubassemblies").GetArrayLength());
        Assert.Equal(2, applyDocument.RootElement.GetProperty("createdBomItems").GetArrayLength());

        using var bomResponse = await _client.GetAsync($"/api/v1/assets/{assetId}/bom");
        Assert.Equal(HttpStatusCode.OK, bomResponse.StatusCode);
        using var bomDocument = JsonDocument.Parse(await bomResponse.Content.ReadAsStringAsync());
        Assert.Equal(2, bomDocument.RootElement.GetArrayLength());
        foreach (var item in bomDocument.RootElement.EnumerateArray())
        {
            Assert.Equal(JsonValueKind.Null, item.GetProperty("quantity").ValueKind);
            Assert.Equal(JsonValueKind.Null, item.GetProperty("manufacturerPartNumber").ValueKind);
            Assert.Equal("NeedsReview", item.GetProperty("verificationStatus").GetString());
            Assert.StartsWith("DAB-", item.GetProperty("partNumber").GetString());
        }

        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var hiddenProposal = await tenantB.GetAsync(
            $"/api/v1/assets/{assetId}/engineering-proposal");
        Assert.Equal(HttpStatusCode.NotFound, hiddenProposal.StatusCode);

        using var retryResponse = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/engineering-proposal/apply",
            request);
        Assert.Equal(HttpStatusCode.OK, retryResponse.StatusCode);
        using var retryDocument = JsonDocument.Parse(await retryResponse.Content.ReadAsStringAsync());
        Assert.Equal(0, retryDocument.RootElement.GetProperty("createdSubassemblies").GetArrayLength());
        Assert.Equal(0, retryDocument.RootElement.GetProperty("createdBomItems").GetArrayLength());
        Assert.Equal(4, retryDocument.RootElement.GetProperty("skippedExisting").GetInt32());
    }

    [Theory]
    [InlineData("ROT", "CENTRIFUGAL-PUMP")]
    [InlineData("ROT", "ELECTRIC-MOTOR")]
    [InlineData("ROT", "GEARBOX")]
    [InlineData("ROT", "INDUSTRIAL-FAN")]
    [InlineData("AIR", "SCREW-COMPRESSOR")]
    [InlineData("AIR", "RECIPROCATING-COMPRESSOR")]
    [InlineData("AIR", "CENTRIFUGAL-COMPRESSOR")]
    [InlineData("AIR", "AIR-DRYER")]
    [InlineData("AIR", "AIR-RECEIVER")]
    [InlineData("AIR", "LINE-FILTER")]
    [InlineData("THERMAL-UTILITIES", "STEAM-BOILER")]
    [InlineData("THERMAL-UTILITIES", "CHILLER")]
    [InlineData("THERMAL-UTILITIES", "COOLING-TOWER")]
    [InlineData("THERMAL-UTILITIES", "HEAT-EXCHANGER")]
    [InlineData("ELECTRICAL", "POWER-TRANSFORMER")]
    [InlineData("ELECTRICAL", "DIESEL-GENERATOR")]
    [InlineData("ELECTRICAL", "MV-LV-SWITCHGEAR")]
    [InlineData("ELECTRICAL", "UPS")]
    [InlineData("FIRE-AND-SAFETY", "FIRE-PUMP")]
    [InlineData("FIRE-AND-SAFETY", "FIRE-EXTINGUISHER")]
    [InlineData("FIRE-AND-SAFETY", "GAS-DETECTOR")]
    [InlineData("MATERIAL-HANDLING", "OVERHEAD-CRANE")]
    [InlineData("MATERIAL-HANDLING", "INDUSTRIAL-ELEVATOR")]
    [InlineData("PRESSURE-EQUIPMENT", "PRESSURE-VESSEL")]
    [InlineData("WATER-TREATMENT", "WATER-TREATMENT-UNIT")]
    public async Task Every_starter_catalog_equipment_type_has_a_reviewable_tree_and_bom(
        string familyCode,
        string typeCode)
    {
        var assetId = await CreateAssetForTypeAsync(familyCode, typeCode);

        using var response = await _client.GetAsync(
            $"/api/v1/assets/{assetId}/engineering-proposal");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var proposal = document.RootElement;

        Assert.True(proposal.GetProperty("supported").GetBoolean());
        Assert.False(proposal.GetProperty("oemMatched").GetBoolean());
        Assert.NotEmpty(proposal.GetProperty("subassemblies").EnumerateArray());
        Assert.NotEmpty(proposal.GetProperty("bomItems").EnumerateArray());
        Assert.All(proposal.GetProperty("subassemblies").EnumerateArray(), child =>
            Assert.True(child.GetProperty("requiresInstalledConfirmation").GetBoolean()));
        Assert.All(proposal.GetProperty("bomItems").EnumerateArray(), item =>
        {
            Assert.Equal(JsonValueKind.Null, item.GetProperty("installedQuantity").ValueKind);
            Assert.Equal("NeedsReview", item.GetProperty("verificationStatus").GetString());
        });

        var childKeys = proposal.GetProperty("subassemblies").EnumerateArray()
            .Select(child => child.GetProperty("key").GetString()!)
            .ToArray();
        var bomKeys = proposal.GetProperty("bomItems").EnumerateArray()
            .Select(item => item.GetProperty("key").GetString()!)
            .ToArray();
        using var applyResponse = await _client.PostAsJsonAsync(
            $"/api/v1/assets/{assetId}/engineering-proposal/apply",
            new
            {
                expectedParentVersion = 1,
                confirmedSubassemblyKeys = childKeys,
                bomItemCodes = bomKeys
            });
        Assert.Equal(HttpStatusCode.OK, applyResponse.StatusCode);
        using var applied = JsonDocument.Parse(await applyResponse.Content.ReadAsStringAsync());
        Assert.Equal(childKeys.Length,
            applied.RootElement.GetProperty("createdSubassemblies").GetArrayLength());
        Assert.Equal(bomKeys.Length,
            applied.RootElement.GetProperty("createdBomItems").GetArrayLength());

        using var treeResponse = await _client.GetAsync(
            $"/api/v1/assets?siteId={ApiFactory.SiteA}&limit=200");
        Assert.Equal(HttpStatusCode.OK, treeResponse.StatusCode);
        using var allAssets = JsonDocument.Parse(await treeResponse.Content.ReadAsStringAsync());
        var childCount = allAssets.RootElement.EnumerateArray()
            .Count(asset => asset.TryGetProperty("parentAssetId", out var parentId) &&
                            parentId.ValueKind == JsonValueKind.String &&
                            parentId.GetGuid() == assetId);
        Assert.Equal(childKeys.Length, childCount);

        using var bomResponse = await _client.GetAsync($"/api/v1/assets/{assetId}/bom");
        Assert.Equal(HttpStatusCode.OK, bomResponse.StatusCode);
        using var bom = JsonDocument.Parse(await bomResponse.Content.ReadAsStringAsync());
        Assert.Equal(bomKeys.Length, bom.RootElement.GetArrayLength());
        Assert.All(bom.RootElement.EnumerateArray(), item =>
        {
            Assert.Equal(JsonValueKind.Null, item.GetProperty("quantity").ValueKind);
            Assert.Equal("NeedsReview", item.GetProperty("verificationStatus").GetString());
        });
    }

    private Task<Guid> CreateScrewCompressorAsync() =>
        CreateAssetForTypeAsync("AIR", "SCREW-COMPRESSOR");

    private async Task<Guid> CreateAssetForTypeAsync(string familyCode, string typeCode)
    {
        using var familyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = familyCode, name = familyCode });
        Assert.Equal(HttpStatusCode.Created, familyResponse.StatusCode);
        using var familyDocument = JsonDocument.Parse(await familyResponse.Content.ReadAsStringAsync());
        var familyId = familyDocument.RootElement.GetProperty("id").GetGuid();

        using var typeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{familyId}/types",
            new
            {
                code = typeCode,
                name = typeCode,
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        Assert.Equal(HttpStatusCode.Created, typeResponse.StatusCode);
        using var typeDocument = JsonDocument.Parse(await typeResponse.Content.ReadAsStringAsync());
        var typeId = typeDocument.RootElement.GetProperty("id").GetGuid();

        using var assetResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "ASSET-" + typeCode.Substring(0, Math.Min(typeCode.Length, 24)),
                name = typeCode,
                siteId = ApiFactory.SiteA,
                assetTypeId = typeId,
                specifications = new { }
            });
        Assert.Equal(HttpStatusCode.Created, assetResponse.StatusCode);
        using var assetDocument = JsonDocument.Parse(await assetResponse.Content.ReadAsStringAsync());
        return assetDocument.RootElement.GetProperty("id").GetGuid();
    }
}
