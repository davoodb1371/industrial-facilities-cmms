using System.Text.Json;
using System.Text.Json.Serialization;
using System.Security.Cryptography.X509Certificates;
using System.Security.Claims;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Features.Assets;
using IndustrialFacilities.Api.Features.Onboarding;
using IndustrialFacilities.Api.Features.Access;
using IndustrialFacilities.Api.Features.Development;
using IndustrialFacilities.Api.Features.Forms;
using IndustrialFacilities.Api.Features.Intelligence;
using IndustrialFacilities.Api.Features.PreventiveMaintenance;
using IndustrialFacilities.Api.Features.ReferencePlant;
using IndustrialFacilities.Api.Features.WorkOrders;
using IndustrialFacilities.Api.Features.MeterReadings;
using IndustrialFacilities.Api.Features.Failures;
using IndustrialFacilities.Api.Infrastructure;
using IndustrialFacilities.Api.Security;
using OpenIddict.EntityFrameworkCore;
using OpenIddict.Server.AspNetCore;
using OpenIddict.Validation.AspNetCore;
using OpenIddict.Abstractions;
using static OpenIddict.Abstractions.OpenIddictConstants;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;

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
builder.Services.AddScoped<TenantAdminBootstrapper>();
builder.Services.AddSingleton<ITransactionalEmailSender, SmtpTransactionalEmailSender>();
builder.Services.AddScoped<DevelopmentDemoSeeder>();
builder.Services.AddScoped<PreventiveMaintenanceDueOrderService>();
if (builder.Configuration.GetValue("PreventiveMaintenance:SchedulerEnabled", true))
{
    builder.Services.AddHostedService<PreventiveMaintenanceScheduler>();
}
if (builder.Configuration.GetValue("Idempotency:CleanupEnabled", true))
{
    builder.Services.AddHostedService<IdempotencyRecordCleanupService>();
}
builder.Services.AddScoped<IAuthorizationHandler, TenantMembershipAuthorizationHandler>();

var connectionString = builder.Configuration.GetConnectionString("DefaultConnection")
    ?? "Host=127.0.0.1;Port=5432;Database=ifcmms_dev;Username=ifcmms;Password=local_dev_only";

builder.Services.AddHttpClient("maintenance-ai", client =>
{
    client.Timeout = TimeSpan.FromSeconds(45);
});

builder.Services.AddDbContext<FacilitiesDbContext>(options =>
    options.UseNpgsql(connectionString).UseOpenIddict());

var openIddictBuilder = builder.Services.AddOpenIddict()
    .AddCore(options =>
    {
        options.UseEntityFrameworkCore()
            .UseDbContext<FacilitiesDbContext>();
    });

