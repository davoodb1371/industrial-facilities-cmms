using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Features.Assets;
using System.Text.Json;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.PreventiveMaintenance;

public static class PreventiveMaintenanceEndpoints
{
    public static IEndpointRouteBuilder MapPreventiveMaintenanceEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/preventive-maintenance");
        group.MapGet("/plans", ListPlans).RequireAuthorization(AuthenticationPolicies.WorkOrderRead);
        group.MapGet("/assets", ListEligibleAssets).RequireAuthorization(AuthenticationPolicies.WorkOrderRead);
        group.MapGet("/plans/due", ListDuePlans).RequireAuthorization(AuthenticationPolicies.WorkOrderRead);
        group.MapGet("/plans/{planId:guid}", GetPlan).RequireAuthorization(AuthenticationPolicies.WorkOrderRead);
        group.MapGet("/plans/{planId:guid}/history", GetPlanHistory).RequireAuthorization(AuthenticationPolicies.WorkOrderRead);
        group.MapPost("/plans", CreatePlan).RequireAuthorization(AuthenticationPolicies.WorkOrderWrite);
        group.MapPut("/plans/{planId:guid}", UpdatePlan).RequireAuthorization(AuthenticationPolicies.WorkOrderWrite);
        group.MapPut("/plans/{planId:guid}/checklist", RevisePlanChecklist)
            .RequireAuthorization(AuthenticationPolicies.FormManage)
            .WithName("RevisePreventivePlanChecklist");
        group.MapPost("/plans/{planId:guid}/issue", IssuePlanWorkOrder)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderWrite)
            .WithName("IssuePreventivePlanWorkOrder");
        group.MapPost("/generate-due", GenerateDueWorkOrders).RequireAuthorization(AuthenticationPolicies.WorkOrderWrite);
        return endpoints;
    }

    private static async Task<IResult> ListEligibleAssets(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var assets = await db.Assets.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.Status != AssetStatus.Retired)
            .OrderBy(x => x.Code)
            .Take(500)
            .Select(x => new PreventiveMaintenanceAssetOptionResponse(
                x.Id, x.Code, x.Name, x.SiteId))
            .ToListAsync(cancellationToken);
        return Results.Ok(assets);
    }

    private static async Task<IResult> ListPlans(FacilitiesDbContext db, RequestActor actor, CancellationToken cancellationToken)
    {
        var entities = await db.PreventiveMaintenancePlans.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId)
            .OrderBy(x => x.NextDueOn).ThenBy(x => x.Code)
            .ToListAsync(cancellationToken);
        return Results.Ok(entities.Select(ToResponse).ToList());
    }

    private static async Task<IResult> ListDuePlans(FacilitiesDbContext db, RequestActor actor, CancellationToken cancellationToken)
    {
        var candidates = await db.PreventiveMaintenancePlans.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.IsActive)
            .OrderBy(x => x.NextDueOn)
            .ToListAsync(cancellationToken);
        var siteIds = candidates.Select(x => x.SiteId).Distinct().ToArray();
        var siteTimeZones = await db.Sites.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && siteIds.Contains(x.Id))
            .Select(x => new { x.Id, x.TimeZoneId })
            .ToDictionaryAsync(x => x.Id, x => x.TimeZoneId, cancellationToken);
        var plans = candidates
            .Where(x => x.NextDueOn <= PlantToday(siteTimeZones.GetValueOrDefault(x.SiteId)).AddDays(x.LeadTimeDays))
            .Select(ToResponse)
            .ToList();
        return Results.Ok(plans);
    }

    private static async Task<IResult> GetPlan(Guid planId, FacilitiesDbContext db, RequestActor actor, CancellationToken cancellationToken)
    {
        var plan = await db.PreventiveMaintenancePlans.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == planId && x.TenantId == actor.TenantId, cancellationToken);
        return plan is null ? Results.NotFound() : Results.Ok(ToResponse(plan));
    }

    private static async Task<IResult> GetPlanHistory(Guid planId, FacilitiesDbContext db, RequestActor actor, CancellationToken cancellationToken)
    {
        var planExists = await db.PreventiveMaintenancePlans.AsNoTracking()
            .AnyAsync(x => x.Id == planId && x.TenantId == actor.TenantId, cancellationToken);
        if (!planExists) return Results.NotFound();
        var history = await db.PreventiveMaintenanceOccurrences.AsNoTracking()
            .Where(x => x.PlanId == planId && x.TenantId == actor.TenantId)
            .OrderByDescending(x => x.DueOn)
            .Select(x => new PreventiveMaintenanceOccurrenceResponse(
                x.Id, x.PlanId, x.AssetId, x.WorkOrderId, x.DueOn, x.GeneratedAtUtc, x.GeneratedByUserId))
            .ToListAsync(cancellationToken);
        return Results.Ok(history);
    }

    private static async Task<IResult> CreatePlan(
        CreatePreventiveMaintenancePlanRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var validation = Validate(request.Code, request.Title, request.Description, request.Frequency, request.IntervalValue, request.LeadTimeDays, request.FirstDueOn);
        if (validation is not null) return Results.ValidationProblem(validation);
        var code = request.Code.Trim();
        if (await db.PreventiveMaintenancePlans.AnyAsync(x => x.TenantId == actor.TenantId && x.Code == code, cancellationToken))
            return Results.Conflict(new { error = "A preventive-maintenance plan with this code already exists in this tenant." });
        var asset = await db.Assets.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == request.AssetId && x.TenantId == actor.TenantId && x.Status != AssetStatus.Retired, cancellationToken);
        if (asset is null) return Results.NotFound(new { error = "The asset was not found in the current tenant." });
        if (request.FormTemplateId.HasValue && !await db.ControlledFormTemplates.AsNoTracking().AnyAsync(
                x => x.Id == request.FormTemplateId.Value && x.TenantId == actor.TenantId && x.IsActive,
                cancellationToken))
            return Results.ValidationProblem(new Dictionary<string, string[]> {
                ["formTemplateId"] = ["قالب فرم انتخاب‌شده فعال نیست یا به حساب جاری تعلق ندارد."]
            });

        var now = DateTimeOffset.UtcNow;
        var plan = new PreventiveMaintenancePlan
        {
            Id = Guid.NewGuid(), TenantId = actor.TenantId, SiteId = asset.SiteId, AssetId = asset.Id,
            FormTemplateId = request.FormTemplateId,
            Code = code, Title = request.Title.Trim(), Description = request.Description?.Trim(),
            Frequency = request.Frequency, IntervalValue = request.IntervalValue,
            AnchorDayOfMonth = request.FirstDueOn.Day,
            AnchorIsMonthEnd = request.FirstDueOn.Day == DateTime.DaysInMonth(request.FirstDueOn.Year, request.FirstDueOn.Month),
            NextDueOn = request.FirstDueOn, LeadTimeDays = request.LeadTimeDays,
            AutoGenerateWorkOrder = request.AutoGenerateWorkOrder, IsActive = true,
            CreatedAtUtc = now, CreatedByUserId = actor.UserId, UpdatedAtUtc = now,
            UpdatedByUserId = actor.UserId, Version = 1
        };
        db.PreventiveMaintenancePlans.Add(plan);
        await db.SaveChangesAsync(cancellationToken);
        return Results.Created($"/api/v1/preventive-maintenance/plans/{plan.Id}", ToResponse(plan));
    }

    private static async Task<IResult> UpdatePlan(
        Guid planId,
        UpdatePreventiveMaintenancePlanRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var validation = Validate(request.Code, request.Title, request.Description, request.Frequency, request.IntervalValue, request.LeadTimeDays, request.NextDueOn);
        if (validation is not null) return Results.ValidationProblem(validation);
        var plan = await db.PreventiveMaintenancePlans.SingleOrDefaultAsync(
            x => x.Id == planId && x.TenantId == actor.TenantId, cancellationToken);
        if (plan is null) return Results.NotFound();
        if (plan.Version != request.ExpectedVersion) return Results.Conflict(new { error = "The plan was changed by another user. Reload it and retry." });
        if (request.FormTemplateId.HasValue && request.FormTemplateId != plan.FormTemplateId &&
            !await db.ControlledFormTemplates.AsNoTracking().AnyAsync(
                x => x.Id == request.FormTemplateId.Value && x.TenantId == actor.TenantId && x.IsActive,
                cancellationToken))
            return Results.ValidationProblem(new Dictionary<string, string[]> {
                ["formTemplateId"] = ["قالب فرم انتخاب‌شده فعال نیست یا به حساب جاری تعلق ندارد."]
            });
        var code = request.Code.Trim();
        if (await db.PreventiveMaintenancePlans.AnyAsync(x => x.TenantId == actor.TenantId && x.Id != planId && x.Code == code, cancellationToken))
            return Results.Conflict(new { error = "A preventive-maintenance plan with this code already exists in this tenant." });

        plan.Code = code;
        plan.Title = request.Title.Trim();
        plan.Description = request.Description?.Trim();
        plan.FormTemplateId = request.FormTemplateId;
        plan.Frequency = request.Frequency;
        plan.IntervalValue = request.IntervalValue;
        plan.AnchorDayOfMonth = request.NextDueOn.Day;
        plan.AnchorIsMonthEnd = request.NextDueOn.Day == DateTime.DaysInMonth(request.NextDueOn.Year, request.NextDueOn.Month);
        plan.NextDueOn = request.NextDueOn;
        plan.LeadTimeDays = request.LeadTimeDays;
        plan.AutoGenerateWorkOrder = request.AutoGenerateWorkOrder;
        plan.IsActive = request.IsActive;
        plan.UpdatedAtUtc = DateTimeOffset.UtcNow;
        plan.UpdatedByUserId = actor.UserId;
        plan.Version++;
        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException) { return Results.Conflict(new { error = "The plan was changed by another user. Reload it and retry." }); }
        return Results.Ok(ToResponse(plan));
    }

    private static async Task<IResult> IssuePlanWorkOrder(
        Guid planId,
        IssuePreventivePlanRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var plan = await db.PreventiveMaintenancePlans.SingleOrDefaultAsync(
            x => x.Id == planId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (plan is null) return Results.NotFound();
        if (!plan.IsActive) return Results.Conflict(new { error = "برنامه غیرفعال است و دستورکار نمی‌گیرد." });
        if (plan.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "برنامه توسط کاربر دیگری تغییر کرده است؛ فهرست را تازه‌سازی کنید." });
        if (!plan.FormTemplateId.HasValue)
            return Results.Conflict(new { error = "قبل از صدور دستورکار، یک چک‌لیست اجرایی به برنامه متصل کنید." });
        var hasActiveChecklist = await db.ControlledFormTemplates.AsNoTracking().AnyAsync(
            x => x.Id == plan.FormTemplateId.Value && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (!hasActiveChecklist)
            return Results.Conflict(new { error = "نسخه فعال چک‌لیست این برنامه پیدا نشد؛ ابتدا آن را بازبینی و ذخیره کنید." });

        var dueOn = request.DueOn ?? plan.NextDueOn;
        if (dueOn != plan.NextDueOn)
            return Results.Conflict(new { error = "تاریخ صدور باید با سررسید بعدی برنامه یکسان باشد؛ ابتدا تاریخ برنامه را ویرایش و ذخیره کنید." });

        var alreadyIssued = await db.PreventiveMaintenanceOccurrences.AnyAsync(
            x => x.TenantId == actor.TenantId && x.PlanId == plan.Id && x.DueOn == dueOn,
            cancellationToken);
        if (alreadyIssued)
            return Results.Conflict(new { error = "برای این سررسید قبلاً دستورکار صادر شده است." });

        var now = DateTimeOffset.UtcNow;
        var generated = PreventiveWorkOrderFactory.Create(plan, actor.UserId, dueOn, now);
        db.WorkOrders.Add(generated.WorkOrder);
        db.WorkOrderStatusHistories.Add(generated.StatusHistory);
        db.AuditEvents.Add(generated.AuditEvent);
        db.PreventiveMaintenanceOccurrences.Add(new PreventiveMaintenanceOccurrence
        {
            Id = Guid.NewGuid(),
            TenantId = plan.TenantId,
            PlanId = plan.Id,
            AssetId = plan.AssetId,
            WorkOrderId = generated.WorkOrder.Id,
            DueOn = dueOn,
            GeneratedAtUtc = now,
            GeneratedByUserId = actor.UserId
        });

        plan.LastGeneratedAtUtc = now;
        plan.NextDueOn = MaintenanceScheduleCalculator.NextDueDate(
            dueOn, plan.Frequency, plan.IntervalValue, plan.AnchorDayOfMonth, plan.AnchorIsMonthEnd);
        plan.Version++;
        plan.UpdatedAtUtc = now;
        plan.UpdatedByUserId = actor.UserId;

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "برای این موعد دستورکار دیگری ثبت شده یا هم‌زمان برنامه تغییر کرده است؛ فهرست را تازه‌سازی کنید." });
        }

        return Results.Created(
            $"/api/v1/work-orders/{generated.WorkOrder.Id}",
            new
            {
                workOrder = generated.WorkOrder,
                previousDueOn = dueOn,
                nextDueOn = plan.NextDueOn
            });
    }

    private static async Task<IResult> RevisePlanChecklist(
        Guid planId,
        RevisePlanChecklistRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        string? schemaError = null;
        if (request.Schema.ValueKind != JsonValueKind.Object ||
            !SpecificationSchemaValidator.TryValidateSchema(request.Schema, out schemaError))
        {
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["schema"] = [schemaError ?? "ساختار چک‌لیست معتبر نیست."]
            });
        }

        var fields = request.Schema.GetProperty("fields");
        if (fields.GetArrayLength() == 0)
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["schema"] = ["چک‌لیست نمی‌تواند بدون هیچ فعالیتی منتشر شود."]
            });

        var plan = await db.PreventiveMaintenancePlans.SingleOrDefaultAsync(
            x => x.Id == planId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (plan is null) return Results.NotFound();
        if (plan.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "برنامه توسط کاربر دیگری تغییر کرده است؛ فهرست را تازه‌سازی کنید." });
        if (!plan.FormTemplateId.HasValue)
            return Results.Conflict(new { error = "برای این برنامه هنوز فرم اجرایی متصل نشده است." });

        var current = await db.ControlledFormTemplates.SingleOrDefaultAsync(
            x => x.Id == plan.FormTemplateId.Value && x.TenantId == actor.TenantId,
            cancellationToken);
        if (current is null)
            return Results.Conflict(new { error = "قالب فرم متصل به برنامه پیدا نشد." });

        var versions = await db.ControlledFormTemplates
            .Where(x => x.TenantId == actor.TenantId && x.Code == current.Code)
            .ToListAsync(cancellationToken);
        var now = DateTimeOffset.UtcNow;
        foreach (var version in versions.Where(x => x.IsActive))
            version.IsActive = false;

        var revised = new ControlledFormTemplate
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            Code = current.Code,
            Title = current.Title,
            Category = current.Category,
            Description = current.Description,
            Version = versions.Count == 0 ? 1 : versions.Max(x => x.Version) + 1,
            SchemaJson = request.Schema.GetRawText(),
            IsActive = true,
            CreatedAtUtc = now,
            CreatedByUserId = actor.UserId
        };
        db.ControlledFormTemplates.Add(revised);
        plan.FormTemplateId = revised.Id;
        plan.Version++;
        plan.UpdatedAtUtc = now;
        plan.UpdatedByUserId = actor.UserId;
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "PreventiveMaintenancePlan",
            EntityId = plan.Id,
            Action = "ChecklistRevised",
            OccurredAtUtc = now,
            DetailsJson = JsonSerializer.Serialize(new
            {
                plan.Code,
                PreviousTemplateId = current.Id,
                NewTemplateId = revised.Id,
                PreviousVersion = current.Version,
                NewVersion = revised.Version,
                FieldCount = fields.GetArrayLength()
            })
        });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "نسخه جدید چک‌لیست ذخیره نشد؛ فهرست را تازه‌سازی و دوباره تلاش کنید." });
        }

        return Results.Ok(new
        {
            plan = ToResponse(plan),
            template = ToTemplateSummary(revised)
        });
    }

    private static object ToTemplateSummary(ControlledFormTemplate template)
    {
        using var schema = JsonDocument.Parse(template.SchemaJson);
        return new
        {
            template.Id,
            template.Code,
            template.Title,
            template.Category,
            template.Description,
            template.Version,
            template.IsActive,
            Schema = schema.RootElement.Clone()
        };
    }

    private static async Task<IResult> GenerateDueWorkOrders(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var candidates = await db.PreventiveMaintenancePlans
            .Where(x => x.TenantId == actor.TenantId && x.IsActive && x.AutoGenerateWorkOrder)
            .OrderBy(x => x.NextDueOn).ToListAsync(cancellationToken);
        var siteIds = candidates.Select(x => x.SiteId).Distinct().ToArray();
        var siteTimeZones = await db.Sites.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && siteIds.Contains(x.Id))
            .Select(x => new { x.Id, x.TimeZoneId })
            .ToDictionaryAsync(x => x.Id, x => x.TimeZoneId, cancellationToken);
        var plans = candidates
            .Where(x => x.NextDueOn <= PlantToday(siteTimeZones.GetValueOrDefault(x.SiteId)))
            .ToList();
        var generated = new List<GeneratedWorkOrderResponse>();
        var now = DateTimeOffset.UtcNow;

        foreach (var plan in plans)
        {
            var dueOn = plan.NextDueOn;
            var alreadyGenerated = await db.PreventiveMaintenanceOccurrences.AnyAsync(
                x => x.PlanId == plan.Id && x.DueOn == dueOn, cancellationToken);
            if (alreadyGenerated) continue;

            var generatedWorkOrder = PreventiveWorkOrderFactory.Create(plan, actor.UserId, dueOn, now);
            db.WorkOrders.Add(generatedWorkOrder.WorkOrder);
            db.WorkOrderStatusHistories.Add(generatedWorkOrder.StatusHistory);
            db.AuditEvents.Add(generatedWorkOrder.AuditEvent);
            var occurrence = new PreventiveMaintenanceOccurrence
            {
                Id = Guid.NewGuid(), TenantId = plan.TenantId, PlanId = plan.Id,
                AssetId = plan.AssetId, WorkOrderId = generatedWorkOrder.WorkOrder.Id, DueOn = dueOn,
                GeneratedAtUtc = now, GeneratedByUserId = actor.UserId
            };
            db.PreventiveMaintenanceOccurrences.Add(occurrence);
            plan.LastGeneratedAtUtc = now;
            plan.NextDueOn = MaintenanceScheduleCalculator.NextDueDate(dueOn, plan.Frequency, plan.IntervalValue, plan.AnchorDayOfMonth, plan.AnchorIsMonthEnd);
            plan.Version++;
            plan.UpdatedAtUtc = now;
            plan.UpdatedByUserId = actor.UserId;
            generated.Add(new GeneratedWorkOrderResponse(plan.Id, generatedWorkOrder.WorkOrder.Id, plan.AssetId, dueOn, plan.NextDueOn));
        }

        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException) { return Results.Conflict(new { error = "One or more plans were concurrently generated or edited. Refresh and retry." }); }
        catch (DbUpdateException) { return Results.Conflict(new { error = "A duplicate or conflicting preventive-maintenance occurrence was detected. No partial batch was committed." }); }
        return Results.Ok(new GenerateDueResponse(generated.Count, generated));
    }

    private static DateOnly PlantToday(string? timeZoneId)
    {
        if (!string.IsNullOrWhiteSpace(timeZoneId))
        {
            try
            {
                var zone = TimeZoneInfo.FindSystemTimeZoneById(timeZoneId);
                return DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(DateTimeOffset.UtcNow, zone).DateTime);
            }
            catch (TimeZoneNotFoundException) { }
            catch (InvalidTimeZoneException) { }
        }

        return DateOnly.FromDateTime(DateTime.UtcNow);
    }

    private static Dictionary<string, string[]>? Validate(
        string code, string title, string? description, MaintenanceFrequency frequency,
        int interval, int leadTime, DateOnly dueOn)
    {
        var errors = new Dictionary<string, string[]>();
        if (string.IsNullOrWhiteSpace(code) || code.Trim().Length > 40 || !System.Text.RegularExpressions.Regex.IsMatch(code.Trim(), "^[A-Za-z0-9._-]+$"))
            errors[nameof(code)] = new[] { "Code is required, must be 40 characters or fewer, and may contain only letters, digits, dot, underscore, and hyphen." };
        if (string.IsNullOrWhiteSpace(title) || title.Trim().Length > 160) errors[nameof(title)] = new[] { "Title is required and must be 160 characters or fewer." };
        if (description?.Length > 2000) errors[nameof(description)] = new[] { "Description must be 2000 characters or fewer." };
        if (dueOn == DateOnly.MinValue) errors[nameof(dueOn)] = new[] { "A valid first/next due date is required." };
        if (!Enum.IsDefined(frequency)) errors[nameof(frequency)] = new[] { "Frequency is not supported." };
        if (interval is < 1 or > 365) errors[nameof(interval)] = new[] { "Interval must be between 1 and 365." };
        if (leadTime is < 0 or > 365) errors[nameof(leadTime)] = new[] { "Lead time must be between 0 and 365 days." };
        return errors.Count == 0 ? null : errors;
    }

    private static PreventiveMaintenancePlanResponse ToResponse(PreventiveMaintenancePlan plan) => new(
        plan.Id, plan.TenantId, plan.SiteId, plan.AssetId, plan.FormTemplateId, plan.Code, plan.Title,
        plan.Description, plan.Frequency, plan.IntervalValue, plan.AnchorDayOfMonth,
        plan.AnchorIsMonthEnd, plan.NextDueOn, plan.LeadTimeDays, plan.AutoGenerateWorkOrder, plan.IsActive,
        plan.LastGeneratedAtUtc, plan.Version);
}

