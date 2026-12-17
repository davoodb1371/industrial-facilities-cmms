using System.Text.Json;
using System.Text.Json.Serialization;
using System.Security.Cryptography.X509Certificates;
using System.Threading.RateLimiting;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Features.Assets;
using IndustrialFacilities.Api.Features.Access;
using IndustrialFacilities.Api.Features.Development;
using IndustrialFacilities.Api.Features.Forms;
using IndustrialFacilities.Api.Features.Intelligence;
using IndustrialFacilities.Api.Features.Identity;
using IndustrialFacilities.Api.Features.PreventiveMaintenance;
using IndustrialFacilities.Api.Features.ReferencePlant;
using IndustrialFacilities.Api.Features.WorkOrders;
using IndustrialFacilities.Api.Infrastructure;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using OpenIddict.Abstractions;
using OpenIddict.Server.AspNetCore;
using static OpenIddict.Abstractions.OpenIddictConstants;

var builder = WebApplication.CreateBuilder(args);

// Production and staging must validate tokens from an explicitly configured HTTPS OIDC issuer.
if (!builder.Environment.IsDevelopment())
{
    ProductionAuthenticationConfiguration.Validate(builder.Configuration);
}

builder.Services.AddProblemDetails();
builder.Services.AddHttpContextAccessor();
builder.Services.AddScoped<RequestActor>();
builder.Services.AddScoped<SchemaMigrator>();
builder.Services.AddScoped<DevelopmentDemoSeeder>();
builder.Services.AddScoped<PreventiveMaintenanceDueOrderService>();
if (builder.Configuration.GetValue("PreventiveMaintenance:SchedulerEnabled", true))
{
    builder.Services.AddHostedService<PreventiveMaintenanceScheduler>();
}
builder.Services.AddScoped<IAuthorizationHandler, TenantMembershipAuthorizationHandler>();

var connectionString = builder.Configuration.GetConnectionString("DefaultConnection")
    ?? "Host=127.0.0.1;Port=5432;Database=ifcmms_dev;Username=ifcmms;Password=local_dev_only";

builder.Services.AddHttpClient("maintenance-ai", client =>
{
    client.Timeout = TimeSpan.FromSeconds(45);
});

builder.Services.AddDbContext<FacilitiesDbContext>(options =>
    options.UseNpgsql(connectionString));

builder.Services.AddDbContext<AuthenticationDbContext>(options =>
    options.UseNpgsql(connectionString).UseOpenIddict<Guid>());

builder.Services.AddIdentity<ApplicationUser, IdentityRole<Guid>>(options =>
{
    options.User.RequireUniqueEmail = true;
    options.SignIn.RequireConfirmedEmail = true;
    options.Password.RequiredLength = 12;
    options.Password.RequireDigit = true;
    options.Password.RequireLowercase = true;
    options.Password.RequireUppercase = true;
    options.Password.RequireNonAlphanumeric = true;
    options.Lockout.AllowedForNewUsers = true;
    options.Lockout.MaxFailedAccessAttempts = 5;
    options.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(15);
})
.AddEntityFrameworkStores<AuthenticationDbContext>()
.AddDefaultTokenProviders();

builder.Services.ConfigureApplicationCookie(options =>
{
    options.Cookie.Name = builder.Environment.IsDevelopment() ? "Daberia.Auth" : "__Host-Daberia.Auth";
    options.Cookie.HttpOnly = true;
    options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
        ? CookieSecurePolicy.SameAsRequest
        : CookieSecurePolicy.Always;
    options.Cookie.SameSite = SameSiteMode.Lax;
    options.ExpireTimeSpan = TimeSpan.FromHours(8);
    options.SlidingExpiration = true;
    options.LoginPath = "/auth/login";
});

builder.Services.AddAntiforgery(options =>
{
    options.Cookie.Name = builder.Environment.IsDevelopment() ? "Daberia.Antiforgery" : "__Host-Daberia.Antiforgery";
    options.Cookie.HttpOnly = true;
    options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
        ? CookieSecurePolicy.SameAsRequest
        : CookieSecurePolicy.Always;
    options.Cookie.SameSite = SameSiteMode.Lax;
    options.FormFieldName = "__RequestVerificationToken";
});

builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddPolicy("identity-login", context =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 5,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0,
                AutoReplenishment = true
            }));
});

builder.Services.AddScoped<IdentityBootstrapService>();

