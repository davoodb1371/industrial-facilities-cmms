using System.Text.Json;
using System.Text.RegularExpressions;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Features.Assets;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Forms;

public static partial class FormManagementEndpoints
{
    public static IEndpointRouteBuilder MapFormManagementEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/v1/forms")
            .WithTags("ControlledForms")
            .RequireAuthorization(AuthenticationPolicies.FormRead);

        group.MapGet("/templates", ListTemplates).WithName("ListFormTemplates");
        group.MapPost("/templates", CreateTemplate)
            .RequireAuthorization(AuthenticationPolicies.FormManage)
            .WithName("CreateFormTemplate");
        group.MapGet("/submissions", ListSubmissions).WithName("ListFormSubmissions");
        group.MapGet("/submissions/{id:guid}", GetSubmission).WithName("GetFormSubmission");
        group.MapPost("/submissions", CreateSubmission)
            .RequireAuthorization(AuthenticationPolicies.FormSubmit)
            .WithName("CreateFormSubmission");

        return app;
    }

    private static async Task<IResult> ListTemplates(
        FacilitiesDbContext db,
        RequestActor actor,
        bool? includeInactive,
        Guid? assetId,
        CancellationToken cancellationToken)
    {
        var query = db.ControlledFormTemplates.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId);
        if (includeInactive != true) query = query.Where(x => x.IsActive);
        if (assetId.HasValue)
        {
            var assetExists = await db.Assets.AnyAsync(
                x => x.Id == assetId.Value && x.TenantId == actor.TenantId,
                cancellationToken);
            if (!assetExists) return Results.NotFound(new { error = "تجهیز در سازمان جاری پیدا نشد." });

            // Only return forms already connected to this equipment's PM plans,
            // work orders or submitted field records. Unrelated tenant forms stay hidden.
            query = query.Where(template =>
                db.PreventiveMaintenancePlans.Any(plan =>
                    plan.TenantId == actor.TenantId &&
                    plan.AssetId == assetId.Value &&
                    plan.FormTemplateId == template.Id) ||
                db.WorkOrders.Any(order =>
                    order.TenantId == actor.TenantId &&
                    order.AssetId == assetId.Value &&
                    order.FormTemplateId == template.Id) ||
                db.FormSubmissions.Any(submission =>
                    submission.TenantId == actor.TenantId &&
                    submission.AssetId == assetId.Value &&
                    submission.TemplateId == template.Id));
        }

        var templates = await query
            .OrderBy(x => x.Code)
            .ThenByDescending(x => x.Version)
            .Take(300)
            .ToListAsync(cancellationToken);

        return Results.Ok(templates.Select(ToTemplateResponse));
    }

    private static async Task<IResult> CreateTemplate(
        CreateFormTemplateRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var requestedCode = request.Code?.Trim();
        if (string.IsNullOrWhiteSpace(requestedCode) || !CodeRegex().IsMatch(requestedCode))
            return Invalid("code", "Code must start with a letter and contain only letters, numbers, underscores or hyphens.");

        if (string.IsNullOrWhiteSpace(request.Title) || request.Title.Trim().Length > 160)
            return Invalid("title", "Title is required and must not exceed 160 characters.");

        if (string.IsNullOrWhiteSpace(request.Category) || request.Category.Trim().Length > 60)
            return Invalid("category", "Category is required and must not exceed 60 characters.");

        if (request.Description?.Length > 1000)
            return Invalid("description", "Description must not exceed 1000 characters.");

        if (!SpecificationSchemaValidator.TryValidateSchema(request.Schema, out var schemaError))
            return Invalid("schema", schemaError!);

        var code = requestedCode.ToUpperInvariant();
        var previousVersions = await db.ControlledFormTemplates
            .Where(x => x.TenantId == actor.TenantId && x.Code == code && x.IsActive)
            .ToListAsync(cancellationToken);
        var version = previousVersions.Count == 0 ? 1 : previousVersions.Max(x => x.Version) + 1;
        foreach (var previous in previousVersions) previous.IsActive = false;

        var template = new ControlledFormTemplate
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            Code = code,
            Title = request.Title.Trim(),
            Category = request.Category.Trim(),
            Description = string.IsNullOrWhiteSpace(request.Description) ? null : request.Description.Trim(),
            Version = version,
            SchemaJson = request.Schema.GetRawText(),
            IsActive = true,
            CreatedAtUtc = DateTimeOffset.UtcNow,
            CreatedByUserId = actor.UserId
        };

        db.ControlledFormTemplates.Add(template);
        AddAudit(db, actor, httpContext, "ControlledFormTemplate", template.Id, "Published",
            new { template.Code, template.Title, template.Version });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "A concurrent template version was published. Reload the template list and retry." });
        }

        return Results.Created($"/api/v1/forms/templates/{template.Id}", ToTemplateResponse(template));
    }

    private static async Task<IResult> ListSubmissions(
        FacilitiesDbContext db,
        RequestActor actor,
        Guid? siteId,
        Guid? assetId,
        Guid? workOrderId,
        string? templateCode,
        CancellationToken cancellationToken)
    {
        var query = db.FormSubmissions.AsNoTracking().Where(x => x.TenantId == actor.TenantId);
        if (!await CanReadAllWorkOrdersAsync(db, actor, cancellationToken))
        {
            query = query.Where(x => x.WorkOrderId.HasValue &&
                db.WorkOrders.Any(order =>
                    order.Id == x.WorkOrderId.Value &&
                    order.TenantId == actor.TenantId &&
                    order.AssignedToUserId == actor.UserId));
        }
        if (siteId.HasValue) query = query.Where(x => x.SiteId == siteId.Value);
        if (assetId.HasValue) query = query.Where(x => x.AssetId == assetId.Value);
        if (workOrderId.HasValue) query = query.Where(x => x.WorkOrderId == workOrderId.Value);
        if (!string.IsNullOrWhiteSpace(templateCode))
        {
            var code = templateCode.Trim().ToUpperInvariant();
            query = query.Where(x => x.TemplateCode == code);
        }

        var submissions = await query
            .OrderByDescending(x => x.SubmittedAtUtc)
            .Take(200)
            .ToListAsync(cancellationToken);
        return Results.Ok(submissions.Select(ToSubmissionResponse));
    }

    private static async Task<IResult> GetSubmission(
        Guid id,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var submission = await db.FormSubmissions.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == id && x.TenantId == actor.TenantId, cancellationToken);
        if (submission is null) return Results.NotFound();
        if (submission.WorkOrderId.HasValue)
        {
            var linkedOrder = await db.WorkOrders.AsNoTracking()
                .SingleOrDefaultAsync(
                    x => x.Id == submission.WorkOrderId.Value && x.TenantId == actor.TenantId,
                    cancellationToken);
            if (linkedOrder is null ||
                (linkedOrder.AssignedToUserId != actor.UserId &&
                 !await CanReadAllWorkOrdersAsync(db, actor, cancellationToken)))
                return Results.NotFound();
        }
        else if (!await CanReadAllWorkOrdersAsync(db, actor, cancellationToken))
        {
            return Results.NotFound();
        }
        return Results.Ok(ToSubmissionResponse(submission));
    }

    private static async Task<IResult> CreateSubmission(
        CreateFormSubmissionRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var template = await db.ControlledFormTemplates.AsNoTracking()
            .SingleOrDefaultAsync(
                x => x.Id == request.TemplateId && x.TenantId == actor.TenantId,
                cancellationToken);
        if (template is null) return Results.NotFound();

        using var schemaDocument = JsonDocument.Parse(template.SchemaJson);
        var applicableAssetTypeCodes = schemaDocument.RootElement.TryGetProperty(
            "applicableAssetTypeCodes",
            out var applicableTypes)
            ? applicableTypes.EnumerateArray()
                .Select(item => item.GetString()!)
                .ToHashSet(StringComparer.OrdinalIgnoreCase)
            : new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        var siteExists = await db.Sites.AsNoTracking().AnyAsync(
            x => x.Id == request.SiteId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (!siteExists) return Invalid("siteId", "The site does not exist or is inactive in this tenant.");

        string? selectedAssetTypeCode = null;
        if (request.AssetId.HasValue)
        {
            var selectedAsset = await db.Assets.AsNoTracking()
                .SingleOrDefaultAsync(
                    x => x.Id == request.AssetId.Value &&
                         x.TenantId == actor.TenantId &&
                         x.SiteId == request.SiteId &&
                         x.Status != AssetStatus.Retired,
                    cancellationToken);
            if (selectedAsset is null)
                return Invalid("assetId", "The asset must belong to the selected site and tenant.");

            selectedAssetTypeCode = await db.AssetTypes.AsNoTracking()
                .Where(x => x.Id == selectedAsset.AssetTypeId && x.TenantId == actor.TenantId)
                .Select(x => x.Code)
                .SingleOrDefaultAsync(cancellationToken);
            if (selectedAssetTypeCode is null)
                return Invalid("assetId", "The selected asset does not have a valid equipment type.");
        }

        if (applicableAssetTypeCodes.Count > 0)
        {
            if (selectedAssetTypeCode is null)
                return Invalid("assetId", "This inspection checklist requires an equipment asset of the configured type.");

            if (!applicableAssetTypeCodes.Contains(selectedAssetTypeCode))
            {
                return Invalid(
                    "assetId",
                    $"This checklist applies only to: {string.Join(", ", applicableAssetTypeCodes)}. " +
                    $"The selected equipment type is '{selectedAssetTypeCode}'.");
            }
        }

        WorkOrder? linkedWorkOrder = null;
        if (request.WorkOrderId.HasValue)
        {
            linkedWorkOrder = await db.WorkOrders.AsNoTracking().SingleOrDefaultAsync(
                x => x.Id == request.WorkOrderId.Value &&
                     x.TenantId == actor.TenantId &&
                     x.SiteId == request.SiteId,
                cancellationToken);
            if (linkedWorkOrder is null)
                return Invalid("workOrderId", "The work order must belong to the selected site and tenant.");
            if (linkedWorkOrder.AssignedToUserId != actor.UserId &&
                !await CanManageWorkOrdersAsync(db, actor, cancellationToken))
                return Results.NotFound();

            if (linkedWorkOrder.AssetId.HasValue &&
                linkedWorkOrder.AssetId != request.AssetId)
            {
                return Invalid(
                    "assetId",
                    "The selected equipment must match the equipment linked to the work order.");
            }
        }
        else if (!await CanManageWorkOrdersAsync(db, actor, cancellationToken))
        {
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["workOrderId"] = ["تکنسین باید فرم را به یک دستورکار ارجاع‌شده به خودش متصل کند."]
            });
        }

        if (!template.IsActive && linkedWorkOrder?.FormTemplateId != template.Id)
            return Invalid("templateId", "قالب غیرفعال فقط برای تکمیل دستورکاری مجاز است که همین نسخه فرم از ابتدا به آن متصل شده باشد.");

        if (!SpecificationSchemaValidator.TryValidateValues(
                schemaDocument.RootElement,
                request.Values,
                out var valuesError))
        {
            return Invalid("values", valuesError!);
        }

        var submission = new FormSubmission
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            TemplateId = template.Id,
            TemplateVersion = template.Version,
            TemplateCode = template.Code,
            TemplateTitle = template.Title,
            SiteId = request.SiteId,
            AssetId = request.AssetId,
            WorkOrderId = request.WorkOrderId,
            ValuesJson = request.Values.GetRawText(),
            SchemaSnapshotJson = template.SchemaJson,
            SubmittedAtUtc = DateTimeOffset.UtcNow,
            SubmittedByUserId = actor.UserId
        };

        db.FormSubmissions.Add(submission);
        AddAudit(db, actor, httpContext, "FormSubmission", submission.Id, "Submitted",
            new { submission.TemplateCode, submission.TemplateVersion, submission.SiteId, submission.AssetId, submission.WorkOrderId });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "The form submission could not be saved because a related record changed." });
        }

        return Results.Created($"/api/v1/forms/submissions/{submission.Id}", ToSubmissionResponse(submission));
    }

    private static Task<bool> CanReadAllWorkOrdersAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var readableRoles = new[]
        {
            TenantRoleCodes.TenantAdmin,
            TenantRoleCodes.AssetManager,
            TenantRoleCodes.AssetViewer,
            TenantRoleCodes.MaintenancePlanner
        };
        return (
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
            where membership.TenantId == actor.TenantId &&
                  membership.UserId == actor.UserId &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  managerRoles.Contains(role.RoleCode)
            select membership.Id).AnyAsync(cancellationToken);
    }

    private static IResult Invalid(string key, string message) =>
        Results.ValidationProblem(new Dictionary<string, string[]> { [key] = [message] });

    private static void AddAudit(
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        string entityType,
        Guid entityId,
        string action,
        object details)
    {
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = entityType,
            EntityId = entityId,
            Action = action,
            OccurredAtUtc = DateTimeOffset.UtcNow,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(details)
        });
    }

    private static FormTemplateResponse ToTemplateResponse(ControlledFormTemplate template)
    {
        using var document = JsonDocument.Parse(template.SchemaJson);
        return new FormTemplateResponse(
            template.Id, template.Code, template.Title, template.Category,
            template.Description, template.Version, template.IsActive,
            document.RootElement.Clone(), template.CreatedAtUtc);
    }

    private static FormSubmissionResponse ToSubmissionResponse(FormSubmission submission)
    {
        using var document = JsonDocument.Parse(submission.ValuesJson);
        using var schemaDocument = JsonDocument.Parse(submission.SchemaSnapshotJson);
        return new FormSubmissionResponse(
            submission.Id, submission.TemplateId, submission.TemplateCode,
            submission.TemplateTitle, submission.TemplateVersion, submission.SiteId,
            submission.AssetId, submission.WorkOrderId, schemaDocument.RootElement.Clone(),
            document.RootElement.Clone(), submission.SubmittedAtUtc, submission.SubmittedByUserId);
    }

    [GeneratedRegex("^[A-Za-z][A-Za-z0-9_-]{0,39}$", RegexOptions.CultureInvariant)]
    private static partial Regex CodeRegex();
}

public sealed record CreateFormTemplateRequest(
    string Code,
    string Title,
    string Category,
    string? Description,
    JsonElement Schema);

public sealed record CreateFormSubmissionRequest(
    Guid TemplateId,
    Guid SiteId,
    Guid? AssetId,
    Guid? WorkOrderId,
    JsonElement Values);

public sealed record FormTemplateResponse(
    Guid Id,
    string Code,
    string Title,
    string Category,
    string? Description,
    int Version,
    bool IsActive,
    JsonElement Schema,
    DateTimeOffset CreatedAtUtc);

public sealed record FormSubmissionResponse(
    Guid Id,
    Guid TemplateId,
    string TemplateCode,
    string TemplateTitle,
    int TemplateVersion,
    Guid SiteId,
    Guid? AssetId,
    Guid? WorkOrderId,
    JsonElement SchemaSnapshot,
    JsonElement Values,
    DateTimeOffset SubmittedAtUtc,
    Guid SubmittedByUserId);
