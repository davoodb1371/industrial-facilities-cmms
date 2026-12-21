using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class TenantAdminBootstrapperTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public TenantAdminBootstrapperTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Bootstrap_creates_the_first_identity_account_membership_and_admin_role_once()
    {
        using var scope = _factory.Services.CreateScope();
        var bootstrapper = scope.ServiceProvider.GetRequiredService<TenantAdminBootstrapper>();
        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<IndustrialFacilities.Api.Domain.Entities.ApplicationUser>>();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();

        var userId = await bootstrapper.BootstrapAsync(
            "tenant-a",
            "initial.admin@example.com",
            "Initial Administrator",
            "Bootstrap-Admin-2026!");

        var user = await userManager.FindByIdAsync(userId.ToString());
        Assert.NotNull(user);
        Assert.Equal("initial.admin@example.com", user.Email);
        Assert.True(user.EmailConfirmed);
        Assert.True(await userManager.CheckPasswordAsync(user, "Bootstrap-Admin-2026!"));

        var membership = await db.TenantMemberships.SingleAsync(
            item => item.TenantId == ApiFactory.TenantA && item.UserId == userId);
        Assert.True(membership.IsActive);
        Assert.Null(membership.RevokedAtUtc);
        Assert.Equal("Initial Administrator", membership.DisplayName);

        var role = await db.TenantMembershipRoles.SingleAsync(
            item => item.MembershipId == membership.Id);
        Assert.Equal(TenantRoleCodes.TenantAdmin, role.RoleCode);

        var audit = await db.AuditEvents.SingleAsync(
            item => item.EntityId == membership.Id);
        Assert.Equal("InitialTenantAdminBootstrapped", audit.Action);
        Assert.DoesNotContain("Bootstrap-Admin-2026!", audit.DetailsJson, StringComparison.Ordinal);

        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            bootstrapper.BootstrapAsync(
                "TENANT-A",
                "second.admin@example.com",
                "Second Administrator",
                "Bootstrap-Admin-2027!"));
    }

    [Fact]
    public async Task Bootstrap_rejects_unknown_organization_without_creating_an_identity_user()
    {
        using var scope = _factory.Services.CreateScope();
        var bootstrapper = scope.ServiceProvider.GetRequiredService<TenantAdminBootstrapper>();
        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<IndustrialFacilities.Api.Domain.Entities.ApplicationUser>>();

        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            bootstrapper.BootstrapAsync(
                "UNKNOWN",
                "no.admin@example.com",
                "No Admin",
                "Bootstrap-Admin-2026!"));

        Assert.Null(await userManager.FindByEmailAsync("no.admin@example.com"));
    }
}
