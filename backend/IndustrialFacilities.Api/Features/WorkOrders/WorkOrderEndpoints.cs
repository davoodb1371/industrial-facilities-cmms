using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.WorkOrders;

public static class WorkOrderEndpoints
{
    public static IEndpointRouteBuilder MapWorkOrderEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/v1/work-orders")
            .WithTags("WorkOrders")
            .RequireAuthorization(AuthenticationPolicies.WorkOrderRead);

        group.MapGet("", ListAsync).WithName("ListWorkOrders");
        group.MapGet("/assignees", ListAssigneesAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderWrite)
            .WithName("ListWorkOrderAssignees");
        group.MapGet("/{id:guid}", GetAsync).WithName("GetWorkOrder");
        group.MapGet("/{id:guid}/history", HistoryAsync).WithName("GetWorkOrderHistory");
        group.MapPost("", CreateAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderWrite)
            .WithName("CreateWorkOrder");
        group.MapPost("/{id:guid}/assign", AssignAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderWrite)
            .WithName("AssignWorkOrder");
        group.MapPost("/{id:guid}/start", StartAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderExecute)
            .WithName("StartWorkOrder");
        group.MapPost("/{id:guid}/hold", HoldAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderExecute)
            .WithName("HoldWorkOrder");
        group.MapPost("/{id:guid}/resume", ResumeAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderExecute)
            .WithName("ResumeWorkOrder");
        group.MapPost("/{id:guid}/complete", CompleteAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderExecute)
            .WithName("CompleteWorkOrder");

