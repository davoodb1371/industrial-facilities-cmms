using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace IndustrialFacilities.Api.Tests;

public class ApiFactory : WebApplicationFactory<Program>
{
    protected virtual bool OpenIddictServerEnabledForTests => false;
    protected virtual bool UseTestAuthenticationForIntegrationTests => true;
    public static readonly Guid TenantA = Guid.Parse("11111111-1111-4111-8111-111111111111");
    public static readonly Guid TenantB = Guid.Parse("22222222-2222-4222-8222-222222222222");
    public static readonly Guid SiteA = Guid.Parse("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
    public static readonly Guid SiteB = Guid.Parse("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
    public static readonly Guid TestUser = Guid.Parse("99999999-9999-4999-8999-999999999999");
    public static readonly Guid MembershipA = Guid.Parse("aaaaaaaa-0000-4000-8000-000000000001");
    public static readonly Guid MembershipB = Guid.Parse("bbbbbbbb-0000-4000-8000-000000000002");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Development");
        builder.ConfigureAppConfiguration((_, configuration) =>
        {
            configuration.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:DefaultConnection"] =
                    "Host=127.0.0.1;Port=5432;Database=ifcmms_test;Username=ifcmms;Password=ifcmms_test_password",
                ["Authentication:DevelopmentSigningKey"] = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
                ["Authentication:DevelopmentIssuer"] = "ifcmms-local-demo",
                ["Authentication:DevelopmentAudience"] = "ifcmms-local-client",
                ["Demo:EnableLocalLogin"] = "true",
                // The hosted scheduler is disabled in integration tests; tests control DB setup explicitly.
                ["PreventiveMaintenance:SchedulerEnabled"] = "false",
                ["Idempotency:CleanupEnabled"] = "false",
                ["OpenIddict:ServerEnabled"] = OpenIddictServerEnabledForTests.ToString(),
                ["Email:PublicBaseUrl"] = "https://localhost",
                ["DevelopmentAuth:Username"] = "demo-admin",
                ["DevelopmentAuth:Password"] = "Demo-Only-2026!",
                ["DevelopmentAuth:UserId"] = "99999999-9999-4999-8999-999999999999",
                ["DevelopmentAuth:TenantId"] = "7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001"
            });
        });

