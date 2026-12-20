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
            new[] { "workflowGuide", "site", "asset", "workOrder" },
            root.GetProperty("requiredSteps").EnumerateArray().Select(x => x.GetString()).ToArray());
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
    public async Task Only_tenant_admin_can_change_required_steps_and_other_tenants_remain_isolated()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);

        using var save = await _client.PutAsJsonAsync(
            "/api/v1/onboarding/settings",
            new { requiredSteps = new[] { "asset", "bom", "maintenancePlan" } });
        Assert.Equal(HttpStatusCode.OK, save.StatusCode);

        using var savedDocument = JsonDocument.Parse(await save.Content.ReadAsStringAsync());
        Assert.Equal(
            new[] { "asset", "bom", "maintenancePlan" },
            savedDocument.RootElement.GetProperty("requiredSteps")
                .EnumerateArray().Select(x => x.GetString()).ToArray());

        using var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var tenantBSetup = await tenantB.GetAsync("/api/v1/onboarding/setup");
        using var tenantBDocument = JsonDocument.Parse(await tenantBSetup.Content.ReadAsStringAsync());
        Assert.Equal(
            new[] { "workflowGuide", "site", "asset", "workOrder" },
            tenantBDocument.RootElement.GetProperty("requiredSteps")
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

}