        return app;
    }

    private static async Task<IResult> ListAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        WorkOrderStatus? status,
        Guid? siteId,
        Guid? assetId,
        WorkOrderPriority? priority,
        bool? assignedToMe,
        bool? includeClosed,
        CancellationToken cancellationToken)
    {
        var query = db.WorkOrders.AsNoTracking().Where(x => x.TenantId == actor.TenantId);
        var membershipId = await db.TenantMemberships.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.UserId == actor.UserId &&
                        x.IsActive && x.RevokedAtUtc == null)
            .Select(x => x.Id)
            .SingleAsync(cancellationToken);
        var roleCodes = await db.TenantMembershipRoles.AsNoTracking()
            .Where(x => x.MembershipId == membershipId)
            .Select(x => x.RoleCode)
            .ToListAsync(cancellationToken);
        var canManageAssignments = roleCodes.Contains(TenantRoleCodes.TenantAdmin) ||
                                   roleCodes.Contains(TenantRoleCodes.AssetManager) ||
                                   roleCodes.Contains(TenantRoleCodes.MaintenancePlanner);
        if (roleCodes.Contains(TenantRoleCodes.Technician) && !canManageAssignments)
            query = query.Where(x => x.AssignedToUserId == actor.UserId);
        if (status.HasValue) query = query.Where(x => x.Status == status.Value);
        if (siteId.HasValue) query = query.Where(x => x.SiteId == siteId.Value);
        if (assetId.HasValue) query = query.Where(x => x.AssetId == assetId.Value);
        if (priority.HasValue) query = query.Where(x => x.Priority == priority.Value);
        if (assignedToMe == true) query = query.Where(x => x.AssignedToUserId == actor.UserId);
        if (includeClosed != true)
            query = query.Where(x => x.Status != WorkOrderStatus.Completed && x.Status != WorkOrderStatus.Cancelled);

        var orders = await query.OrderByDescending(x => x.CreatedAtUtc)
            .Take(200)
            .ToListAsync(cancellationToken);
        var assignedUserIds = orders
            .Where(x => x.AssignedToUserId.HasValue)
            .Select(x => x.AssignedToUserId!.Value)
            .Distinct()
            .ToArray();
        var assignedMembers = await db.TenantMemberships.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && assignedUserIds.Contains(x.UserId))
            .Select(x => new { x.UserId, x.DisplayName })
            .ToListAsync(cancellationToken);
        var displayNames = assignedMembers.ToDictionary(x => x.UserId, x => x.DisplayName);
        return Results.Ok(orders.Select(order => ToResponse(
            order,
            order.AssignedToUserId.HasValue
                ? displayNames.GetValueOrDefault(order.AssignedToUserId.Value)
                : null)).ToList());
    }

    private static async Task<IResult> ListAssigneesAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var assignableRoles = new[]
        {
            TenantRoleCodes.TenantAdmin,
            TenantRoleCodes.AssetManager,
            TenantRoleCodes.MaintenancePlanner,
            TenantRoleCodes.Technician
        };
        var memberships = await db.TenantMemberships.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.IsActive && x.RevokedAtUtc == null &&
                db.TenantMembershipRoles.Any(role =>
                    role.MembershipId == x.Id && assignableRoles.Contains(role.RoleCode)))
            .OrderBy(x => x.UserId)
            .Select(x => new { x.Id, x.UserId, x.DisplayName, x.Email })
            .ToListAsync(cancellationToken);
        var ids = memberships.Select(x => x.Id).ToArray();
        var roles = await db.TenantMembershipRoles.AsNoTracking()
            .Where(x => ids.Contains(x.MembershipId) && assignableRoles.Contains(x.RoleCode))
            .ToListAsync(cancellationToken);
        var byMembership = roles.GroupBy(x => x.MembershipId)
            .ToDictionary(x => x.Key, x => x.Select(item => item.RoleCode).OrderBy(item => item).ToArray());
        return Results.Ok(memberships.Select(member =>
            new WorkOrderAssigneeResponse(
                member.UserId,
                member.DisplayName,
                member.Email,
                byMembership.GetValueOrDefault(member.Id, Array.Empty<string>()))));
    }

    private static async Task<IResult> GetAsync(
        Guid id,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var item = await db.WorkOrders.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (item is null || !await CanAccessWorkOrderAsync(db, actor, item, cancellationToken))
            return Results.NotFound();
        return Results.Ok(ToResponse(item));
    }

    private static async Task<IResult> HistoryAsync(
        Guid id,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var order = await db.WorkOrders.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (order is null || !await CanAccessWorkOrderAsync(db, actor, order, cancellationToken))
            return Results.NotFound();

        var history = await db.WorkOrderStatusHistories.AsNoTracking()
            .Where(x => x.WorkOrderId == id && x.TenantId == actor.TenantId)
            .OrderBy(x => x.ChangedAtUtc)
            .ThenBy(x => x.Id)
            .Select(x => new WorkOrderStatusHistoryResponse(
                x.Id, x.WorkOrderId, x.FromStatus, x.ToStatus,
                x.ChangedAtUtc, x.ChangedByUserId, x.Comment))
            .ToListAsync(cancellationToken);

        return Results.Ok(history);
    }

    private static async Task<IResult> CreateAsync(
        CreateWorkOrderRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.WorkOrderNumber) || request.WorkOrderNumber.Length > 40 ||
            string.IsNullOrWhiteSpace(request.Title) || request.Title.Length > 180 ||
            request.Description?.Length > 2000 ||
            !Enum.IsDefined(request.WorkOrderType) || !Enum.IsDefined(request.Priority) ||
            (request.ScheduledStartAtUtc.HasValue && request.DueAtUtc.HasValue && request.DueAtUtc.Value < request.ScheduledStartAtUtc.Value))
        {
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["request"] = ["Work order number, title, type, priority or schedule is invalid."]
            });
        }

        var siteExists = await db.Sites.AsNoTracking().AnyAsync(
            x => x.Id == request.SiteId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (!siteExists) return Results.ValidationProblem(new Dictionary<string, string[]> { ["siteId"] = ["The site does not exist or is not active in this tenant."] });

        if (request.AssetId.HasValue)
        {
            var assetExists = await db.Assets.AsNoTracking().AnyAsync(
                x => x.Id == request.AssetId.Value && x.TenantId == actor.TenantId && x.SiteId == request.SiteId && x.Status != AssetStatus.Retired,
                cancellationToken);
            if (!assetExists) return Results.ValidationProblem(new Dictionary<string, string[]> { ["assetId"] = ["The asset does not belong to the selected site and tenant or is retired."] });
        }
        PreventiveMaintenancePlan? linkedPlan = null;
        if (request.PreventiveMaintenancePlanId.HasValue)
        {
            linkedPlan = await db.PreventiveMaintenancePlans.AsNoTracking().SingleOrDefaultAsync(
                x => x.Id == request.PreventiveMaintenancePlanId.Value &&
                     x.TenantId == actor.TenantId &&
                     x.SiteId == request.SiteId &&
                     x.AssetId == request.AssetId,
                cancellationToken);
            if (linkedPlan is null)
                return Results.ValidationProblem(new Dictionary<string, string[]> {
                    ["preventiveMaintenancePlanId"] = ["برنامه انتخاب‌شده به همین تجهیز و سایت تعلق ندارد."]
                });
        }

        var effectiveFormTemplateId = request.FormTemplateId ?? linkedPlan?.FormTemplateId;
        if (effectiveFormTemplateId.HasValue && !await db.ControlledFormTemplates.AsNoTracking().AnyAsync(
                x => x.Id == effectiveFormTemplateId.Value && x.TenantId == actor.TenantId && x.IsActive,
                cancellationToken))
            return Results.ValidationProblem(new Dictionary<string, string[]> {
                ["formTemplateId"] = ["The selected form template is inactive or belongs to another tenant."]
            });

        var duplicate = await db.WorkOrders.AnyAsync(
            x => x.TenantId == actor.TenantId && x.WorkOrderNumber == request.WorkOrderNumber.Trim(),
            cancellationToken);
        if (duplicate) return Results.Conflict(new { error = "A work order with this number already exists in the tenant." });

        var now = DateTimeOffset.UtcNow;
        var order = new WorkOrder
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = request.SiteId,
            AssetId = request.AssetId,
            FormTemplateId = effectiveFormTemplateId,
            PreventiveMaintenancePlanId = linkedPlan?.Id,
            WorkOrderNumber = request.WorkOrderNumber.Trim(),
            Title = request.Title.Trim(),
            Description = string.IsNullOrWhiteSpace(request.Description) ? null : request.Description.Trim(),
            WorkOrderType = request.WorkOrderType,
            Priority = request.Priority,
            Status = WorkOrderStatus.Open,
            RequestedByUserId = actor.UserId,
            RequestedAtUtc = now,
            ScheduledStartAtUtc = request.ScheduledStartAtUtc,
            DueAtUtc = request.DueAtUtc,
            CreatedAtUtc = now,
            UpdatedAtUtc = now,
            Version = 1
        };

        db.WorkOrders.Add(order);
        db.WorkOrderStatusHistories.Add(NewHistory(order, null, WorkOrderStatus.Open, actor.UserId, "Created"));
        db.AuditEvents.Add(NewAudit(order, actor.UserId, "Created", new { order.WorkOrderNumber, order.Status, order.Priority }));
        await db.SaveChangesAsync(cancellationToken);
        return Results.Created($"/api/v1/work-orders/{order.Id}", ToResponse(order));
    }

    private static async Task<IResult> AssignAsync(
        Guid id,
        AssignWorkOrderRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var order = await db.WorkOrders.SingleOrDefaultAsync(
            x => x.Id == id && x.TenantId == actor.TenantId,
            cancellationToken);
        if (order is null) return Results.NotFound();
        if (order.Version != request.ExpectedVersion) return Results.Conflict(new { error = "The work order was changed by another user. Reload it and retry." });
        if (order.Status is WorkOrderStatus.Completed or WorkOrderStatus.Cancelled)
            return Results.Conflict(new { error = "A closed work order cannot be reassigned." });

        var assignableRoles = new[]
        {
            TenantRoleCodes.TenantAdmin,
            TenantRoleCodes.AssetManager,
            TenantRoleCodes.MaintenancePlanner,
            TenantRoleCodes.Technician
        };
        var activeMember = await (
            from membership in db.TenantMemberships.AsNoTracking()
            join role in db.TenantMembershipRoles.AsNoTracking() on membership.Id equals role.MembershipId
            where membership.TenantId == actor.TenantId && membership.UserId == request.AssignedToUserId &&
                  membership.IsActive && membership.RevokedAtUtc == null && assignableRoles.Contains(role.RoleCode)
            select membership.Id).AnyAsync(cancellationToken);
        if (!activeMember) return Results.ValidationProblem(new Dictionary<string, string[]> { ["assignedToUserId"] = ["The assignee must have an active maintenance-capable membership in this tenant."] });

        var oldStatus = order.Status;
        order.AssignedToUserId = request.AssignedToUserId;
        order.Status = WorkOrderStatus.Assigned;
        order.Version++;
        order.UpdatedAtUtc = DateTimeOffset.UtcNow;
        AddTransition(db, order, oldStatus, actor.UserId, request.Comment ?? "Assigned");
        db.AuditEvents.Add(NewAudit(order, actor.UserId, "Assigned", new { order.AssignedToUserId, order.Version }));
        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException) { return Results.Conflict(new { error = "The work order was changed by another user. Reload it and retry." }); }
        return Results.Ok(ToResponse(order));
    }

    private static async Task<IResult> StartAsync(
        Guid id,
        ChangeWorkOrderVersionRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var order = await db.WorkOrders.SingleOrDefaultAsync(x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (order is null) return Results.NotFound();
        if (order.Version != request.ExpectedVersion) return Results.Conflict(new { error = "The work order version is stale." });
        if (order.Status != WorkOrderStatus.Assigned || order.AssignedToUserId is null)
            return Results.Conflict(new { error = "Only an assigned work order can be started." });
        if (order.AssignedToUserId != actor.UserId && !await CanManageWorkOrdersAsync(db, actor, cancellationToken))
            return Results.Forbid();

        var oldStatus = order.Status;
        order.Status = WorkOrderStatus.InProgress;
        order.StartedAtUtc = DateTimeOffset.UtcNow;
        order.UpdatedAtUtc = DateTimeOffset.UtcNow;
        order.Version++;
        AddTransition(db, order, oldStatus, actor.UserId, request.Comment ?? "Started");
        db.AuditEvents.Add(NewAudit(order, actor.UserId, "Started", new { order.Version }));
        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException) { return Results.Conflict(new { error = "The work order version is stale." }); }
        return Results.Ok(ToResponse(order));
    }

    private static async Task<IResult> HoldAsync(
        Guid id,
        ChangeWorkOrderVersionRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.Comment) || request.Comment.Trim().Length < 3 || request.Comment.Length > 1000)
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["comment"] = ["برای توقف موقت، علت مشخصی با حداقل ۳ و حداکثر ۱۰۰۰ نویسه ثبت کنید."]
            });

        var order = await db.WorkOrders.SingleOrDefaultAsync(
            x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (order is null) return Results.NotFound();
        if (order.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "The work order version is stale." });
        if (order.Status != WorkOrderStatus.InProgress)
            return Results.Conflict(new { error = "Only an in-progress work order can be put on hold." });
        if (order.AssignedToUserId != actor.UserId && !await CanManageWorkOrdersAsync(db, actor, cancellationToken))
            return Results.Forbid();

        var oldStatus = order.Status;
        var now = DateTimeOffset.UtcNow;
        order.Status = WorkOrderStatus.OnHold;
        order.UpdatedAtUtc = now;
        order.Version++;
        AddTransition(db, order, oldStatus, actor.UserId, request.Comment.Trim());
        db.AuditEvents.Add(NewAudit(order, actor.UserId, "PutOnHold", new
        {
            order.Version,
            Reason = request.Comment.Trim()
        }));

        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException)
        {
            return Results.Conflict(new { error = "The work order version is stale." });
        }

        return Results.Ok(ToResponse(order));
    }

    private static async Task<IResult> ResumeAsync(
        Guid id,
        ChangeWorkOrderVersionRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.Comment) || request.Comment.Trim().Length < 3 || request.Comment.Length > 1000)
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["comment"] = ["توضیح ادامه کار باید حداقل ۳ و حداکثر ۱۰۰۰ نویسه باشد."]
            });

        var order = await db.WorkOrders.SingleOrDefaultAsync(
            x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (order is null) return Results.NotFound();
        if (order.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "The work order version is stale." });
        if (order.Status != WorkOrderStatus.OnHold)
            return Results.Conflict(new { error = "Only an on-hold work order can be resumed." });
        if (order.AssignedToUserId != actor.UserId && !await CanManageWorkOrdersAsync(db, actor, cancellationToken))
            return Results.Forbid();

        var oldStatus = order.Status;
        var now = DateTimeOffset.UtcNow;
        order.Status = WorkOrderStatus.InProgress;
        order.UpdatedAtUtc = now;
        order.Version++;
        AddTransition(db, order, oldStatus, actor.UserId, request.Comment.Trim());
        db.AuditEvents.Add(NewAudit(order, actor.UserId, "Resumed", new
        {
            order.Version,
            Comment = request.Comment.Trim()
        }));

        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException)
        {
            return Results.Conflict(new { error = "The work order version is stale." });
        }

        return Results.Ok(ToResponse(order));
    }

    private static async Task<IResult> CompleteAsync(
        Guid id,
        CompleteWorkOrderRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var order = await db.WorkOrders.SingleOrDefaultAsync(x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (order is null) return Results.NotFound();
        if (order.Version != request.ExpectedVersion) return Results.Conflict(new { error = "The work order version is stale." });
        if (order.Status != WorkOrderStatus.InProgress)
            return Results.Conflict(new { error = "Only an in-progress work order can be completed." });
        if (order.AssignedToUserId != actor.UserId && !await CanManageWorkOrdersAsync(db, actor, cancellationToken))
            return Results.Forbid();
        if (string.IsNullOrWhiteSpace(request.WorkPerformed) || request.WorkPerformed.Length > 10000 || request.ActualDurationMinutes < 0)
            return Results.ValidationProblem(new Dictionary<string, string[]> { ["completion"] = ["Work performed is required and duration must be zero or greater."] });

        if (order.FormTemplateId.HasValue)
        {
            var requiredFormSubmitted = await db.FormSubmissions.AsNoTracking().AnyAsync(
                x => x.TenantId == actor.TenantId &&
                     x.WorkOrderId == order.Id &&
                     x.AssetId == order.AssetId &&
                     x.TemplateId == order.FormTemplateId.Value,
                cancellationToken);
            if (!requiredFormSubmitted)
                return Results.ValidationProblem(new Dictionary<string, string[]> {
                    ["formSubmission"] = ["ابتدا فرم اجرایی متصل به دستورکار را تکمیل و ثبت کنید؛ سپس امکان بستن دستورکار وجود دارد."]
                });
        }

        var oldStatus = order.Status;
        order.Status = WorkOrderStatus.Completed;
        order.WorkPerformed = request.WorkPerformed.Trim();
        order.ActualDurationMinutes = request.ActualDurationMinutes;
        order.CompletedAtUtc = DateTimeOffset.UtcNow;
        order.UpdatedAtUtc = order.CompletedAtUtc.Value;
        order.Version++;
        AddTransition(db, order, oldStatus, actor.UserId, request.Comment ?? "Completed");
        db.AuditEvents.Add(NewAudit(order, actor.UserId, "Completed", new { order.ActualDurationMinutes, order.Version }));
        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateConcurrencyException) { return Results.Conflict(new { error = "The work order version is stale." }); }
        return Results.Ok(ToResponse(order));
    }

    private static async Task<bool> CanAccessWorkOrderAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        WorkOrder order,
        CancellationToken cancellationToken)
    {
        if (order.AssignedToUserId == actor.UserId) return true;
        var readableRoles = new[]
        {
            TenantRoleCodes.TenantAdmin,
            TenantRoleCodes.AssetManager,
            TenantRoleCodes.AssetViewer,
            TenantRoleCodes.MaintenancePlanner
        };
        return await (
            from membership in db.TenantMemberships.AsNoTracking()
            join role in db.TenantMembershipRoles.AsNoTracking() on membership.Id equals role.MembershipId
            where membership.TenantId == actor.TenantId &&
                  membership.UserId == actor.UserId &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  readableRoles.Contains(role.RoleCode)
            select membership.Id).AnyAsync(cancellationToken);
    }

    private static Task<bool> CanManageWorkOrdersAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var managerRoles = new[]
        {
            TenantRoleCodes.TenantAdmin,
            TenantRoleCodes.AssetManager,
            TenantRoleCodes.MaintenancePlanner
        };
        return (
            from membership in db.TenantMemberships.AsNoTracking()
            join role in db.TenantMembershipRoles.AsNoTracking() on membership.Id equals role.MembershipId
            where membership.TenantId == actor.TenantId && membership.UserId == actor.UserId &&
                  membership.IsActive && membership.RevokedAtUtc == null && managerRoles.Contains(role.RoleCode)
            select membership.Id).AnyAsync(cancellationToken);
    }

    private static void AddTransition(FacilitiesDbContext db, WorkOrder order, WorkOrderStatus from, Guid actorUserId, string comment)
    {
        db.WorkOrderStatusHistories.Add(NewHistory(order, from, order.Status, actorUserId, comment));
    }

    private static WorkOrderStatusHistory NewHistory(WorkOrder order, WorkOrderStatus? from, WorkOrderStatus to, Guid actorUserId, string? comment) => new()
    {
        Id = Guid.NewGuid(), TenantId = order.TenantId, WorkOrderId = order.Id,
        FromStatus = from, ToStatus = to, ChangedAtUtc = DateTimeOffset.UtcNow,
        ChangedByUserId = actorUserId, Comment = string.IsNullOrWhiteSpace(comment) ? null : comment.Trim()
    };

    private static AuditEvent NewAudit(WorkOrder order, Guid actorUserId, string action, object details) => new()
    {
        Id = Guid.NewGuid(), TenantId = order.TenantId, ActorUserId = actorUserId,
        EntityType = "WorkOrder", EntityId = order.Id, Action = action,
        OccurredAtUtc = DateTimeOffset.UtcNow, DetailsJson = JsonSerializer.Serialize(details)
    };

    private static WorkOrderResponse ToResponse(
        WorkOrder order,
        string? assignedToDisplayName = null) => new(
        order.Id, order.TenantId, order.SiteId, order.AssetId, order.FormTemplateId,
        order.PreventiveMaintenancePlanId, order.WorkOrderNumber,
        order.Title, order.Description, order.WorkOrderType, order.Priority, order.Status,
        order.RequestedByUserId, order.AssignedToUserId, order.RequestedAtUtc,
        order.ScheduledStartAtUtc, order.DueAtUtc, order.StartedAtUtc, order.CompletedAtUtc,
        order.WorkPerformed, order.ActualDurationMinutes, order.Version, assignedToDisplayName);
}