builder.Services.ConfigureHttpJsonOptions(options =>
{
    options.SerializerOptions.Converters.Add(
        new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
});

builder.Services.AddAuthentication(options =>
{
    // API requests use bearer tokens by default. Interactive OIDC endpoints explicitly
    // authenticate the Identity application cookie.
    options.DefaultScheme = JwtBearerDefaults.AuthenticationScheme;
    options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
    options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
}).AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.RequireHttpsMetadata = !builder.Environment.IsDevelopment();

        var developmentSigningKey = builder.Configuration["Authentication:DevelopmentSigningKey"];
        if (builder.Environment.IsDevelopment() && !string.IsNullOrWhiteSpace(developmentSigningKey))
        {
            byte[] keyBytes;
            try
            {
                keyBytes = Convert.FromBase64String(developmentSigningKey);
            }
            catch (FormatException exception)
            {
                throw new InvalidOperationException(
                    "Authentication:DevelopmentSigningKey must be a Base64-encoded key.",
                    exception);
            }

            if (keyBytes.Length < 32)
            {
                throw new InvalidOperationException(
                    "Authentication:DevelopmentSigningKey must contain at least 256 bits.");
            }

            options.TokenValidationParameters = new TokenValidationParameters
            {
                ValidateIssuerSigningKey = true,
                IssuerSigningKey = new SymmetricSecurityKey(keyBytes),
                ValidateIssuer = true,
                ValidIssuer = builder.Configuration["Authentication:DevelopmentIssuer"] ?? "ifcmms-local-demo",
                ValidateAudience = true,
                ValidAudience = builder.Configuration["Authentication:DevelopmentAudience"] ?? "ifcmms-local-client",
                ValidateLifetime = true,
                ClockSkew = TimeSpan.FromSeconds(30),
                NameClaimType = "name",
                RoleClaimType = "role"
            };
        }
        else
        {
            var authority = builder.Configuration["Authentication:Authority"];
            var audience = builder.Configuration["Authentication:Audience"];

            if (!string.IsNullOrWhiteSpace(authority))
            {
                options.Authority = authority;
            }

            if (!string.IsNullOrWhiteSpace(audience))
            {
                options.Audience = audience;
            }

            options.TokenValidationParameters = new TokenValidationParameters
            {
                NameClaimType = "sub",
                RoleClaimType = "role"
            };
        }
    });

var oidcEnabled = builder.Configuration.GetValue<bool>("Identity:Oidc:Enabled");
if (oidcEnabled)
{
    var authority = builder.Configuration["Authentication:Authority"];
    if (!Uri.TryCreate(authority, UriKind.Absolute, out var issuerUri) ||
        string.IsNullOrWhiteSpace(issuerUri.Host))
    {
        throw new InvalidOperationException(
            "Identity:Oidc:Enabled requires Authentication:Authority to be an absolute issuer URL.");
    }

    var issuer = new Uri(authority!.EndsWith("/", StringComparison.Ordinal) ? authority : authority + "/");

    builder.Services.AddOpenIddict()
        .AddCore(options =>
        {
            options.UseEntityFrameworkCore()
                .UseDbContext<AuthenticationDbContext>()
                .ReplaceDefaultEntities<Guid>();
        })
        .AddServer(options =>
        {
            options.SetIssuer(issuer)
                .SetAuthorizationEndpointUris("/connect/authorize")
                .SetTokenEndpointUris("/connect/token")
                .SetEndSessionEndpointUris("/connect/endsession")
                .SetRevocationEndpointUris("/connect/revocation");

            options.AllowAuthorizationCodeFlow()
                .AllowRefreshTokenFlow()
                .RequireProofKeyForCodeExchange();

            options.RegisterScopes(
                Scopes.OpenId,
                Scopes.Profile,
                Scopes.Email,
                Scopes.Roles,
                Scopes.OfflineAccess,
                "daberia_api");

            options.SetAuthorizationCodeLifetime(TimeSpan.FromMinutes(5))
                .SetAccessTokenLifetime(TimeSpan.FromMinutes(10))
                .SetRefreshTokenLifetime(TimeSpan.FromDays(14))
                .SetRefreshTokenReuseLeeway(TimeSpan.FromSeconds(30))
                .DisableAccessTokenEncryption();

            if (builder.Environment.IsDevelopment())
            {
                options.AddDevelopmentSigningCertificate()
                    .AddDevelopmentEncryptionCertificate();
            }
            else
            {
                var signingCertificate = OpenIddictCertificateLoader.Load(
                    builder.Configuration,
                    "Identity:Oidc:SigningCertificate");
                var encryptionCertificate = OpenIddictCertificateLoader.Load(
                    builder.Configuration,
                    "Identity:Oidc:EncryptionCertificate");

                if (string.Equals(
                    signingCertificate.Thumbprint,
                    encryptionCertificate.Thumbprint,
                    StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidOperationException(
                        "Production OIDC signing and encryption certificates must be different certificates.");
                }

                options.AddSigningCertificate(signingCertificate)
                    .AddEncryptionCertificate(encryptionCertificate);
            }

            options.UseAspNetCore()
                .EnableAuthorizationEndpointPassthrough()
                .EnableTokenEndpointPassthrough()
                .EnableEndSessionEndpointPassthrough();
        });
    builder.Services.AddScoped<OpenIddictRegistrationSeeder>();
}

builder.Services.AddAuthorization(options =>
{
    options.AddPolicy(AuthenticationPolicies.AssetRead, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.AssetViewer,
                TenantRoleCodes.MaintenancePlanner,
                TenantRoleCodes.Technician)));

    options.AddPolicy(AuthenticationPolicies.AssetWrite, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager)));

    options.AddPolicy(AuthenticationPolicies.WorkOrderRead, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.AssetViewer,
                TenantRoleCodes.MaintenancePlanner,
                TenantRoleCodes.Technician)));

    options.AddPolicy(AuthenticationPolicies.WorkOrderWrite, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.MaintenancePlanner)));

    options.AddPolicy(AuthenticationPolicies.WorkOrderExecute, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.MaintenancePlanner,
                TenantRoleCodes.Technician)));

    options.AddPolicy(AuthenticationPolicies.FormRead, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.AssetViewer,
                TenantRoleCodes.MaintenancePlanner,
                TenantRoleCodes.Technician)));

    options.AddPolicy(AuthenticationPolicies.FormManage, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.MaintenancePlanner)));

    options.AddPolicy(AuthenticationPolicies.FormSubmit, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(
                TenantRoleCodes.TenantAdmin,
                TenantRoleCodes.AssetManager,
                TenantRoleCodes.MaintenancePlanner,
                TenantRoleCodes.Technician)));

    options.AddPolicy(AuthenticationPolicies.TenantAdminOnly, policy =>
        policy.RequireAuthenticatedUser()
            .AddRequirements(new TenantMembershipRequirement(TenantRoleCodes.TenantAdmin)));
});