var openIddictServerEnabled = builder.Configuration.GetValue<bool>("OpenIddict:ServerEnabled");
if (openIddictServerEnabled)
{
    var authority = builder.Configuration["Authentication:Authority"];
    if (!Uri.TryCreate(authority, UriKind.Absolute, out var issuer) ||
        string.IsNullOrWhiteSpace(issuer.Host) ||
        (!builder.Environment.IsDevelopment() && issuer.Scheme != Uri.UriSchemeHttps))
    {
        throw new InvalidOperationException(
            "OpenIddict requires Authentication:Authority to be an absolute HTTPS issuer URL in non-development deployments.");
    }

    openIddictBuilder.AddServer(options =>
    {
        options.SetIssuer(issuer)
            .SetConfigurationEndpointUris("/.well-known/openid-configuration")
            .SetJsonWebKeySetEndpointUris("/.well-known/jwks")
            .SetAuthorizationEndpointUris("/connect/authorize")
            .SetTokenEndpointUris("/connect/token")
            .SetRevocationEndpointUris("/connect/revoke")
            .SetEndSessionEndpointUris("/connect/endsession")
            .AllowAuthorizationCodeFlow()
            .AllowRefreshTokenFlow()
            .RequireProofKeyForCodeExchange()
            .AcceptAnonymousClients()
            .RegisterScopes(
                Scopes.OpenId,
                Scopes.Profile,
                Scopes.Email,
                Scopes.OfflineAccess,
                "daberia-api")
            .SetAccessTokenLifetime(TimeSpan.FromMinutes(10))
            .SetRefreshTokenLifetime(TimeSpan.FromDays(14))
            .SetRefreshTokenReuseLeeway(TimeSpan.FromSeconds(30));

        if (builder.Environment.IsDevelopment())
        {
            options.AddDevelopmentEncryptionCertificate()
                .AddDevelopmentSigningCertificate();
        }
        else
        {
            var signingCertificate = LoadOpenIddictCertificate(
                builder.Configuration, "OpenIddict:SigningCertificate");
            var encryptionCertificate = LoadOpenIddictCertificate(
                builder.Configuration, "OpenIddict:EncryptionCertificate");
            options.AddSigningCertificate(signingCertificate)
                .AddEncryptionCertificate(encryptionCertificate);
        }

        options.UseAspNetCore()
            .EnableAuthorizationEndpointPassthrough()
            .EnableEndSessionEndpointPassthrough();
    });

    openIddictBuilder.AddValidation(options =>
    {
        options.UseLocalServer();
        options.AddAudiences("daberia-api");
        // Validate token and authorization state on every API request so revoke/logout
        // and refresh-token replay detection take effect immediately for access tokens.
        options.EnableTokenEntryValidation();
        options.EnableAuthorizationEntryValidation();
        options.UseAspNetCore();
    });

    builder.Services.AddAntiforgery(options =>
    {
        options.Cookie.Name = "DABERIA.AntiForgery";
        options.Cookie.HttpOnly = true;
        options.Cookie.SameSite = SameSiteMode.Lax;
        options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
            ? CookieSecurePolicy.SameAsRequest
            : CookieSecurePolicy.Always;
    });

    builder.Services.Configure<SecurityStampValidatorOptions>(options =>
    {
        // Password reset, account disablement and explicit sign-out-everywhere
        // must invalidate browser sessions on the very next authenticated request.
        options.ValidationInterval = TimeSpan.Zero;
        options.OnRefreshingPrincipal = context =>
        {
            // Tenant context is bound to the Identity cookie during OIDC sign-in.
            // Preserve it when Identity rebuilds the principal after stamp validation.
            var tenantId = context.CurrentPrincipal?.FindFirst("tenant_id")?.Value;
            if (!string.IsNullOrWhiteSpace(tenantId) &&
                context.NewPrincipal?.Identity is ClaimsIdentity identity &&
                !identity.HasClaim("tenant_id", tenantId))
            {
                identity.AddClaim(new Claim("tenant_id", tenantId));
            }

            return Task.CompletedTask;
        };
    });

    builder.Services.AddAuthentication()
        .AddCookie(IdentityConstants.ApplicationScheme, options =>
        {
            options.Cookie.Name = "DABERIA.Identity";
            options.Cookie.HttpOnly = true;
            options.Cookie.SameSite = SameSiteMode.Lax;
            options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
                ? CookieSecurePolicy.SameAsRequest
                : CookieSecurePolicy.Always;
            options.ExpireTimeSpan = TimeSpan.FromHours(8);
            options.SlidingExpiration = true;
            options.Events = new CookieAuthenticationEvents
            {
                OnValidatePrincipal = SecurityStampValidator.ValidatePrincipalAsync
            };
        })
        .AddCookie(IdentityConstants.ExternalScheme, options =>
        {
            options.Cookie.Name = "DABERIA.External";
            options.Cookie.HttpOnly = true;
            options.Cookie.SameSite = SameSiteMode.Lax;
            options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
                ? CookieSecurePolicy.SameAsRequest
                : CookieSecurePolicy.Always;
            options.ExpireTimeSpan = TimeSpan.FromMinutes(5);
        })
        .AddCookie(IdentityConstants.TwoFactorUserIdScheme, options =>
        {
            options.Cookie.Name = "DABERIA.TwoFactorUser";
            options.Cookie.HttpOnly = true;
            options.Cookie.SameSite = SameSiteMode.Lax;
            options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
                ? CookieSecurePolicy.SameAsRequest
                : CookieSecurePolicy.Always;
            options.ExpireTimeSpan = TimeSpan.FromMinutes(5);
            options.Events = new CookieAuthenticationEvents
            {
                // This short-lived cookie only identifies the account awaiting its second factor.
                OnRedirectToReturnUrl = _ => Task.CompletedTask
            };
        })
        .AddCookie(IdentityConstants.TwoFactorRememberMeScheme, options =>
        {
            options.Cookie.Name = "DABERIA.TwoFactorRememberMe";
            options.Cookie.HttpOnly = true;
            options.Cookie.SameSite = SameSiteMode.Lax;
            options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
                ? CookieSecurePolicy.SameAsRequest
                : CookieSecurePolicy.Always;
            options.ExpireTimeSpan = TimeSpan.FromDays(30);
            options.Events = new CookieAuthenticationEvents
            {
                OnValidatePrincipal = context =>
                    SecurityStampValidator.ValidateAsync<ITwoFactorSecurityStampValidator>(context)
            };
        });
}

static X509Certificate2 LoadOpenIddictCertificate(
    IConfiguration configuration,
    string section)
{
    var path = configuration[$"{section}:Path"];
    var password = configuration[$"{section}:Password"];
    if (string.IsNullOrWhiteSpace(path) || !File.Exists(path) || string.IsNullOrWhiteSpace(password))
    {
        throw new InvalidOperationException(
            $"{section}:Path and {section}:Password must reference a provisioned PFX certificate outside the repository.");
    }

    var certificate = X509CertificateLoader.LoadPkcs12FromFile(
        path,
        password,
        X509KeyStorageFlags.MachineKeySet | X509KeyStorageFlags.EphemeralKeySet);

    if (!certificate.HasPrivateKey ||
        certificate.NotBefore.ToUniversalTime() > DateTime.UtcNow ||
        certificate.NotAfter.ToUniversalTime() <= DateTime.UtcNow)
    {
        certificate.Dispose();
        throw new InvalidOperationException(
            $"{section} must be a currently valid PFX certificate containing its private key.");
    }

    return certificate;
}

