using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Onboarding;

public static class OnboardingEndpoints
{
    // The guide is the only default gate. Operational setup steps become
    // mandatory only when a tenant administrator explicitly selects them.
    private static readonly string[] DefaultSteps = ["workflowGuide"];

    private static readonly (string Id, string Title, string Description)[] SupportedSteps =
    [
        ("workflowGuide", "آشنایی با گردش‌کار دابریا", "راهنمای کوتاه نحوه ساخت سایت و تجهیز، پیشنهادهای مرجع، دستورکار، چاپ برگه میدانی و ثبت نتیجه."),
        ("site", "تعریف سایت کارخانه", "ساخت حداقل یک سایت واقعی و تعیین منطقه زمانی آن."),
        ("functionalLocation", "تعریف مکان عملکردی", "ساخت ناحیه، خط یا موقعیت عملکردی برای سامان‌دهی تجهیزات."),
        ("asset", "ثبت شناسنامه اولین تجهیز", "ثبت تجهیز واقعی با نوع فنی و مشخصات پلاک."),
        ("assetTree", "ساخت درخت تجهیزات", "اتصال حداقل یک زیرتجهیز واقعی به تجهیز والد."),
        ("bom", "تکمیل BOM تجهیز", "ثبت حداقل یک قلم قطعه یا مجموعه در فهرست مواد همان تجهیز."),
        ("maintenancePlan", "تعریف برنامه نگهداری تجهیز", "انتخاب یا ویرایش پیشنهاد مرجع و ثبت برنامه متعلق به تجهیز."),
        ("inspectionForm", "ثبت قالب بازرسی", "ایجاد یا انتخاب یک قالب اجرایی بازرسی برای سایت."),
        ("overhaulPlan", "تعریف برنامه اورهال", "ثبت برنامه یا بسته اورهال تأییدشده برای یک تجهیز واقعی."),
        ("workOrder", "صدور اولین دستورکار", "صدور یک دستورکار واقعی برای تجهیز ثبت‌شده."),
        ("teamAccess", "دعوت عضو و تعیین دسترسی", "دعوت حداقل یک عضو دیگر و تعیین نقش سازمانی.")
    ];