var app = builder.Build();

app.UseExceptionHandler();
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.UseMiddleware<RequestIdempotencyMiddleware>();

app.MapGet("/health/live", () =>
    Results.Ok(new
    {
        status = "ok",
        service = "industrial-facilities-cmms-api",
        apiVersion = "0.3.0"
    }))
    .WithName("Liveness");

app.MapGet("/health/ready", async (FacilitiesDbContext db, CancellationToken cancellationToken) =>
{
    var canConnect = await db.Database.CanConnectAsync(cancellationToken);
    return canConnect
        ? Results.Ok(new { status = "ready", database = "available" })
        : Results.StatusCode(StatusCodes.Status503ServiceUnavailable);
})
.WithName("Readiness");

app.MapGet("/api/v1/info", () =>
    Results.Ok(new
    {
        product = "DABERIA | دابریا",
        apiVersion = "0.3.0",
        status = "tenant-membership-authorization"
    }))
    .WithName("ProductInfo");

app.MapAssetRegistryEndpoints();
app.MapAccessManagementEndpoints();
app.MapWorkOrderEndpoints();
app.MapFormManagementEndpoints();
app.MapMaintenanceIntelligenceEndpoints();
app.MapPreventiveMaintenanceEndpoints();
app.MapReferencePlantEndpoints();
app.MapDevelopmentAuthEndpoints(builder.Configuration, app.Environment);
if (oidcEnabled)
{
    app.MapIdentityEndpoints();
}

if (args.Contains("--migrate", StringComparer.OrdinalIgnoreCase))
{
    await using var scope = app.Services.CreateAsyncScope();
    var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
    await migrator.ApplyAsync();

    if (oidcEnabled)
    {
        var seeder = scope.ServiceProvider.GetRequiredService<OpenIddictRegistrationSeeder>();
        await seeder.SeedAsync();
    }
    return;
}

if (args.Contains("--bootstrap-tenant-admin", StringComparer.OrdinalIgnoreCase))
{
    if (!oidcEnabled)
        throw new InvalidOperationException("--bootstrap-tenant-admin requires Identity:Oidc:Enabled=true.");

    await using var scope = app.Services.CreateAsyncScope();
    var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
    await migrator.ApplyAsync();

    var seeder = scope.ServiceProvider.GetRequiredService<OpenIddictRegistrationSeeder>();
    await seeder.SeedAsync();

    var bootstrap = scope.ServiceProvider.GetRequiredService<IdentityBootstrapService>();
    await bootstrap.BootstrapTenantAdminAsync();
    Console.WriteLine("DABERIA TenantAdmin bootstrap completed. The password was not logged.");
    return;
}

if (app.Environment.IsDevelopment() &&
    builder.Configuration.GetValue<bool>("Demo:SeedData"))
{
    await using var scope = app.Services.CreateAsyncScope();
    var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
    await migrator.ApplyAsync();

    var seeder = scope.ServiceProvider.GetRequiredService<DevelopmentDemoSeeder>();
    await seeder.SeedAsync();
}

app.Run();

public partial class Program { }