        builder.ConfigureTestServices(services =>
        {
            services.RemoveAll<ITransactionalEmailSender>();
            services.AddSingleton<TestTransactionalEmailSender>();
            services.AddSingleton<ITransactionalEmailSender>(
                provider => provider.GetRequiredService<TestTransactionalEmailSender>());

            if (UseTestAuthenticationForIntegrationTests)
            {
                services.AddAuthentication(options =>
                {
                    options.DefaultAuthenticateScheme = TestAuthenticationHandler.SchemeName;
                    options.DefaultChallengeScheme = TestAuthenticationHandler.SchemeName;
                    options.DefaultForbidScheme = TestAuthenticationHandler.SchemeName;
                })
                .AddScheme<Microsoft.AspNetCore.Authentication.AuthenticationSchemeOptions,
                    TestAuthenticationHandler>(TestAuthenticationHandler.SchemeName, _ => { });
            }
        });
    }

    public HttpClient CreateAuthenticatedClient(Guid? tenantId = null, Guid? userId = null)
    {
        var client = CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-Authenticated", "true");
        client.DefaultRequestHeaders.Add("X-Test-Tenant", (tenantId ?? TenantA).ToString());
        client.DefaultRequestHeaders.Add("X-Test-User", (userId ?? TestUser).ToString());
        return client;
    }

    public async Task SetMembershipRolesAsync(Guid tenantId, params string[] roleCodes)
    {
        using var scope = Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var membership = await db.TenantMemberships.SingleAsync(
            x => x.TenantId == tenantId && x.UserId == TestUser);

        var existingRoles = await db.TenantMembershipRoles
            .Where(x => x.MembershipId == membership.Id)
            .ToListAsync();
        db.TenantMembershipRoles.RemoveRange(existingRoles);

        var now = DateTimeOffset.UtcNow;
        db.TenantMembershipRoles.AddRange(roleCodes.Select(roleCode =>
            new TenantMembershipRole
            {
                MembershipId = membership.Id,
                RoleCode = roleCode,
                AssignedAtUtc = now,
                AssignedByUserId = TestUser
            }));

        await db.SaveChangesAsync();
    }

    public async Task SetMembershipActiveAsync(Guid tenantId, bool isActive)
    {
        using var scope = Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var membership = await db.TenantMemberships.SingleAsync(
            x => x.TenantId == tenantId && x.UserId == TestUser);
        membership.IsActive = isActive;
        membership.RevokedAtUtc = isActive ? null : DateTimeOffset.UtcNow;
        membership.Version++;
        await db.SaveChangesAsync();
    }

    public async Task ResetDatabaseAsync()
    {
        using var scope = Services.CreateScope();
        var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();

        // IFCMMS_TEST_DATABASE_SAFETY_GUARD
        var databaseName = db.Database.GetDbConnection().Database;
        if (!string.Equals(databaseName, "ifcmms_test", StringComparison.Ordinal))
        {
            throw new InvalidOperationException($"Refusing to reset non-test database '{databaseName}'. Expected 'ifcmms_test'.");
        }


        await migrator.ApplyAsync();
        await db.Database.ExecuteSqlRawAsync(
            """
            TRUNCATE TABLE
                "AspNetUserTokens",
                "AspNetUserLogins",
                "AspNetUserRoles",
                "AspNetUserClaims",
                "AspNetRoleClaims",
                "AspNetUsers",
                "AspNetRoles",
                "OpenIddictTokens",
                "OpenIddictAuthorizations",
                "OpenIddictScopes",
                "OpenIddictApplications",
                "FormSubmissions",
                "IdempotencyRecords",
                "AssetBillOfMaterialItems",
                "TenantOnboardingSettings",
                "TenantUserOnboardingProgress",
                "ControlledFormTemplates",
                "PreventiveMaintenanceOccurrences",
                "PreventiveMaintenancePlans",
                "WorkOrderStatusHistory",
                "WorkOrders",
                "TenantMembershipRoles",
                "TenantMemberships",
                "AuditEvents",
                "Assets",
                "FunctionalLocations",
                "AssetTypes",
                "AssetFamilies",
                "Sites",
                "Tenants"
            RESTART IDENTITY CASCADE;
            """);

        var now = DateTimeOffset.UtcNow;
        db.Tenants.AddRange(
            new Tenant
            {
                Id = TenantA,
                Code = "TENANT-A",
                Name = "Tenant A",
                CreatedAtUtc = now
            },
            new Tenant
            {
                Id = TenantB,
                Code = "TENANT-B",
                Name = "Tenant B",
                CreatedAtUtc = now
            });

        db.Sites.AddRange(
            new Site
            {
                Id = SiteA,
                TenantId = TenantA,
                Code = "PLANT-A",
                Name = "Plant A",
                TimeZoneId = "Asia/Tehran",
                CreatedAtUtc = now,
                UpdatedAtUtc = now
            },
            new Site
            {
                Id = SiteB,
                TenantId = TenantB,
                Code = "PLANT-B",
                Name = "Plant B",
                TimeZoneId = "Asia/Tehran",
                CreatedAtUtc = now,
                UpdatedAtUtc = now
            });

        db.TenantMemberships.AddRange(
            new TenantMembership
            {
                Id = MembershipA,
                TenantId = TenantA,
                UserId = TestUser,
                IsActive = true,
                CreatedAtUtc = now
            },
            new TenantMembership
            {
                Id = MembershipB,
                TenantId = TenantB,
                UserId = TestUser,
                IsActive = true,
                CreatedAtUtc = now
            });

        db.TenantMembershipRoles.AddRange(
            new TenantMembershipRole
            {
                MembershipId = MembershipA,
                RoleCode = TenantRoleCodes.AssetManager,
                AssignedAtUtc = now,
                AssignedByUserId = TestUser
            },
            new TenantMembershipRole
            {
                MembershipId = MembershipB,
                RoleCode = TenantRoleCodes.AssetManager,
                AssignedAtUtc = now,
                AssignedByUserId = TestUser
            });

        await db.SaveChangesAsync();
    }
}