public sealed record CreatePreventiveMaintenancePlanRequest(
    string Code, string Title, Guid AssetId, MaintenanceFrequency Frequency,
    int IntervalValue, DateOnly FirstDueOn, int LeadTimeDays = 0,
    bool AutoGenerateWorkOrder = true, string? Description = null, Guid? FormTemplateId = null);

public sealed record IssuePreventivePlanRequest(int ExpectedVersion, DateOnly? DueOn = null);
public sealed record RevisePlanChecklistRequest(int ExpectedVersion, JsonElement Schema);

public sealed record UpdatePreventiveMaintenancePlanRequest(
    string Code, string Title, string? Description, MaintenanceFrequency Frequency,
    int IntervalValue, DateOnly NextDueOn, int LeadTimeDays,
    bool AutoGenerateWorkOrder, bool IsActive, int ExpectedVersion, Guid? FormTemplateId = null);

public sealed record PreventiveMaintenancePlanResponse(
    Guid Id, Guid TenantId, Guid SiteId, Guid AssetId, Guid? FormTemplateId, string Code, string Title,
    string? Description, MaintenanceFrequency Frequency, int IntervalValue,
    int AnchorDayOfMonth, bool AnchorIsMonthEnd, DateOnly NextDueOn,
    int LeadTimeDays, bool AutoGenerateWorkOrder,
    bool IsActive, DateTimeOffset? LastGeneratedAtUtc, int Version);

public sealed record PreventiveMaintenanceAssetOptionResponse(
    Guid Id, string Code, string Name, Guid SiteId);

public sealed record PreventiveMaintenanceOccurrenceResponse(
    Guid Id, Guid PlanId, Guid AssetId, Guid WorkOrderId, DateOnly DueOn,
    DateTimeOffset GeneratedAtUtc, Guid GeneratedByUserId);

public sealed record GeneratedWorkOrderResponse(
    Guid PlanId, Guid WorkOrderId, Guid AssetId, DateOnly DueOn, DateOnly NextDueOn);

public sealed record GenerateDueResponse(int GeneratedCount, IReadOnlyList<GeneratedWorkOrderResponse> WorkOrders);