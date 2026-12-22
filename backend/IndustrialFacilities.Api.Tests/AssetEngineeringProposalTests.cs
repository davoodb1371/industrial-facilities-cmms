using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Features.Assets;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class AssetEngineeringProposalTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOptions = CreateJsonOptions();
    private readonly ApiFactory _factory; private HttpClient _client=null!; private Guid _parentId;
    public AssetEngineeringProposalTests(ApiFactory factory)=>_factory=factory;
    public async Task InitializeAsync(){
        await _factory.ResetDatabaseAsync();_client=_factory.CreateAuthenticatedClient();
        using var f=await _client.PostAsJsonAsync("/api/v1/asset-families",new{code="AIR",name="هوای فشرده"});
        Assert.Equal(HttpStatusCode.Created,f.StatusCode);var family=await f.Content.ReadFromJsonAsync<AssetFamilyResponse>();
        using var t=await _client.PostAsJsonAsync($"/api/v1/asset-families/{family!.Id}/types",new{code="SCREW-COMPRESSOR",name="کمپرسور اسکرو",specificationSchema=new{fields=Array.Empty<object>()}});
        Assert.Equal(HttpStatusCode.Created,t.StatusCode);var type=await t.Content.ReadFromJsonAsync<AssetTypeResponse>();
        using var a=await _client.PostAsJsonAsync("/api/v1/assets",new{code="AC-100",name="کمپرسور اسکرو",siteId=ApiFactory.SiteA,assetTypeId=type!.Id,manufacturer="Maker",model="Model-X",specifications=new{}});
        Assert.Equal(HttpStatusCode.Created,a.StatusCode);_parentId=(await a.Content.ReadFromJsonAsync<AssetResponse>(JsonOptions))!.Id;
    }
    public Task DisposeAsync(){_client.Dispose();return Task.CompletedTask;}

    private static JsonSerializerOptions CreateJsonOptions()
    {
        var options = new JsonSerializerOptions(JsonSerializerDefaults.Web);
        options.Converters.Add(new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
        return options;
    }

    [Fact] public async Task Generic_proposal_never_invents_OEM_or_installed_quantity(){
        using var r=await _client.GetAsync($"/api/v1/assets/{_parentId}/engineering-proposal");Assert.Equal(HttpStatusCode.OK,r.StatusCode);
        using var d=JsonDocument.Parse(await r.Content.ReadAsStringAsync());var root=d.RootElement;
        Assert.True(root.GetProperty("supported").GetBoolean());Assert.False(root.GetProperty("oemMatched").GetBoolean());
        Assert.Equal(5,root.GetProperty("subassemblies").GetArrayLength());Assert.Equal(6,root.GetProperty("bomItems").GetArrayLength());
        foreach(var x in root.GetProperty("bomItems").EnumerateArray()){Assert.Equal(JsonValueKind.Null,x.GetProperty("installedQuantity").ValueKind);Assert.Equal(JsonValueKind.Null,x.GetProperty("manufacturerPartNumber").ValueKind);Assert.Equal("NeedsReview",x.GetProperty("verificationStatus").GetString());}
    }
    [Fact] public async Task Apply_persists_children_and_reviewable_BOM_as_single_batch(){
        using var p=await _client.GetAsync($"/api/v1/assets/{_parentId}/engineering-proposal");using var d=JsonDocument.Parse(await p.Content.ReadAsStringAsync());
        using var r=await _client.PostAsJsonAsync($"/api/v1/assets/{_parentId}/engineering-proposal/apply",new{
            expectedParentVersion=d.RootElement.GetProperty("parentVersion").GetInt32(),confirmedSubassemblyKeys=new[]{"AIR-END","ELECTRIC-MOTOR"},bomItemCodes=new[]{"AIR-FILTER-INLET","OIL-FILTER"}});
        Assert.Equal(HttpStatusCode.OK,r.StatusCode);using var scope=_factory.Services.CreateScope();var db=scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var children=await db.Assets.Where(x=>x.ParentAssetId==_parentId).ToListAsync();Assert.Equal(2,children.Count);
        Assert.All(children,x=>{Assert.Equal(ApiFactory.TenantA,x.TenantId);Assert.Equal(ApiFactory.SiteA,x.SiteId);Assert.Null(x.Manufacturer);Assert.Null(x.Model);});
        var motor=children.Single(x=>x.Code.EndsWith("-MTR",StringComparison.Ordinal));
        var motorType=await db.AssetTypes.SingleAsync(x=>x.Id==motor.AssetTypeId);
        Assert.Equal("ELECTRIC-MOTOR",motorType.Code);
        using var pmResponse=await _client.PostAsJsonAsync($"/api/v1/reference-plant/assets/{motor.Id}/install-maintenance",new{});
        Assert.Equal(HttpStatusCode.OK,pmResponse.StatusCode);
        Assert.True(await db.PreventiveMaintenancePlans.AnyAsync(x=>x.AssetId==motor.Id));
        Assert.True(await db.AssetFormTemplateLinks.AnyAsync(x=>x.AssetId==motor.Id));
        var bom=await db.AssetBomItems.Where(x=>x.AssetId==_parentId).ToListAsync();Assert.Equal(2,bom.Count);
        Assert.All(bom,x=>{Assert.Null(x.Quantity);Assert.Null(x.ManufacturerPartNumber);Assert.Equal("NeedsReview",x.VerificationStatus);Assert.Null(x.InventoryItemCode);});
        Assert.True(await db.AuditEvents.AnyAsync(x=>x.EntityType=="AssetEngineeringProposal"&&x.EntityId==_parentId&&x.Action=="Applied"));
    }
}
