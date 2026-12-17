using System.Security.Claims;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using OpenIddict.Abstractions;
using Xunit;
using static OpenIddict.Abstractions.OpenIddictConstants;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class TenantMembershipSessionRevocationTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public TenantMembershipSessionRevocationTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Revoking_tenant_membership_atomically_revokes_all_openiddict_authorizations()
    {
        const string email = "revoked.technician@factory.example";
        var userId = Guid.Parse("88888888-8888-4888-8888-888888888888");
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);

        string authorizationId;
        using (var scope = _factory.Services.CreateScope())
        {
            var services = scope.ServiceProvider;
            var users = services.GetRequiredService<UserManager<ApplicationUser>>();
            var user = new ApplicationUser
            {
                Id = userId,
                UserName = email,
                Email = email,
                EmailConfirmed = true
            };
            var created = await users.CreateAsync(user, "Daberia-Revoke-2026!");
            Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(error => error.Description)));

            var db = services.GetRequiredService<FacilitiesDbContext>();
            var now = DateTimeOffset.UtcNow;
            var membership = new TenantMembership
            {
                Id = Guid.NewGuid(),
                TenantId = ApiFactory.TenantA,
                UserId = userId,
                DisplayName = "Technician to revoke",
                Email = email,
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = ApiFactory.TestUser,
                Version = 1
            };
            db.TenantMemberships.Add(membership);
            db.TenantMembershipRoles.Add(new TenantMembershipRole
            {
                MembershipId = membership.Id,
                RoleCode = TenantRoleCodes.Technician,
                AssignedAtUtc = now,
                AssignedByUserId = ApiFactory.TestUser
            });
            await db.SaveChangesAsync();

            var applications = services.GetRequiredService<IOpenIddictApplicationManager>();
            var application = await applications.CreateAsync(new OpenIddictApplicationDescriptor
            {
                ApplicationType = ApplicationTypes.Native,
                ClientId = "membership-revocation-test",
                ClientType = ClientTypes.Public,
                ConsentType = ConsentTypes.Explicit
            });
            var applicationId = await applications.GetIdAsync(application);

            var authorizations = services.GetRequiredService<IOpenIddictAuthorizationManager>();
            var descriptor = new OpenIddictAuthorizationDescriptor
            {
                ApplicationId = applicationId,
                Principal = new ClaimsPrincipal(new ClaimsIdentity(
                    [new Claim("tenant_id", ApiFactory.TenantA.ToString("D"))],
                    "membership-revocation-test")),
                Subject = userId.ToString("D"),
                Status = Statuses.Valid,
                Type = AuthorizationTypes.Permanent
            };
            descriptor.Scopes.Add(Scopes.OpenId);
            descriptor.Scopes.Add("daberia-api");
            var authorization = await authorizations.CreateAsync(descriptor);
            authorizationId = (await authorizations.GetIdAsync(authorization))!;
            Assert.False(string.IsNullOrWhiteSpace(authorizationId));
        }

        using var client = _factory.CreateAuthenticatedClient();
        using var response = await client.DeleteAsync($"/api/v1/access/members/{userId:D}");
        Assert.Equal(System.Net.HttpStatusCode.NoContent, response.StatusCode);

        using var verifyScope = _factory.Services.CreateScope();
        var verifyDb = verifyScope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var revokedMembership = await verifyDb.TenantMemberships.SingleAsync(
            item => item.TenantId == ApiFactory.TenantA && item.UserId == userId);
        Assert.False(revokedMembership.IsActive);
        Assert.NotNull(revokedMembership.RevokedAtUtc);

        var verifyAuthorizations = verifyScope.ServiceProvider.GetRequiredService<IOpenIddictAuthorizationManager>();
        var persistedAuthorization = await verifyAuthorizations.FindByIdAsync(authorizationId);
        Assert.NotNull(persistedAuthorization);
        Assert.Equal(Statuses.Revoked, await verifyAuthorizations.GetStatusAsync(persistedAuthorization));

        var audit = await verifyDb.AuditEvents.SingleAsync(
            item => item.TenantId == ApiFactory.TenantA &&
                    item.EntityType == "TenantMembership" &&
                    item.EntityId == revokedMembership.Id &&
                    item.Action == "Revoked");
        Assert.Contains("revokedAuthorizationCount", audit.DetailsJson, StringComparison.Ordinal);
    }
}
