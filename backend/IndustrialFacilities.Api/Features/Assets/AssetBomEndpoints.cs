using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;
using Microsoft.AspNetCore.Mvc;

namespace IndustrialFacilities.Api.Features.Assets;

public static class AssetBomEndpoints
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static IEndpointRouteBuilder MapAssetBomEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/assets/{assetId:guid}/bom")
            .WithTags("AssetBillOfMaterials");

        group.MapGet("", ListItems).RequireAuthorization(AuthenticationPolicies.AssetRead);
        group.MapPost("", CreateItem).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        group.MapPut("/{itemId:guid}", UpdateItem).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        group.MapDelete("/{itemId:guid}", DeleteItem).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        return endpoints;
    }

    private static async Task<IResult> ListItems(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var assetExists = await db.Assets.AsNoTracking().AnyAsync(
            item => item.Id == assetId && item.TenantId == actor.TenantId,
            cancellationToken);
        if (!assetExists) return Results.NotFound();

        var items = await db.AssetBomItems.AsNoTracking()
            .Where(item => item.TenantId == actor.TenantId && item.AssetId == assetId)
            .OrderBy(item => item.ItemCode)
            .ToListAsync(cancellationToken);
        return Results.Ok(items.Select(ToResponse).ToArray());
    }

    private static async Task<IResult> CreateItem(
        Guid assetId,
        CreateAssetBomItemRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var validation = Validate(
            request.ItemCode, request.Name, request.Quantity, request.Unit,
            request.Manufacturer, request.ManufacturerPartNumber, request.Notes);
        if (validation is not null) return validation;

        var asset = await db.Assets.SingleOrDefaultAsync(
            item => item.Id == assetId && item.TenantId == actor.TenantId,
            cancellationToken);
        if (asset is null) return Results.NotFound();

        var itemCode = request.ItemCode.Trim().ToUpperInvariant();
        var duplicate = await db.AssetBomItems.AnyAsync(
            item => item.TenantId == actor.TenantId &&
                    item.AssetId == assetId &&
                    item.ItemCode == itemCode,
            cancellationToken);
        if (duplicate)
            return Results.Conflict(new { error = "کد این قطعه قبلاً در BOM همین تجهیز ثبت شده است." });

        var now = DateTimeOffset.UtcNow;
        var item = new AssetBomItem
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = asset.SiteId,
            AssetId = asset.Id,
            ItemCode = itemCode,
            Name = request.Name.Trim(),
            Manufacturer = Normalize(request.Manufacturer),
            ManufacturerPartNumber = Normalize(request.ManufacturerPartNumber),
            Quantity = request.Quantity,
            Unit = request.Unit.Trim(),
            IsCriticalSpare = request.IsCriticalSpare,
            Notes = Normalize(request.Notes),
            UsageLocation = Normalize(request.UsageLocation),
            Importance = Normalize(request.Importance) ?? "ReviewRequired",
            ReplacementIntervalValue = request.ReplacementIntervalValue,
            ReplacementIntervalUnit = Normalize(request.ReplacementIntervalUnit),
            ReplacementCondition = Normalize(request.ReplacementCondition),
            InventoryItemCode = Normalize(request.InventoryItemCode),
            VerificationStatus = Normalize(request.VerificationStatus) ?? "NeedsReview",
            EvidenceSource = Normalize(request.EvidenceSource),
            CreatedAtUtc = now,
            CreatedByUserId = actor.UserId,
            UpdatedAtUtc = now,
            UpdatedByUserId = actor.UserId,
            Version = 1
        };
        db.AssetBomItems.Add(item);
        AddAudit(db, actor, httpContext, assetId, "BomItemCreated",
            new { item.Id, item.ItemCode, item.Name, item.Quantity, item.Unit });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "ثبت قطعه با تعارض داده مواجه شد؛ فهرست را تازه‌سازی کنید." });
        }

        return Results.Created($"/api/v1/assets/{assetId}/bom/{item.Id}", ToResponse(item));
    }

    private static async Task<IResult> UpdateItem(
        Guid assetId,
        Guid itemId,
        UpdateAssetBomItemRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (request.ExpectedVersion < 1)
            return Results.BadRequest(new { error = "نسخه مورد انتظار معتبر نیست." });

        var validation = Validate(
            "BOM-ITEM", request.Name, request.Quantity, request.Unit,
            request.Manufacturer, request.ManufacturerPartNumber, request.Notes);
        if (validation is not null) return validation;

        var item = await db.AssetBomItems.SingleOrDefaultAsync(
            value => value.Id == itemId &&
                     value.AssetId == assetId &&
                     value.TenantId == actor.TenantId,
            cancellationToken);
        if (item is null) return Results.NotFound();
        if (item.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "این قلم BOM توسط کاربر دیگری تغییر کرده است؛ فهرست را تازه‌سازی کنید." });

        item.Name = request.Name.Trim();
        item.Manufacturer = Normalize(request.Manufacturer);
        item.ManufacturerPartNumber = Normalize(request.ManufacturerPartNumber);
        item.Quantity = request.Quantity;
        item.Unit = request.Unit.Trim();
        item.IsCriticalSpare = request.IsCriticalSpare;
        item.Notes = Normalize(request.Notes);
        item.UsageLocation = Normalize(request.UsageLocation) ?? item.UsageLocation;
        item.Importance = Normalize(request.Importance) ?? item.Importance;
        item.ReplacementIntervalValue = request.ReplacementIntervalValue ?? item.ReplacementIntervalValue;
        item.ReplacementIntervalUnit = Normalize(request.ReplacementIntervalUnit) ?? item.ReplacementIntervalUnit;
        item.ReplacementCondition = Normalize(request.ReplacementCondition) ?? item.ReplacementCondition;
        item.InventoryItemCode = Normalize(request.InventoryItemCode) ?? item.InventoryItemCode;
        item.VerificationStatus = Normalize(request.VerificationStatus) ?? item.VerificationStatus;
        item.EvidenceSource = Normalize(request.EvidenceSource) ?? item.EvidenceSource;
        item.UpdatedAtUtc = DateTimeOffset.UtcNow;
        item.UpdatedByUserId = actor.UserId;
        item.Version++;

        AddAudit(db, actor, httpContext, assetId, "BomItemUpdated",
            new { item.Id, item.ItemCode, item.Name, item.Quantity, item.Unit, item.Version });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "به‌روزرسانی قلم BOM انجام نشد؛ فهرست را تازه‌سازی کنید." });
        }

        return Results.Ok(ToResponse(item));
    }

    private static async Task<IResult> DeleteItem(
        Guid assetId,
        Guid itemId,
        [FromBody] DeleteAssetBomItemRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var item = await db.AssetBomItems.SingleOrDefaultAsync(
            value => value.Id == itemId &&
                     value.AssetId == assetId &&
                     value.TenantId == actor.TenantId,
            cancellationToken);
        if (item is null) return Results.NotFound();
        if (request.ExpectedVersion < 1 || item.Version != request.ExpectedVersion)
            return Results.Conflict(new { error = "نسخه قلم BOM تغییر کرده است؛ فهرست را تازه‌سازی کنید." });

        db.AssetBomItems.Remove(item);
        AddAudit(db, actor, httpContext, assetId, "BomItemDeleted",
            new { item.Id, item.ItemCode, item.Name });
        await db.SaveChangesAsync(cancellationToken);
        return Results.NoContent();
    }

    private static IResult? Validate(
        string itemCode,
        string name,
        decimal? quantity,
        string unit,
        string? manufacturer,
        string? manufacturerPartNumber,
        string? notes)
    {
        if (string.IsNullOrWhiteSpace(itemCode) || itemCode.Trim().Length > 60)
            return Results.BadRequest(new { error = "کد قطعه الزامی و حداکثر ۶۰ نویسه است." });
        if (string.IsNullOrWhiteSpace(name) || name.Trim().Length > 180)
            return Results.BadRequest(new { error = "نام قطعه الزامی و حداکثر ۱۸۰ نویسه است." });
        if (quantity is not null && (quantity <= 0 || quantity > 1000000000m))
            return Results.BadRequest(new { error = "مقدار نصب‌شده، در صورت ثبت، باید بزرگ‌تر از صفر باشد." });
        if (string.IsNullOrWhiteSpace(unit) || unit.Trim().Length > 24)
            return Results.BadRequest(new { error = "واحد مصرف الزامی و حداکثر ۲۴ نویسه است." });
        if (manufacturer?.Length > 160 || manufacturerPartNumber?.Length > 100 || notes?.Length > 1000)
            return Results.BadRequest(new { error = "طول یکی از فیلدهای اختیاری بیش از حد مجاز است." });
        return null;
    }

    private static string? Normalize(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    private static AssetBomItemResponse ToResponse(AssetBomItem item) =>
        new(item.Id, item.AssetId, item.ItemCode, item.Name, item.Manufacturer,
            item.ManufacturerPartNumber, item.Quantity, item.Unit,
            item.IsCriticalSpare, item.Notes, item.Version,
            item.UsageLocation, item.Importance, item.ReplacementIntervalValue,
            item.ReplacementIntervalUnit, item.ReplacementCondition,
            item.InventoryItemCode, item.VerificationStatus, item.EvidenceSource);

    private static void AddAudit(
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        Guid assetId,
        string action,
        object details)
    {
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "AssetBom",
            EntityId = assetId,
            Action = action,
            OccurredAtUtc = DateTimeOffset.UtcNow,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(details, JsonOptions)
        });
    }
}
