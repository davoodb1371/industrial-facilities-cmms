using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Assets;

public static class AssetFormTemplateEndpoints
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static IEndpointRouteBuilder MapAssetFormTemplateEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/assets/{assetId:guid}/forms").WithTags("AssetFormTemplates");
        group.MapGet("", ListForms).RequireAuthorization(AuthenticationPolicies.AssetRead);
        group.MapPost("", AttachForm).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        group.MapPut("/{formTemplateId:guid}", UpdateForm).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        group.MapDelete("/{formTemplateId:guid}", DetachForm).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        return endpoints;
    }

    private static async Task<IResult> ListForms(
        Guid assetId, FacilitiesDbContext db, RequestActor actor, CancellationToken cancellationToken)
    {
        var assetExists = await db.Assets.AsNoTracking().AnyAsync(
            item => item.Id == assetId && item.TenantId == actor.TenantId, cancellationToken);
        if (!assetExists) return Results.NotFound();

        var templateIds = await db.AssetFormTemplateLinks.AsNoTracking()
            .Where(link => link.TenantId == actor.TenantId && link.AssetId == assetId)
            .Select(link => link.FormTemplateId).ToListAsync(cancellationToken);
        if (templateIds.Count == 0) return Results.Ok(Array.Empty<AssetFormTemplateResponse>());

        var templates = await db.ControlledFormTemplates.AsNoTracking()
            .Where(template => template.TenantId == actor.TenantId &&
                               template.IsActive && templateIds.Contains(template.Id))
            .OrderBy(template => template.Category).ThenBy(template => template.Title)
            .ToListAsync(cancellationToken);
        return Results.Ok(templates.Select(ToResponse).ToArray());
    }

    private static async Task<IResult> AttachForm(
        Guid assetId, AttachAssetFormTemplateRequest request, FacilitiesDbContext db,
        RequestActor actor, HttpContext httpContext, CancellationToken cancellationToken)
    {
        var asset = await db.Assets.SingleOrDefaultAsync(
            item => item.Id == assetId && item.TenantId == actor.TenantId &&
                    item.Status != AssetStatus.Retired, cancellationToken);
        if (asset is null) return Results.NotFound();

        var source = await db.ControlledFormTemplates.SingleOrDefaultAsync(
            item => item.Id == request.FormTemplateId && item.TenantId == actor.TenantId && item.IsActive,
            cancellationToken);
        if (source is null) return Results.NotFound(new { error = "قالب فرم فعال در سازمان جاری پیدا نشد." });

        if (IsAssetFormCode(source.Code))
        {
            if (!IsAssetFormForAsset(asset.Id, source.Code))
                return Results.BadRequest(new { error = "قالب اختصاصی تجهیز دیگری را نمی‌توان به این تجهیز متصل کرد." });
            var alreadyLinked = await db.AssetFormTemplateLinks.AnyAsync(
                link => link.TenantId == actor.TenantId && link.AssetId == assetId &&
                        link.FormTemplateId == source.Id, cancellationToken);
            if (alreadyLinked) return Results.Conflict(new { error = "این قالب قبلاً به همین تجهیز متصل شده است." });
            db.AssetFormTemplateLinks.Add(CreateLink(asset, source.Id, actor));
            AddAudit(db, actor, httpContext, assetId, "FormTemplateReattached",
                new { formTemplateId = source.Id, source.Code });
            await db.SaveChangesAsync(cancellationToken);
            return Results.Ok(ToResponse(source));
        }

        // Copy selected reference templates per asset; never edit the shared library record.
        var assetCode = BuildAssetFormCode(asset.Id, source.Code);
        var existingCopy = await db.ControlledFormTemplates
            .Where(item => item.TenantId == actor.TenantId && item.Code == assetCode && item.IsActive)
            .OrderByDescending(item => item.Version)
            .FirstOrDefaultAsync(cancellationToken);
        if (existingCopy is not null)
        {
            var linked = await db.AssetFormTemplateLinks.AnyAsync(
                link => link.TenantId == actor.TenantId && link.AssetId == assetId &&
                        link.FormTemplateId == existingCopy.Id, cancellationToken);
            if (linked) return Results.Conflict(new { error = "این قالب قبلاً به همین تجهیز متصل شده است." });
            db.AssetFormTemplateLinks.Add(CreateLink(asset, existingCopy.Id, actor));
            AddAudit(db, actor, httpContext, assetId, "FormTemplateReattached",
                new { referenceTemplateId = source.Id, existingCopy.Id, existingCopy.Code });
            await db.SaveChangesAsync(cancellationToken);
            return Results.Ok(ToResponse(existingCopy));
        }

        var latestVersion = await db.ControlledFormTemplates
            .Where(item => item.TenantId == actor.TenantId && item.Code == assetCode)
            .Select(item => (int?)item.Version).MaxAsync(cancellationToken) ?? 0;
        var copy = new ControlledFormTemplate
        {
            Id = Guid.NewGuid(), TenantId = source.TenantId, Code = assetCode,
            Title = source.Title, Category = source.Category, Description = source.Description,
            Version = latestVersion + 1, SchemaJson = source.SchemaJson, IsActive = true,
            CreatedAtUtc = DateTimeOffset.UtcNow, CreatedByUserId = actor.UserId
        };
        db.ControlledFormTemplates.Add(copy);
        db.AssetFormTemplateLinks.Add(CreateLink(asset, copy.Id, actor));
        AddAudit(db, actor, httpContext, assetId, "FormTemplateAttached",
            new { referenceTemplateId = source.Id, referenceTemplateCode = source.Code,
                  referenceVersion = source.Version, formTemplateId = copy.Id, copy.Code, copy.Version });
        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "قالب برای این تجهیز هم‌زمان اضافه شده است؛ فهرست را تازه‌سازی کنید." });
        }
        return Results.Ok(ToResponse(copy));
    }

    private static async Task<IResult> UpdateForm(
        Guid assetId, Guid formTemplateId, UpdateAssetFormTemplateRequest request,
        FacilitiesDbContext db, RequestActor actor, HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (request.ExpectedVersion < 1)
            return Results.BadRequest(new { error = "نسخه مورد انتظار معتبر نیست." });
        if (string.IsNullOrWhiteSpace(request.Title) || request.Title.Trim().Length > 160)
            return Results.BadRequest(new { error = "عنوان قالب الزامی و حداکثر ۱۶۰ نویسه است." });
        if (string.IsNullOrWhiteSpace(request.Category) || request.Category.Trim().Length > 60)
            return Results.BadRequest(new { error = "دسته قالب الزامی و حداکثر ۶۰ نویسه است." });
        if (request.Description?.Length > 1000)
            return Results.BadRequest(new { error = "شرح قالب نباید بیشتر از ۱۰۰۰ نویسه باشد." });

        string? schemaError = null;
        if (!SpecificationSchemaValidator.TryValidateSchema(request.Schema, out schemaError))
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["schema"] = [schemaError ?? "ساختار قالب معتبر نیست."]
            });
        var fields = request.Schema.GetProperty("fields");
        if (fields.GetArrayLength() == 0)
            return Results.BadRequest(new { error = "قالب باید حداقل یک آیتم اجرایی داشته باشد." });

        var link = await db.AssetFormTemplateLinks.SingleOrDefaultAsync(
            item => item.TenantId == actor.TenantId && item.AssetId == assetId &&
                    item.FormTemplateId == formTemplateId, cancellationToken);
        if (link is null) return Results.NotFound();

        var current = await db.ControlledFormTemplates.SingleOrDefaultAsync(
            item => item.Id == formTemplateId && item.TenantId == actor.TenantId && item.IsActive,
            cancellationToken);
        if (current is null || !IsAssetFormForAsset(assetId, current.Code)) return Results.NotFound();
        if (current.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "قالب توسط کاربر دیگری تغییر کرده است؛ فهرست را تازه‌سازی کنید." });

        var hasOpenWorkOrder = await db.WorkOrders.AnyAsync(
            order => order.TenantId == actor.TenantId && order.AssetId == assetId &&
                     order.FormTemplateId == formTemplateId &&
                     order.Status != WorkOrderStatus.Completed &&
                     order.Status != WorkOrderStatus.Cancelled, cancellationToken);
        if (hasOpenWorkOrder)
            return Results.Conflict(new { error = "قالب به دستورکار باز یا در حال اجرا متصل است؛ ابتدا آن دستورکار را تعیین‌تکلیف کنید." });

        // Copy-on-write: completed work orders and historical submissions keep the original version.
        var next = new ControlledFormTemplate
        {
            Id = Guid.NewGuid(), TenantId = current.TenantId, Code = current.Code,
            Title = request.Title.Trim(), Category = request.Category.Trim(),
            Description = string.IsNullOrWhiteSpace(request.Description) ? null : request.Description.Trim(),
            Version = current.Version + 1, SchemaJson = request.Schema.GetRawText(), IsActive = true,
            CreatedAtUtc = DateTimeOffset.UtcNow, CreatedByUserId = actor.UserId
        };
        current.IsActive = false;
        db.ControlledFormTemplates.Add(next);
        link.FormTemplateId = next.Id;
        link.Version++;

        var plans = await db.PreventiveMaintenancePlans
            .Where(plan => plan.TenantId == actor.TenantId && plan.AssetId == assetId &&
                           plan.FormTemplateId == current.Id)
            .ToListAsync(cancellationToken);
        foreach (var plan in plans)
        {
            plan.FormTemplateId = next.Id;
            plan.UpdatedAtUtc = DateTimeOffset.UtcNow;
            plan.UpdatedByUserId = actor.UserId;
            plan.Version++;
        }
        AddAudit(db, actor, httpContext, assetId, "AssetFormTemplateUpdated",
            new { oldTemplateId = current.Id, newTemplateId = next.Id, next.Code,
                  next.Version, fieldCount = fields.GetArrayLength() });
        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException)
        {
            return Results.Conflict(new { error = "قالب هم‌زمان توسط کاربر دیگری تغییر کرده است؛ فهرست را تازه‌سازی کنید." });
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "ذخیره نسخه جدید قالب انجام نشد؛ فهرست را تازه‌سازی کنید." });
        }
        return Results.Ok(ToResponse(next));
    }

    private static async Task<IResult> DetachForm(
        Guid assetId, Guid formTemplateId, FacilitiesDbContext db, RequestActor actor,
        HttpContext httpContext, CancellationToken cancellationToken)
    {
        var link = await db.AssetFormTemplateLinks.SingleOrDefaultAsync(
            item => item.TenantId == actor.TenantId && item.AssetId == assetId &&
                    item.FormTemplateId == formTemplateId, cancellationToken);
        if (link is null) return Results.NotFound();

        var usedByPlan = await db.PreventiveMaintenancePlans.AnyAsync(
            plan => plan.TenantId == actor.TenantId && plan.AssetId == assetId &&
                    plan.FormTemplateId == formTemplateId && plan.IsActive, cancellationToken);
        if (usedByPlan)
            return Results.Conflict(new { error = "این قالب به برنامه نگهداری فعال متصل است؛ ابتدا اتصال آن را از برنامه اصلاح کنید." });

        var hasOpenWorkOrder = await db.WorkOrders.AnyAsync(
            order => order.TenantId == actor.TenantId && order.AssetId == assetId &&
                     order.FormTemplateId == formTemplateId &&
                     order.Status != WorkOrderStatus.Completed &&
                     order.Status != WorkOrderStatus.Cancelled, cancellationToken);
        if (hasOpenWorkOrder)
            return Results.Conflict(new { error = "قالب به دستورکار باز متصل است و فعلاً قابل جداسازی نیست." });

        db.AssetFormTemplateLinks.Remove(link);
        AddAudit(db, actor, httpContext, assetId, "FormTemplateDetached", new { formTemplateId });
        await db.SaveChangesAsync(cancellationToken);
        return Results.NoContent();
    }

    private static AssetFormTemplateLink CreateLink(Asset asset, Guid templateId, RequestActor actor) =>
        new()
        {
            Id = Guid.NewGuid(), TenantId = actor.TenantId, SiteId = asset.SiteId,
            AssetId = asset.Id, FormTemplateId = templateId,
            CreatedAtUtc = DateTimeOffset.UtcNow, CreatedByUserId = actor.UserId, Version = 1
        };

    private static bool IsAssetFormCode(string? code) =>
        code is { Length: > 12 } && code[0] == 'A' && code[11] == '-' &&
        code.AsSpan(1, 10).ToString().All(char.IsAsciiHexDigit);

    private static bool IsAssetFormForAsset(Guid assetId, string code)
    {
        var prefix = "A" + assetId.ToString("N")[..10].ToUpperInvariant() + "-";
        return code.StartsWith(prefix, StringComparison.OrdinalIgnoreCase);
    }

    private static string BuildAssetFormCode(Guid assetId, string referenceFormCode)
    {
        var token = assetId.ToString("N")[..10].ToUpperInvariant();
        var suffix = referenceFormCode.Trim().ToUpperInvariant();
        if (suffix.Length > 28) suffix = suffix[..28];
        return "A" + token + "-" + suffix;
    }

    private static AssetFormTemplateResponse ToResponse(ControlledFormTemplate template)
    {
        using var document = JsonDocument.Parse(template.SchemaJson);
        return new AssetFormTemplateResponse(template.Id, template.Code, template.Title,
            template.Category, template.Description, template.Version, document.RootElement.Clone());
    }

    private static void AddAudit(
        FacilitiesDbContext db, RequestActor actor, HttpContext httpContext,
        Guid assetId, string action, object details)
    {
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(), TenantId = actor.TenantId, ActorUserId = actor.UserId,
            EntityType = "AssetFormTemplate", EntityId = assetId, Action = action,
            OccurredAtUtc = DateTimeOffset.UtcNow, CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(details, JsonOptions)
        });
    }
}
