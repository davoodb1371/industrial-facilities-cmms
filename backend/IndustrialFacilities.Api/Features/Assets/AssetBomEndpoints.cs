using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Assets;

public static class AssetBomEndpoints
{
    public static IEndpointRouteBuilder MapAssetBomEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/assets/{assetId:guid}/bom", ListItems)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("ListAssetBillOfMaterial");
        endpoints.MapPost("/api/v1/assets/{assetId:guid}/bom", CreateItem)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite)
            .WithName("CreateAssetBillOfMaterialItem");
        endpoints.MapPut("/api/v1/assets/{assetId:guid}/bom/{itemId:guid}", UpdateItem)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite)
            .WithName("UpdateAssetBillOfMaterialItem");
        endpoints.MapDelete("/api/v1/assets/{assetId:guid}/bom/{itemId:guid}", DeleteItem)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite)
            .WithName("DeleteAssetBillOfMaterialItem");
        return endpoints;
    }

    private static async Task<IResult> ListItems(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var assetExists = await db.Assets.AnyAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId, cancellationToken);
        if (!assetExists) return Results.NotFound();

        var items = await db.AssetBillOfMaterialItems.AsNoTracking()
            .Where(x => x.AssetId == assetId && x.TenantId == actor.TenantId)
            .OrderBy(x => x.SortOrder)
            .ThenBy(x => x.PartNumber)
            .Select(x => new AssetBomItemResponse(
                x.Id, x.AssetId, x.ParentItemId, x.LinkedAssetId, x.ReferenceSourceCode, x.PartNumber, x.Name,
                x.Description, x.Quantity, x.Unit, x.Manufacturer, x.Model, x.Revision,
                x.ReferenceDocument, x.IsCritical, x.IsConsumable, x.SortOrder,
                x.Version, x.CreatedAtUtc, x.UpdatedAtUtc, x.ManufacturerPartNumber,
                x.UsageLocation, x.Importance, x.ReplacementIntervalValue, x.ReplacementIntervalUnit,
                x.ReplacementCondition, x.InventoryItemCode, x.VerificationStatus, x.EvidenceSource))
            .ToListAsync(cancellationToken);
        return Results.Ok(items);
    }

    private static async Task<IResult> CreateItem(
        Guid assetId,
        SaveAssetBomItemRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId && x.Status.ToString() != "Retired",
            cancellationToken);
        if (asset is null) return Results.NotFound();

        var validation = ValidateRequest(request);
        if (validation is not null) return Results.BadRequest(new { error = validation });
        if (!await IsValidParentAsync(db, actor.TenantId, assetId, request.ParentItemId, null, cancellationToken))
            return Results.BadRequest(new { error = "زیرمجموعه والد در BOM همین تجهیز پیدا نشد یا ساختار دوری ایجاد می‌کند." });
        if (!await IsValidLinkedAssetAsync(db, actor.TenantId, asset.SiteId, assetId, request.LinkedAssetId, cancellationToken))
            return Results.BadRequest(new { error = "تجهیز پیوندشده باید تجهیز دیگری در همان سایت و سازمان باشد." });

        var now = DateTimeOffset.UtcNow;
        var item = new AssetBillOfMaterialItem
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = asset.SiteId,
            AssetId = assetId,
            ParentItemId = request.ParentItemId,
            LinkedAssetId = request.LinkedAssetId,
            PartNumber = request.PartNumber.Trim(),
            Name = request.Name.Trim(),
            Description = Normalize(request.Description),
            Quantity = request.Quantity,
            Unit = request.Unit.Trim(),
            Manufacturer = Normalize(request.Manufacturer),
            Model = Normalize(request.Model),
            Revision = Normalize(request.Revision),
            ReferenceDocument = Normalize(request.ReferenceDocument),
            ManufacturerPartNumber = Normalize(request.ManufacturerPartNumber),
            UsageLocation = Normalize(request.UsageLocation),
            Importance = Normalize(request.Importance) ?? "ReviewRequired",
            ReplacementIntervalValue = request.ReplacementIntervalValue,
            ReplacementIntervalUnit = Normalize(request.ReplacementIntervalUnit),
            ReplacementCondition = Normalize(request.ReplacementCondition),
            InventoryItemCode = Normalize(request.InventoryItemCode),
            VerificationStatus = Normalize(request.VerificationStatus) ?? "Verified",
            EvidenceSource = Normalize(request.EvidenceSource),
            IsCritical = request.IsCritical,
            IsConsumable = request.IsConsumable,
            SortOrder = request.SortOrder,
            CreatedAtUtc = now,
            CreatedByUserId = actor.UserId,
            UpdatedAtUtc = now,
            UpdatedByUserId = actor.UserId,
            Version = 1
        };
        db.AssetBillOfMaterialItems.Add(item);
        db.AuditEvents.Add(CreateAudit(actor, httpContext, item, "Created"));
        await db.SaveChangesAsync(cancellationToken);
        return Results.Created($"/api/v1/assets/{assetId}/bom/{item.Id}", ToResponse(item));
    }

    private static async Task<IResult> UpdateItem(
        Guid assetId,
        Guid itemId,
        SaveAssetBomItemRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var item = await db.AssetBillOfMaterialItems.SingleOrDefaultAsync(
            x => x.Id == itemId && x.AssetId == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (item is null) return Results.NotFound();
        if (request.ExpectedVersion != item.Version)
            return Results.Conflict(new { error = "نسخه BOM تغییر کرده است؛ فهرست را تازه‌سازی کنید." });

        var validation = ValidateRequest(request);
        if (validation is not null) return Results.BadRequest(new { error = validation });
        if (!await IsValidParentAsync(db, actor.TenantId, assetId, request.ParentItemId, itemId, cancellationToken))
            return Results.BadRequest(new { error = "والد انتخاب‌شده نامعتبر است یا باعث ایجاد چرخه در BOM می‌شود." });
        if (!await IsValidLinkedAssetAsync(db, actor.TenantId, item.SiteId, assetId, request.LinkedAssetId, cancellationToken))
            return Results.BadRequest(new { error = "تجهیز پیوندشده باید تجهیز دیگری در همان سایت و سازمان باشد." });

        item.ParentItemId = request.ParentItemId;
        item.LinkedAssetId = request.LinkedAssetId;
        item.PartNumber = request.PartNumber.Trim();
        item.Name = request.Name.Trim();
        item.Description = Normalize(request.Description);
        if (request.Quantity.HasValue) item.Quantity = request.Quantity;
        item.Unit = request.Unit.Trim();
        item.Manufacturer = Normalize(request.Manufacturer);
        item.Model = Normalize(request.Model);
        item.Revision = Normalize(request.Revision);
        item.ReferenceDocument = Normalize(request.ReferenceDocument);
        if (request.ManufacturerPartNumber is not null) item.ManufacturerPartNumber = Normalize(request.ManufacturerPartNumber);
        if (request.UsageLocation is not null) item.UsageLocation = Normalize(request.UsageLocation);
        if (request.Importance is not null) item.Importance = request.Importance.Trim();
        if (request.ReplacementIntervalValue.HasValue) item.ReplacementIntervalValue = request.ReplacementIntervalValue;
        if (request.ReplacementIntervalUnit is not null) item.ReplacementIntervalUnit = Normalize(request.ReplacementIntervalUnit);
        if (request.ReplacementCondition is not null) item.ReplacementCondition = Normalize(request.ReplacementCondition);
        if (request.InventoryItemCode is not null) item.InventoryItemCode = Normalize(request.InventoryItemCode);
        if (request.VerificationStatus is not null) item.VerificationStatus = request.VerificationStatus.Trim();
        if (request.EvidenceSource is not null) item.EvidenceSource = Normalize(request.EvidenceSource);
        item.IsCritical = request.IsCritical;
        item.IsConsumable = request.IsConsumable;
        item.SortOrder = request.SortOrder;
        item.UpdatedAtUtc = DateTimeOffset.UtcNow;
        item.UpdatedByUserId = actor.UserId;
        item.Version++;

        db.AuditEvents.Add(CreateAudit(actor, httpContext, item, "Updated"));
        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException)
        {
            return Results.Conflict(new { error = "BOM هم‌زمان تغییر کرده است؛ فهرست را تازه‌سازی کنید." });
        }
        return Results.Ok(ToResponse(item));
    }

    private static async Task<IResult> DeleteItem(
        Guid assetId,
        Guid itemId,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var item = await db.AssetBillOfMaterialItems.SingleOrDefaultAsync(
            x => x.Id == itemId && x.AssetId == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (item is null) return Results.NotFound();
        if (await db.AssetBillOfMaterialItems.AnyAsync(
                x => x.ParentItemId == itemId && x.AssetId == assetId && x.TenantId == actor.TenantId,
                cancellationToken))
            return Results.Conflict(new { error = "ابتدا زیرمجموعه‌های این قلم را جابه‌جا یا حذف کنید." });

        db.AssetBillOfMaterialItems.Remove(item);
        db.AuditEvents.Add(CreateAudit(actor, httpContext, item, "Deleted"));
        await db.SaveChangesAsync(cancellationToken);
        return Results.NoContent();
    }

    private static string? ValidateRequest(SaveAssetBomItemRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.PartNumber) || request.PartNumber.Trim().Length > 80)
            return "شماره فنی الزامی و حداکثر ۸۰ نویسه است.";
        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 180)
            return "نام قطعه الزامی و حداکثر ۱۸۰ نویسه است.";
        if (request.Quantity.HasValue &&
            (request.Quantity <= 0 || request.Quantity > 1_000_000_000m))
            return "مقدار باید عددی بزرگ‌تر از صفر باشد.";
        if (string.IsNullOrWhiteSpace(request.Unit) || request.Unit.Trim().Length > 24)
            return "واحد اندازه‌گیری الزامی و حداکثر ۲۴ نویسه است.";
        if (request.SortOrder < 0)
            return "ترتیب نمایش نمی‌تواند منفی باشد.";
        return null;
    }

    private static async Task<bool> IsValidParentAsync(
        FacilitiesDbContext db,
        Guid tenantId,
        Guid assetId,
        Guid? parentItemId,
        Guid? currentItemId,
        CancellationToken cancellationToken)
    {
        if (!parentItemId.HasValue) return true;
        var items = await db.AssetBillOfMaterialItems.AsNoTracking()
            .Where(x => x.AssetId == assetId && x.TenantId == tenantId)
            .Select(x => new { x.Id, x.ParentItemId })
            .ToListAsync(cancellationToken);
        var byId = items.ToDictionary(x => x.Id);
        if (!byId.ContainsKey(parentItemId.Value)) return false;
        var visited = new HashSet<Guid>();
        var next = parentItemId;
        while (next.HasValue)
        {
            if (next == currentItemId) return false;
            if (!visited.Add(next.Value)) return false;
            if (!byId.TryGetValue(next.Value, out var current)) break;
            next = current.ParentItemId;
        }
        return true;
    }

    private static Task<bool> IsValidLinkedAssetAsync(
        FacilitiesDbContext db,
        Guid tenantId,
        Guid siteId,
        Guid ownerAssetId,
        Guid? linkedAssetId,
        CancellationToken cancellationToken) =>
        !linkedAssetId.HasValue
            ? Task.FromResult(true)
            : db.Assets.AnyAsync(x =>
                x.Id == linkedAssetId.Value &&
                x.Id != ownerAssetId &&
                x.TenantId == tenantId &&
                x.SiteId == siteId &&
                x.Status.ToString() != "Retired", cancellationToken);

    private static string? Normalize(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    private static AuditEvent CreateAudit(
        RequestActor actor,
        HttpContext context,
        AssetBillOfMaterialItem item,
        string action) => new()
    {
        Id = Guid.NewGuid(),
        TenantId = actor.TenantId,
        ActorUserId = actor.UserId,
        EntityType = "AssetBillOfMaterialItem",
        EntityId = item.Id,
        Action = action,
        OccurredAtUtc = DateTimeOffset.UtcNow,
        CorrelationId = context.TraceIdentifier,
        DetailsJson = System.Text.Json.JsonSerializer.Serialize(new
        {
            item.AssetId, item.PartNumber, item.Name, item.Quantity, item.Unit
        })
    };

    private static AssetBomItemResponse ToResponse(AssetBillOfMaterialItem item) => new(
        item.Id, item.AssetId, item.ParentItemId, item.LinkedAssetId, item.ReferenceSourceCode, item.PartNumber, item.Name,
        item.Description, item.Quantity, item.Unit, item.Manufacturer, item.Model, item.Revision,
        item.ReferenceDocument, item.IsCritical, item.IsConsumable, item.SortOrder,
        item.Version, item.CreatedAtUtc, item.UpdatedAtUtc, item.ManufacturerPartNumber,
        item.UsageLocation, item.Importance, item.ReplacementIntervalValue, item.ReplacementIntervalUnit,
        item.ReplacementCondition, item.InventoryItemCode, item.VerificationStatus, item.EvidenceSource);
}