public sealed record CreateWorkOrderRequest(
    string WorkOrderNumber,
    Guid SiteId,
    Guid? AssetId,
    string Title,
    string? Description,
    WorkOrderType WorkOrderType,
    WorkOrderPriority Priority,
    DateTimeOffset? ScheduledStartAtUtc,
    DateTimeOffset? DueAtUtc,
    Guid? FormTemplateId = null,
    Guid? PreventiveMaintenancePlanId = null);

public sealed record AssignWorkOrderRequest(Guid AssignedToUserId, int ExpectedVersion, string? Comment);
public sealed record WorkOrderAssigneeResponse(
    Guid UserId, string? DisplayName, string? Email, IReadOnlyList<string> RoleCodes);
public sealed record ChangeWorkOrderVersionRequest(int ExpectedVersion, string? Comment);
public sealed record CompleteWorkOrderRequest(int ExpectedVersion, string WorkPerformed, int ActualDurationMinutes, string? Comment);
public sealed record WorkOrderStatusHistoryResponse(
    Guid Id,
    Guid WorkOrderId,
    WorkOrderStatus? FromStatus,
    WorkOrderStatus ToStatus,
    DateTimeOffset ChangedAtUtc,
    Guid ChangedByUserId,
    string? Comment);

public sealed record WorkOrderResponse(
    Guid Id,
    Guid TenantId,
    Guid SiteId,
    Guid? AssetId,
    Guid? FormTemplateId,
    Guid? PreventiveMaintenancePlanId,
    string WorkOrderNumber,
    string Title,
    string? Description,
    WorkOrderType WorkOrderType,
    WorkOrderPriority Priority,
    WorkOrderStatus Status,
    Guid RequestedByUserId,
    Guid? AssignedToUserId,
    DateTimeOffset RequestedAtUtc,
    DateTimeOffset? ScheduledStartAtUtc,
    DateTimeOffset? DueAtUtc,
    DateTimeOffset? StartedAtUtc,
    DateTimeOffset? CompletedAtUtc,
    string? WorkPerformed,
    int? ActualDurationMinutes,
    int Version,
    string? AssignedToDisplayName = null);