    public static IEndpointRouteBuilder MapOnboardingEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/onboarding/setup", GetSetup)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("GetTenantOnboardingSetup");
        endpoints.MapPut("/api/v1/onboarding/settings", SaveSettings)
            .RequireAuthorization(AuthenticationPolicies.TenantAdminOnly)
            .WithName("SaveTenantOnboardingSettings");
        endpoints.MapPost("/api/v1/onboarding/acknowledge-workflow-guide", AcknowledgeWorkflowGuide)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("AcknowledgeWorkflowGuide");
        endpoints.MapPost("/api/v1/onboarding/continue-to-workspace", ContinueToWorkspace)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("ContinueToWorkspace");
        return endpoints;
    }

    private static async Task<IResult> GetSetup(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var settings = await db.TenantOnboardingSettings.AsNoTracking()
            .SingleOrDefaultAsync(x => x.TenantId == actor.TenantId, cancellationToken);
        var memberProgress = await db.TenantUserOnboardingProgress.AsNoTracking()
            .SingleOrDefaultAsync(x => x.TenantId == actor.TenantId && x.UserId == actor.UserId, cancellationToken);
        var acknowledgedSteps = ReadCompletedSteps(memberProgress?.CompletedStepsJson);
        var membershipId = await db.TenantMemberships.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.UserId == actor.UserId && x.IsActive)
            .Select(x => (Guid?)x.Id)
            .SingleOrDefaultAsync(cancellationToken);
        var canManageSettings = membershipId.HasValue && await db.TenantMembershipRoles.AsNoTracking()
            .AnyAsync(x => x.MembershipId == membershipId.Value &&
                           x.RoleCode == TenantRoleCodes.TenantAdmin,
                cancellationToken);
        var savedRequiredSteps = ReadRequiredSteps(settings?.RequiredStepsJson);
        var requiredSteps = savedRequiredSteps is null
            ? DefaultSteps
            : OrderRequiredSteps(savedRequiredSteps);

        var hasSite = await db.Sites.AnyAsync(x => x.TenantId == actor.TenantId && x.IsActive, cancellationToken);
        var hasFunctionalLocation = await db.FunctionalLocations.AnyAsync(
            x => x.TenantId == actor.TenantId && x.IsActive, cancellationToken);
        var hasAsset = await db.Assets.AnyAsync(x => x.TenantId == actor.TenantId, cancellationToken);
        // A tree step is complete only when a real child points to a real
        // parent in the same tenant and site. A stray/stale parent id must not
        // unlock the next onboarding step.
        var hasAssetTree = await db.Assets.AnyAsync(
            child => child.TenantId == actor.TenantId &&
                     child.ParentAssetId != null &&
                     db.Assets.Any(parent =>
                         parent.Id == child.ParentAssetId &&
                         parent.TenantId == actor.TenantId &&
                         parent.SiteId == child.SiteId),
            cancellationToken);
        var hasBom = await db.AssetBillOfMaterialItems.AnyAsync(
            x => x.TenantId == actor.TenantId, cancellationToken);
        var hasMaintenancePlan = await db.PreventiveMaintenancePlans.AnyAsync(
            x => x.TenantId == actor.TenantId, cancellationToken);
        var hasInspectionForm = await db.ControlledFormTemplates.AnyAsync(
            template => template.TenantId == actor.TenantId && template.IsActive &&
                       (template.Category == "inspection" || template.Category == "statutory-inspection") &&
                       (db.PreventiveMaintenancePlans.Any(plan =>
                            plan.TenantId == actor.TenantId &&
                            plan.AssetId != Guid.Empty &&
                            plan.FormTemplateId == template.Id) ||
                        db.WorkOrders.Any(order =>
                            order.TenantId == actor.TenantId &&
                            order.AssetId != null &&
                            order.FormTemplateId == template.Id) ||
                        db.FormSubmissions.Any(submission =>
                            submission.TenantId == actor.TenantId &&
                            submission.AssetId != null &&
                            submission.TemplateId == template.Id)),
            cancellationToken);
        var hasOverhaulPlan = await (
            from plan in db.PreventiveMaintenancePlans
            join template in db.ControlledFormTemplates
                on new { Id = plan.FormTemplateId, plan.TenantId }
                equals new { Id = (Guid?)template.Id, template.TenantId }
            where plan.TenantId == actor.TenantId &&
                  (template.Category == "overhaul" ||
                   EF.Functions.ILike(template.Code, "%OVERHAUL%"))
            select plan.Id).AnyAsync(cancellationToken);
        var hasWorkOrder = await db.WorkOrders.AnyAsync(
            x => x.TenantId == actor.TenantId && x.AssetId != null, cancellationToken);
        var hasTeamAccess = await db.TenantMemberships.CountAsync(
            x => x.TenantId == actor.TenantId && x.IsActive, cancellationToken) > 1;

        var completion = new Dictionary<string, bool>(StringComparer.Ordinal)
        {
            ["workflowGuide"] = acknowledgedSteps.Contains("workflowGuide", StringComparer.Ordinal),
            ["site"] = hasSite,
            ["functionalLocation"] = hasFunctionalLocation,
            ["asset"] = hasAsset,
            ["assetTree"] = hasAssetTree,
            ["bom"] = hasBom,
            ["maintenancePlan"] = hasMaintenancePlan,
            ["inspectionForm"] = hasInspectionForm,
            ["overhaulPlan"] = hasOverhaulPlan,
            ["workOrder"] = hasWorkOrder,
            ["teamAccess"] = hasTeamAccess
        };

        return Results.Ok(new
        {
            hasContinuedToWorkspace = memberProgress?.HasContinuedToWorkspace == true,
            requiredSteps,
            canManageSettings,
            completion,
            supportedSteps = SupportedSteps.Select(step => new
            {
                id = step.Id,
                title = step.Title,
                description = step.Description
            }),
            version = settings?.Version ?? 0
        });
    }

    private static async Task<IResult> AcknowledgeWorkflowGuide(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var progress = await db.TenantUserOnboardingProgress
            .SingleOrDefaultAsync(
                x => x.TenantId == actor.TenantId && x.UserId == actor.UserId,
                cancellationToken);
        var completed = ReadCompletedSteps(progress?.CompletedStepsJson);
        if (!completed.Contains("workflowGuide", StringComparer.Ordinal))
        {
            completed.Add("workflowGuide");
            if (progress is null)
            {
                progress = new TenantUserOnboardingProgress
                {
                    TenantId = actor.TenantId,
                    UserId = actor.UserId,
                    CompletedStepsJson = JsonSerializer.Serialize(completed),
                    UpdatedAtUtc = DateTimeOffset.UtcNow,
                    Version = 1
                };
                db.TenantUserOnboardingProgress.Add(progress);
            }
            else
            {
                progress.CompletedStepsJson = JsonSerializer.Serialize(completed);
                progress.UpdatedAtUtc = DateTimeOffset.UtcNow;
                progress.Version++;
            }
            await db.SaveChangesAsync(cancellationToken);
        }

        return await GetSetup(db, actor, cancellationToken);
    }

    private static async Task<IResult> ContinueToWorkspace(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var progress = await db.TenantUserOnboardingProgress
            .SingleOrDefaultAsync(
                x => x.TenantId == actor.TenantId && x.UserId == actor.UserId,
                cancellationToken);
        var now = DateTimeOffset.UtcNow;

        if (progress is null)
        {
            progress = new TenantUserOnboardingProgress
            {
                TenantId = actor.TenantId,
                UserId = actor.UserId,
                CompletedStepsJson = "[]",
                HasContinuedToWorkspace = true,
                UpdatedAtUtc = now,
                Version = 1
            };
            db.TenantUserOnboardingProgress.Add(progress);
            await db.SaveChangesAsync(cancellationToken);
        }
        else if (!progress.HasContinuedToWorkspace)
        {
            progress.HasContinuedToWorkspace = true;
            progress.UpdatedAtUtc = now;
            progress.Version++;
            await db.SaveChangesAsync(cancellationToken);
        }

        // This records the member's choice to enter the workspace. It does not
        // change the server-derived completion state of any operational step.
        return await GetSetup(db, actor, cancellationToken);
    }

    private static async Task<IResult> SaveSettings(
        SaveOnboardingSettingsRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        if (request.RequiredSteps is null)
            return Results.BadRequest(new { error = "فهرست مراحل اجباری الزامی است." });

        var allowed = SupportedSteps.Select(step => step.Id).ToHashSet(StringComparer.Ordinal);
        var requested = request.RequiredSteps
            .Where(value => !string.IsNullOrWhiteSpace(value))
            .Select(value => value.Trim())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var unknown = requested.Where(value => !allowed.Contains(value)).ToArray();
        if (unknown.Length > 0)
            return Results.BadRequest(new { error = "شناسه مرحله نامعتبر است: " + string.Join(", ", unknown) });

        // Store selected steps in the product's dependency-friendly workflow order,
        // never in the arbitrary order a client happened to submit.
        var normalized = OrderRequiredSteps(requested);

        var settings = await db.TenantOnboardingSettings
            .SingleOrDefaultAsync(x => x.TenantId == actor.TenantId, cancellationToken);
        var now = DateTimeOffset.UtcNow;
        if (settings is null)
        {
            settings = new TenantOnboardingSettings
            {
                TenantId = actor.TenantId,
                RequiredStepsJson = JsonSerializer.Serialize(normalized),
                UpdatedAtUtc = now,
                UpdatedByUserId = actor.UserId,
                Version = 1
            };
            db.TenantOnboardingSettings.Add(settings);
        }
        else
        {
            settings.RequiredStepsJson = JsonSerializer.Serialize(normalized);
            settings.UpdatedAtUtc = now;
            settings.UpdatedByUserId = actor.UserId;
            settings.Version++;
        }

        await db.SaveChangesAsync(cancellationToken);
        return await GetSetup(db, actor, cancellationToken);
    }

    private static string[] OrderRequiredSteps(IEnumerable<string> values)
    {
        var selected = values.ToHashSet(StringComparer.Ordinal);
        // All members must understand the product workflow before setup begins.
        // Tenant admins choose operational gates, but cannot remove this first step.
        selected.Add("workflowGuide");
        return SupportedSteps
            .Where(step => selected.Contains(step.Id))
            .Select(step => step.Id)
            .ToArray();
    }

    private static string[]? ReadRequiredSteps(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try
        {
            return JsonSerializer.Deserialize<string[]>(json);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static HashSet<string> ReadCompletedSteps(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return new HashSet<string>(StringComparer.Ordinal);
        try
        {
            return (JsonSerializer.Deserialize<string[]>(json) ?? [])
                .ToHashSet(StringComparer.Ordinal);
        }
        catch (JsonException)
        {
            return new HashSet<string>(StringComparer.Ordinal);
        }
    }
}

public sealed record SaveOnboardingSettingsRequest(string[] RequiredSteps);