public sealed record SaveAssetBomItemRequest(
    Guid? ParentItemId,
    Guid? LinkedAssetId,
    string PartNumber,
    string Name,
    string? Description,
    decimal? Quantity,
    string Unit,
    string? Manufacturer,
    string? Model,
    string? Revision,
    string? ReferenceDocument,
    bool IsCritical,
    bool IsConsumable,
    int SortOrder,
    int ExpectedVersion = 0,
    string? ManufacturerPartNumber = null,
    string? UsageLocation = null,
    string? Importance = null,
    int? ReplacementIntervalValue = null,
    string? ReplacementIntervalUnit = null,
    string? ReplacementCondition = null,
    string? InventoryItemCode = null,
    string? VerificationStatus = null,
    string? EvidenceSource = null);

public sealed record AssetBomItemResponse(
    Guid Id,
    Guid AssetId,
    Guid? ParentItemId,
    Guid? LinkedAssetId,
    string? ReferenceSourceCode,
    string PartNumber,
    string Name,
    string? Description,
    decimal? Quantity,
    string Unit,
    string? Manufacturer,
    string? Model,
    string? Revision,
    string? ReferenceDocument,
    bool IsCritical,
    bool IsConsumable,
    int SortOrder,
    int Version,
    DateTimeOffset CreatedAtUtc,
    DateTimeOffset UpdatedAtUtc,
    string? ManufacturerPartNumber = null,
    string? UsageLocation = null,
    string Importance = "ReviewRequired",
    int? ReplacementIntervalValue = null,
    string? ReplacementIntervalUnit = null,
    string? ReplacementCondition = null,
    string? InventoryItemCode = null,
    string VerificationStatus = "Verified",
    string? EvidenceSource = null);
