using IndustrialFacilities.Api.Security;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class OnboardingTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public OnboardingTests(ApiFactory factory) => _factory = factory;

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
    public async Task Setup_returns_only_configured_default_steps_and_real_completion_state()
    {
        using var response = await _client.GetAsync("/api/v1/onboarding/setup");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var root = document.RootElement;

        Assert.Equal(
            new[] { "workflowGuide" },
            root.GetProperty("requiredSteps").EnumerateArray().Select(x => x.GetString()).ToArray());
        Assert.False(root.GetProperty("hasContinuedToWorkspace").GetBoolean());
        var completion = root.GetProperty("completion");
        Assert.False(completion.GetProperty("workflowGuide").GetBoolean());
        Assert.True(completion.GetProperty("site").GetBoolean());
        Assert.False(completion.GetProperty("asset").GetBoolean());
        Assert.False(completion.GetProperty("workOrder").GetBoolean());
        Assert.Contains(
            root.GetProperty("supportedSteps").EnumerateArray(),
            item => item.GetProperty("id").GetString() == "bom");
    }

    [Fact]
    public async Task Asset_tree_step_requires_a_real_child_linked_to_a_parent_in_the_same_site()
    {
        using var familyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "TREE", name = "Tree test family" });
        Assert.Equal(HttpStatusCode.Created, familyResponse.StatusCode);
        using var familyDocument = JsonDocument.Parse(await familyResponse.Content.ReadAsStringAsync());
        var familyId = familyDocument.RootElement.GetProperty("id").GetGuid();

        using var typeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{familyId}/types",
            new
            {
                code = "TREE-EQUIPMENT",
                name = "Tree test equipment",
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        Assert.Equal(HttpStatusCode.Created, typeResponse.StatusCode);
        using var typeDocument = JsonDocument.Parse(await typeResponse.Content.ReadAsStringAsync());
        var assetTypeId = typeDocument.RootElement.GetProperty("id").GetGuid();

        async Task<Guid> CreateAsset(string code, string name, Guid? parentAssetId)
        {
            using var response = await _client.PostAsJsonAsync(
                "/api/v1/assets",
                new
                {
                    code,
                    name,
                    siteId = ApiFactory.SiteA,
                    assetTypeId,
                    parentAssetId,
                    status = "inService",
                    criticality = "medium",
                    specifications = new { }
                });
            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            return document.RootElement.GetProperty("id").GetGuid();
        }

        var parentId = await CreateAsset(
            "TREE-PARENT-001",
            "Tree parent equipment",
            parentAssetId: null);

        using var beforeChild = await _client.GetAsync("/api/v1/onboarding/setup");
        using var beforeChildDocument = JsonDocument.Parse(await beforeChild.Content.ReadAsStringAsync());
        Assert.False(
            beforeChildDocument.RootElement.GetProperty("completion")
                .GetProperty("assetTree").GetBoolean());

        await CreateAsset(
            "TREE-CHILD-001",
            "Tree child equipment",
            parentId);

        using var afterChild = await _client.GetAsync("/api/v1/onboarding/setup");
        using var afterChildDocument = JsonDocument.Parse(await afterChild.Content.ReadAsStringAsync());
        Assert.True(
            afterChildDocument.RootElement.GetProperty("completion")
                .GetProperty("assetTree").GetBoolean());
    }

    [Fact]
    public async Task Inspection_step_requires_a_form_linked_to_a_real_equipment_record()
    {
        using var familyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "ROT", name = "Rotating equipment" });
        Assert.Equal(HttpStatusCode.Created, familyResponse.StatusCode);
        using var familyDocument = JsonDocument.Parse(await familyResponse.Content.ReadAsStringAsync());
        var familyId = familyDocument.RootElement.GetProperty("id").GetGuid();

        using var typeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{familyId}/types",
            new
            {
                code = "CENTRIFUGAL-PUMP",
                name = "Centrifugal pump",
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        Assert.Equal(HttpStatusCode.Created, typeResponse.StatusCode);
        using var typeDocument = JsonDocument.Parse(await typeResponse.Content.ReadAsStringAsync());
        var assetTypeId = typeDocument.RootElement.GetProperty("id").GetGuid();

        using var assetResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-ONBOARD-001",
                name = "Onboarding test pump",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                manufacturer = "Test OEM",
                model = "CP-ONB",
                status = "inService",
                criticality = "medium",
                specifications = new { }
            });
        Assert.Equal(HttpStatusCode.Created, assetResponse.StatusCode);
        using var assetDocument = JsonDocument.Parse(await assetResponse.Content.ReadAsStringAsync());
        var assetId = assetDocument.RootElement.GetProperty("id").GetGuid();

        using var templateResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            new
            {
                code = "INSPECTION-EQUIPMENT-ONBOARDING",
                title = "Equipment onboarding inspection",
                category = "inspection",
                schema = new
                {
                    kind = "inspection-checklist",
                    fields = new[]
                    {
                        new
                        {
                            code = "result",
                            label = "نتیجه بازرسی",
                            dataType = "text",
                            required = false
                        }
                    }
                }
            });
        Assert.Equal(HttpStatusCode.Created, templateResponse.StatusCode);
        var template = await templateResponse.Content.ReadFromJsonAsync<
            IndustrialFacilities.Api.Features.Forms.FormTemplateResponse>();
        Assert.NotNull(template);

        using var unlinkedSetup = await _client.GetAsync("/api/v1/onboarding/setup");
        using var unlinkedDocument = JsonDocument.Parse(await unlinkedSetup.Content.ReadAsStringAsync());
        Assert.False(
            unlinkedDocument.RootElement.GetProperty("completion")
                .GetProperty("inspectionForm").GetBoolean());

        using var submissionResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId,
                workOrderId = (Guid?)null,
                values = new { result = "pass" }
            });
        Assert.Equal(HttpStatusCode.Created, submissionResponse.StatusCode);

        using var linkedSetup = await _client.GetAsync("/api/v1/onboarding/setup");
        using var linkedDocument = JsonDocument.Parse(await linkedSetup.Content.ReadAsStringAsync());
        Assert.True(
            linkedDocument.RootElement.GetProperty("completion")
                .GetProperty("inspectionForm").GetBoolean());
    }

    [Fact]
    public async Task Only_tenant_admin_can_change_required_steps_and_other_tenants_remain_isolated()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);

        using var save = await _client.PutAsJsonAsync(
            "/api/v1/onboarding/settings",
            new { requiredSteps = new[] { "workOrder", "asset", "site", "workflowGuide" } });
        Assert.Equal(HttpStatusCode.OK, save.StatusCode);

        using var savedDocument = JsonDocument.Parse(await save.Content.ReadAsStringAsync());
        Assert.Equal(
            new[] { "workflowGuide", "site", "asset", "workOrder" },
            savedDocument.RootElement.GetProperty("requiredSteps")
                .EnumerateArray().Select(x => x.GetString()).ToArray());

        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var tenantBSetup = await tenantB.GetAsync("/api/v1/onboarding/setup");
        using var tenantBDocument = JsonDocument.Parse(await tenantBSetup.Content.ReadAsStringAsync());
        Assert.Equal(
            new[] { "workflowGuide" },
            tenantBDocument.RootElement.GetProperty("requiredSteps")
                .EnumerateArray().Select(x => x.GetString()).ToArray());
    }

    [Fact]
    public async Task Workflow_guide_is_always_required_and_first_even_when_admin_omits_it()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);

        using var saveOperationalSteps = await _client.PutAsJsonAsync(
            "/api/v1/onboarding/settings",
            new { requiredSteps = new[] { "workOrder", "asset" } });
        Assert.Equal(HttpStatusCode.OK, saveOperationalSteps.StatusCode);
        using var operationalDocument = JsonDocument.Parse(await saveOperationalSteps.Content.ReadAsStringAsync());
        Assert.Equal(
            new[] { "workflowGuide", "asset", "workOrder" },
            operationalDocument.RootElement.GetProperty("requiredSteps")
                .EnumerateArray().Select(x => x.GetString()).ToArray());

        using var saveNoOperationalSteps = await _client.PutAsJsonAsync(
            "/api/v1/onboarding/settings",
            new { requiredSteps = Array.Empty<string>() });
        Assert.Equal(HttpStatusCode.OK, saveNoOperationalSteps.StatusCode);
        using var emptyDocument = JsonDocument.Parse(await saveNoOperationalSteps.Content.ReadAsStringAsync());
        Assert.Equal(
            new[] { "workflowGuide" },
            emptyDocument.RootElement.GetProperty("requiredSteps")
                .EnumerateArray().Select(x => x.GetString()).ToArray());
    }

    [Fact]
    public async Task Asset_manager_cannot_change_tenant_onboarding_policy()
    {
        using var response = await _client.PutAsJsonAsync(
            "/api/v1/onboarding/settings",
            new { requiredSteps = new[] { "asset", "workOrder" } });

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }

    [Fact]
    public async Task Unknown_required_step_is_rejected()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);
        using var response = await _client.PutAsJsonAsync(
            "/api/v1/onboarding/settings",
            new { requiredSteps = new[] { "asset", "showAllPmLibrary" } });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task Workflow_guide_acknowledgement_is_saved_per_member_not_per_tenant()
    {
        using var acknowledge = await _client.PostAsync(
            "/api/v1/onboarding/acknowledge-workflow-guide",
            content: null);
        Assert.Equal(HttpStatusCode.OK, acknowledge.StatusCode);

        using var ownSetup = await _client.GetAsync("/api/v1/onboarding/setup");
        using var ownDocument = JsonDocument.Parse(await ownSetup.Content.ReadAsStringAsync());
        Assert.True(
            ownDocument.RootElement.GetProperty("completion")
                .GetProperty("workflowGuide").GetBoolean());

        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var otherSetup = await tenantB.GetAsync("/api/v1/onboarding/setup");
        using var otherDocument = JsonDocument.Parse(await otherSetup.Content.ReadAsStringAsync());
        Assert.False(
            otherDocument.RootElement.GetProperty("completion")
                .GetProperty("workflowGuide").GetBoolean());
    }

    [Fact]
    public async Task Member_can_continue_to_workspace_without_falsely_completing_operational_steps()
    {
        using var before = await _client.GetAsync("/api/v1/onboarding/setup");
        using var beforeDocument = JsonDocument.Parse(await before.Content.ReadAsStringAsync());
        Assert.False(beforeDocument.RootElement.GetProperty("hasContinuedToWorkspace").GetBoolean());

        using var continueResponse = await _client.PostAsync(
            "/api/v1/onboarding/continue-to-workspace",
            content: null);
        Assert.Equal(HttpStatusCode.OK, continueResponse.StatusCode);
        using var continuedDocument = JsonDocument.Parse(await continueResponse.Content.ReadAsStringAsync());
        var root = continuedDocument.RootElement;
        Assert.True(root.GetProperty("hasContinuedToWorkspace").GetBoolean());

        var completion = root.GetProperty("completion");
        Assert.False(completion.GetProperty("workflowGuide").GetBoolean());
        Assert.False(completion.GetProperty("asset").GetBoolean());
        Assert.False(completion.GetProperty("assetTree").GetBoolean());
        Assert.False(completion.GetProperty("bom").GetBoolean());
        Assert.False(completion.GetProperty("workOrder").GetBoolean());

        using var otherTenant = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var otherSetup = await otherTenant.GetAsync("/api/v1/onboarding/setup");
        using var otherDocument = JsonDocument.Parse(await otherSetup.Content.ReadAsStringAsync());
        Assert.False(otherDocument.RootElement.GetProperty("hasContinuedToWorkspace").GetBoolean());

        using var repeat = await _client.PostAsync(
            "/api/v1/onboarding/continue-to-workspace",
            content: null);
        Assert.Equal(HttpStatusCode.OK, repeat.StatusCode);
        using var repeatDocument = JsonDocument.Parse(await repeat.Content.ReadAsStringAsync());
        Assert.True(repeatDocument.RootElement.GetProperty("hasContinuedToWorkspace").GetBoolean());
    }

}