builder.Services.AddIdentityCore<ApplicationUser>(options =>
    {
        options.User.RequireUniqueEmail = true;
        options.SignIn.RequireConfirmedEmail = true;
        options.Password.RequiredLength = 12;
        options.Password.RequiredUniqueChars = 3;
        options.Password.RequireDigit = true;
        options.Password.RequireLowercase = true;
        options.Password.RequireUppercase = true;
        options.Password.RequireNonAlphanumeric = true;
        options.Lockout.AllowedForNewUsers = true;
        options.Lockout.MaxFailedAccessAttempts = 5;
        options.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(15);
    })
    .AddRoles<IdentityRole<Guid>>()
    .AddEntityFrameworkStores<FacilitiesDbContext>()
    .AddSignInManager()
    .AddDefaultTokenProviders();

builder.Services.ConfigureHttpJsonOptions(options =>
{
    options.SerializerOptions.Converters.Add(
        new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
});

var defaultAuthenticationScheme = openIddictServerEnabled
    ? OpenIddictValidationAspNetCoreDefaults.AuthenticationScheme
    : JwtBearerDefaults.AuthenticationScheme;

builder.Services
    .AddAuthentication(defaultAuthenticationScheme)
    .AddJwtBearer(JwtBearerDefaults.AuthenticationScheme, options =>
    {
        options.MapInboundClaims = false;
        options.RequireHttpsMetadata = !builder.Environment.IsDevelopment();

        var developmentSigningKey = builder.Configuration["Authentication:DevelopmentSigningKey"];
        if (builder.Environment.IsDevelopment() && !openIddictServerEnabled && !string.IsNullOrWhiteSpace(developmentSigningKey))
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

app.MapGet("/api/v1/session/me", (RequestActor actor) =>
    Results.Ok(new
    {
        userId = actor.UserId,
        tenantId = actor.TenantId
    }))
    .RequireAuthorization(AuthenticationPolicies.AssetRead)
    .WithName("CurrentSession");

app.MapGet("/api/v1/info", () =>
    Results.Ok(new
    {
        product = "DABERIA | دابریا",
        apiVersion = "0.3.0",
        status = "tenant-membership-authorization"
    }))
    .WithName("ProductInfo");

app.MapAssetRegistryEndpoints();
app.MapAssetBomEndpoints();
app.MapAssetEngineeringProposalEndpoints();
app.MapAssetFormTemplateEndpoints();
app.MapOnboardingEndpoints();
app.MapAssetMeterReadingEndpoints();
app.MapFailureEventEndpoints();
app.MapAccessManagementEndpoints();
app.MapWorkOrderEndpoints();
app.MapFormManagementEndpoints();
app.MapMaintenanceIntelligenceEndpoints();
app.MapPreventiveMaintenanceEndpoints();
app.MapReferencePlantEndpoints();
app.MapDevelopmentAuthEndpoints(builder.Configuration, app.Environment);
if (openIddictServerEnabled)
{
    app.MapOpenIddictAuthorizationEndpoints();
}

if (args.Contains("--migrate", StringComparer.OrdinalIgnoreCase))
{
    await using var scope = app.Services.CreateAsyncScope();
    var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
    await migrator.ApplyAsync();
    return;
}

if (args.Contains("--bootstrap-tenant-admin", StringComparer.OrdinalIgnoreCase))
{
    if (!openIddictServerEnabled)
    {
        throw new InvalidOperationException(
            "Set OpenIddict:ServerEnabled=true before bootstrapping the first tenant administrator.");
    }

    var organizationCode = builder.Configuration["Bootstrap:TenantAdmin:OrganizationCode"];
    var email = builder.Configuration["Bootstrap:TenantAdmin:Email"];
    var displayName = builder.Configuration["Bootstrap:TenantAdmin:DisplayName"];
    var password = builder.Configuration["Bootstrap:TenantAdmin:Password"];
    if (string.IsNullOrWhiteSpace(organizationCode) ||
        string.IsNullOrWhiteSpace(email) ||
        string.IsNullOrWhiteSpace(displayName) ||
        string.IsNullOrWhiteSpace(password))
    {
        throw new InvalidOperationException(
            "Set Bootstrap:TenantAdmin:OrganizationCode, Email, DisplayName and Password using environment variables before running --bootstrap-tenant-admin.");
    }

    await using var scope = app.Services.CreateAsyncScope();
    var bootstrapper = scope.ServiceProvider.GetRequiredService<TenantAdminBootstrapper>();
    var userId = await bootstrapper.BootstrapAsync(
        organizationCode,
        email,
        displayName,
        password);
    Console.WriteLine(
        $"Created the initial tenant administrator '{email}' for organization '{organizationCode}' (user ID: {userId}).");
    return;
}

if (args.Contains("--seed-openiddict-clients", StringComparer.OrdinalIgnoreCase))
{
    if (!openIddictServerEnabled)
        throw new InvalidOperationException("Set OpenIddict:ServerEnabled=true before seeding native clients.");

    await using var scope = app.Services.CreateAsyncScope();
    await OpenIddictClientSeeder.SeedAsync(scope.ServiceProvider);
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
