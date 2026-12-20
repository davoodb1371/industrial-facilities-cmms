using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Onboarding;

public static class OnboardingEndpoints
{
    public static readonly string[] AvailableSteps =
    [
        "welcome",
        "site",
        "assets",
        "structure",
        "maintenance",
        "inspection",
        "overhaul",
        "work-orders",
        "access"
    ];

    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static IEndpointRouteBuilder MapOnboardingEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/onboarding")
            .WithTags("GuidedOnboarding");

        group.MapGet("/setup", GetSetup).RequireAuthorization(AuthenticationPolicies.AssetRead);
        group.MapPut("/policy", SavePolicy).RequireAuthorization(AuthenticationPolicies.TenantAdminOnly);
        group.MapPut("/progress", SaveProgress).RequireAuthorization(AuthenticationPolicies.AssetRead);
        return endpoints;
    }

    private static async Task<IResult> GetSetup(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var policy = await db.TenantOnboardingPolicies.AsNoTracking()
            .SingleOrDefaultAsync(item => item.TenantId == actor.TenantId, cancellationToken);
        var requiredSteps = ParseSteps(policy?.RequiredStepsJson, ["welcome"]);

        var progress = await db.UserOnboardingProgress.AsNoTracking()
            .SingleOrDefaultAsync(
                item => item.TenantId == actor.TenantId && item.UserId == actor.UserId,
                cancellationToken);
        var completed = ParseSteps(progress?.CompletedStepsJson, []);

        var siteCount = await db.Sites.CountAsync(
            item => item.TenantId == actor.TenantId && item.IsActive,
            cancellationToken);
        var assetCount = await db.Assets.CountAsync(
            item => item.TenantId == actor.TenantId && item.Status != AssetStatus.Retired,
            cancellationToken);
        var childAssetCount = await db.Assets.CountAsync(
            item => item.TenantId == actor.TenantId && item.ParentAssetId != null,
            cancellationToken);
        var bomItemCount = await db.AssetBomItems.CountAsync(
            item => item.TenantId == actor.TenantId,
            cancellationToken);
        var planCount = await db.PreventiveMaintenancePlans.CountAsync(
            item => item.TenantId == actor.TenantId && item.IsActive,
            cancellationToken);
        var inspectionCount = await db.FormSubmissions.CountAsync(
            item => item.TenantId == actor.TenantId,
            cancellationToken);
        var overhaulCount = await db.WorkOrders.CountAsync(
            item => item.TenantId == actor.TenantId && item.WorkOrderType == WorkOrderType.Overhaul,
            cancellationToken);
        var workOrderCount = await db.WorkOrders.CountAsync(
            item => item.TenantId == actor.TenantId,
            cancellationToken);
        var memberCount = await db.TenantMemberships.CountAsync(
            item => item.TenantId == actor.TenantId && item.IsActive && item.RevokedAtUtc == null,
            cancellationToken);

        var membershipId = await db.TenantMemberships
            .Where(item => item.TenantId == actor.TenantId && item.UserId == actor.UserId && item.IsActive)
            .Select(item => (Guid?)item.Id)
            .SingleOrDefaultAsync(cancellationToken);
        var canManagePolicy = membershipId.HasValue && await db.TenantMembershipRoles.AnyAsync(
            item => item.MembershipId == membershipId.Value &&
                    item.RoleCode == TenantRoleCodes.TenantAdmin,
            cancellationToken);

        var verified = new HashSet<string>(completed, StringComparer.Ordinal);
        if (siteCount > 0) verified.Add("site");
        if (assetCount > 0) verified.Add("assets");
        if (childAssetCount > 0 || bomItemCount > 0) verified.Add("structure");
        if (planCount > 0) verified.Add("maintenance");
        if (inspectionCount > 0) verified.Add("inspection");
        if (overhaulCount > 0) verified.Add("overhaul");
        if (workOrderCount > 0) verified.Add("work-orders");
        if (memberCount > 1) verified.Add("access");

        return Results.Ok(new
        {
            requiredSteps,
            completedSteps = verified.OrderBy(value => value).ToArray(),
            availableSteps = AvailableSteps,
            canManagePolicy,
            counts = new
            {
                siteCount,
                assetCount,
                childAssetCount,
                bomItemCount,
                planCount,
                inspectionCount,
                overhaulCount,
                workOrderCount,
                memberCount
            },
            policyVersion = policy?.Version ?? 0,
            progressVersion = progress?.Version ?? 0
        });
    }

    private static async Task<IResult> SavePolicy(
        SaveOnboardingPolicyRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        if (request.RequiredSteps is null ||
            request.RequiredSteps.Length > AvailableSteps.Length)
        {
            return Results.BadRequest(new { error = "فهرست مراحل اجباری معتبر نیست." });
        }

        var values = request.RequiredSteps
            .Where(value => !string.IsNullOrWhiteSpace(value))
            .Select(value => value.Trim())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var unsupported = values.Where(value => value != "welcome").ToArray();
        if (unsupported.Length > 0)
            return Results.BadRequest(new
            {
                error = "تکمیل مراحل عملیاتی باید از روی داده واقعی سازمان تأیید شود؛ فقط مرحله آشنایی قابل علامت‌گذاری دستی است."
            });

        var policy = await db.TenantOnboardingPolicies.SingleOrDefaultAsync(
            item => item.TenantId == actor.TenantId,
            cancellationToken);
        if (policy is null)
        {
            policy = new TenantOnboardingPolicy
            {
                TenantId = actor.TenantId,
                RequiredStepsJson = JsonSerializer.Serialize(values, JsonOptions),
                UpdatedAtUtc = DateTimeOffset.UtcNow,
                UpdatedByUserId = actor.UserId,
                Version = 1
            };
            db.TenantOnboardingPolicies.Add(policy);
        }
        else
        {
            policy.RequiredStepsJson = JsonSerializer.Serialize(values, JsonOptions);
            policy.UpdatedAtUtc = DateTimeOffset.UtcNow;
            policy.UpdatedByUserId = actor.UserId;
            policy.Version++;
        }

        await db.SaveChangesAsync(cancellationToken);
        return Results.Ok(new { requiredSteps = values, policyVersion = policy.Version });
    }

    private static async Task<IResult> SaveProgress(
        SaveOnboardingProgressRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        if (request.CompletedSteps is null ||
            request.CompletedSteps.Length > AvailableSteps.Length)
            return Results.BadRequest(new { error = "فهرست مراحل تکمیل‌شده معتبر نیست." });

        var values = request.CompletedSteps
            .Where(value => !string.IsNullOrWhiteSpace(value))
            .Select(value => value.Trim())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var unknown = values.Where(value => !AvailableSteps.Contains(value, StringComparer.Ordinal)).ToArray();
        if (unknown.Length > 0)
            return Results.BadRequest(new { error = "شناسه مرحله نامعتبر است: " + string.Join(", ", unknown) });

        var progress = await db.UserOnboardingProgress.SingleOrDefaultAsync(
            item => item.TenantId == actor.TenantId && item.UserId == actor.UserId,
            cancellationToken);
        if (progress is null)
        {
            progress = new UserOnboardingProgress
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                UserId = actor.UserId,
                CompletedStepsJson = JsonSerializer.Serialize(values, JsonOptions),
                UpdatedAtUtc = DateTimeOffset.UtcNow,
                Version = 1
            };
            db.UserOnboardingProgress.Add(progress);
        }
        else
        {
            progress.CompletedStepsJson = JsonSerializer.Serialize(values, JsonOptions);
            progress.UpdatedAtUtc = DateTimeOffset.UtcNow;
            progress.Version++;
        }

        await db.SaveChangesAsync(cancellationToken);
        return Results.Ok(new { completedSteps = values, progressVersion = progress.Version });
    }

    private static string[] ParseSteps(string? json, string[] fallback)
    {
        if (string.IsNullOrWhiteSpace(json)) return fallback;
        try
        {
            return JsonSerializer.Deserialize<string[]>(json, JsonOptions) ?? fallback;
        }
        catch (JsonException)
        {
            return fallback;
        }
    }
}

public sealed record SaveOnboardingPolicyRequest(string[] RequiredSteps);
public sealed record SaveOnboardingProgressRequest(string[] CompletedSteps);
