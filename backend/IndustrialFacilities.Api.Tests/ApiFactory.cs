using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace IndustrialFacilities.Api.Tests;

public sealed class ApiFactory : WebApplicationFactory<Program>
{
    public static readonly Guid TenantA = Guid.Parse("11111111-1111-4111-8111-111111111111");
    public static readonly Guid TenantB = Guid.Parse("22222222-2222-4222-8222-222222222222");
    public static readonly Guid SiteA = Guid.Parse("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa");
    public static readonly Guid SiteB = Guid.Parse("bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb");
    public static readonly Guid TestUser = Guid.Parse("99999999-9999-4999-8999-999999999999");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.ConfigureAppConfiguration((_, configuration) =>
        {
            configuration.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:DefaultConnection"] =
                    "Host=127.0.0.1;Port=5432;Database=ifcmms_test;Username=ifcmms;Password=ifcmms_test_password"
            });
        });

        builder.ConfigureTestServices(services =>
        {
            services.AddAuthentication(options =>
            {
                options.DefaultAuthenticateScheme = TestAuthenticationHandler.SchemeName;
                options.DefaultChallengeScheme = TestAuthenticationHandler.SchemeName;
                options.DefaultForbidScheme = TestAuthenticationHandler.SchemeName;
            })
            .AddScheme<Microsoft.AspNetCore.Authentication.AuthenticationSchemeOptions,
                TestAuthenticationHandler>(TestAuthenticationHandler.SchemeName, _ => { });
        });
    }

    public HttpClient CreateAuthenticatedClient(Guid? tenantId = null, string role = "AssetManager")
    {
        var client = CreateClient();
        client.DefaultRequestHeaders.Add("X-Test-Authenticated", "true");
        client.DefaultRequestHeaders.Add("X-Test-Tenant", (tenantId ?? TenantA).ToString());
        client.DefaultRequestHeaders.Add("X-Test-Role", role);
        return client;
    }

    public async Task ResetDatabaseAsync()
    {
        using var scope = Services.CreateScope();
        var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();

        await migrator.ApplyAsync();
        await db.Database.ExecuteSqlRawAsync(
            """
            TRUNCATE TABLE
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

        await db.SaveChangesAsync();
    }
}
