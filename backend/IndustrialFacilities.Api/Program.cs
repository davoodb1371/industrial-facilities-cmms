using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Serialization;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Features.Assets;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddProblemDetails();
builder.Services.AddHttpContextAccessor();
builder.Services.AddScoped<RequestActor>();
builder.Services.AddScoped<SchemaMigrator>();

var connectionString = builder.Configuration.GetConnectionString("DefaultConnection")
    ?? "Host=127.0.0.1;Port=5432;Database=ifcmms_dev;Username=ifcmms;Password=local_dev_only";

builder.Services.AddDbContext<FacilitiesDbContext>(options =>
    options.UseNpgsql(connectionString));

builder.Services.ConfigureHttpJsonOptions(options =>
{
    options.SerializerOptions.Converters.Add(
        new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
});

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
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

        options.RequireHttpsMetadata = !builder.Environment.IsDevelopment();
        options.MapInboundClaims = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            NameClaimType = "sub",
            RoleClaimType = "role"
        };
    });

builder.Services.AddAuthorization(options =>
{
    options.AddPolicy(AuthenticationPolicies.AssetRead, policy =>
        policy.RequireAuthenticatedUser()
            .RequireRole("TenantAdmin", "AssetManager", "AssetViewer")
            .RequireAssertion(context =>
                Guid.TryParse(context.User.FindFirstValue("tenant_id"), out _) &&
                Guid.TryParse(context.User.FindFirstValue("sub"), out _)));

    options.AddPolicy(AuthenticationPolicies.AssetWrite, policy =>
        policy.RequireAuthenticatedUser()
            .RequireRole("TenantAdmin", "AssetManager")
            .RequireAssertion(context =>
                Guid.TryParse(context.User.FindFirstValue("tenant_id"), out _) &&
                Guid.TryParse(context.User.FindFirstValue("sub"), out _)));
});

var app = builder.Build();

app.UseExceptionHandler();
app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/health/live", () =>
    Results.Ok(new
    {
        status = "ok",
        service = "industrial-facilities-cmms-api",
        apiVersion = "0.2.0"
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
        product = "Industrial Facilities CMMS",
        apiVersion = "0.2.0",
        status = "asset-registry-foundation"
    }))
    .WithName("ProductInfo");

app.MapAssetRegistryEndpoints();

if (args.Contains("--migrate", StringComparer.OrdinalIgnoreCase))
{
    await using var scope = app.Services.CreateAsyncScope();
    var migrator = scope.ServiceProvider.GetRequiredService<SchemaMigrator>();
    await migrator.ApplyAsync();
    return;
}

app.Run();

public partial class Program { }
