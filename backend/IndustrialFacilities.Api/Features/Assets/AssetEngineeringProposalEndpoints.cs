using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Assets;

public static class AssetEngineeringProposalEndpoints
{
    private static readonly JsonSerializerOptions AuditOptions = new(JsonSerializerDefaults.Web);

    private static readonly Subassembly[] Children =
    [
        new("AIR-END", "AE", "AIR", "سامانه هوای فشرده", "COMPRESSOR-AIR-END", "واحد هواساز", "Air End",
            "مرز مجموعه با نقشه و پلاک تجهیز تطبیق داده شود."),
        new("ELECTRIC-MOTOR", "MTR", "ROT", "تجهیزات دوار و انتقال قدرت", "ELECTRIC-MOTOR", "الکتروموتور", "Electric Motor",
            "وجود موتور مستقل و نوع کوپلینگ تأیید شود."),
        new("COOLING-SYSTEM", "CLG", "AIR", "سامانه هوای فشرده", "COMPRESSOR-COOLING-SYSTEM", "سیستم خنک‌کاری", "Oil / Air Cooler",
            "آرایش خنک‌کاری و مستقل یا یکپارچه بودن آن تأیید شود."),
        new("SEPARATOR-VESSEL", "SEP", "FLU", "سیالات و تجهیزات تحت فشار", "COMPRESSOR-SEPARATOR-VESSEL", "مخزن سپراتور", "Separator Vessel",
            "مرز تجهیز مستقل با نقشه و پلاک مخزن تأیید شود."),
        new("CONTROL-PANEL", "CTL", "ELEC", "برق و توزیع انرژی", "COMPRESSOR-CONTROL-PANEL", "تابلو برق و کنترل", "Control Panel",
            "استقلال تابلو از پکیج با آرایش واقعی تأیید شود.")
    ];

    private static readonly BomPart[] Parts =
    [
        new("AIR-FILTER-INLET", "فیلتر هوای ورودی", "Inlet Air Filter", "عدد", "مسیر ورودی هوا؛ محل دقیق بررسی شود.", true),
        new("OIL-FILTER", "فیلتر روغن", "Oil Filter", "عدد", "مدار روغن؛ تعداد واقعی تأیید شود.", true),
        new("SEPARATOR-ELEMENT", "المنت سپراتور", "Separator Element", "عدد", "سازگاری با مخزن و مدل تأیید شود.", true),
        new("COMPRESSOR-OIL", "روغن کمپرسور", "Compressor Oil", "لیتر", "گرید و ظرفیت فقط از OEM تکمیل شود.", true),
        new("SEAL-KIT", "کیت آب‌بندی", "Seal Kit", "ست", "محل مصرف و ابعاد وابسته به مدل است.", false),
        new("BEARING-KIT", "کیت یاتاقان", "Bearing Kit", "ست", "محل مصرف و شماره فنی وابسته به مدل است.", false)
    ];

    public static IEndpointRouteBuilder MapAssetEngineeringProposalEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/assets/{assetId:guid}/engineering-proposal")
            .WithTags("AssetEngineeringProposal");
        group.MapGet("", GetProposal)
            .RequireAuthorization(AuthenticationPolicies.AssetRead);
        group.MapPost("/apply", Apply)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite);
        return endpoints;
    }

    private static async Task<IResult> GetProposal(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == assetId && x.TenantId == actor.TenantId, cancellationToken);
        if (asset is null) return Results.NotFound();

        var type = await db.AssetTypes.AsNoTracking()
            .SingleAsync(x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId, cancellationToken);
        var family = await db.AssetFamilies.AsNoTracking()
            .SingleAsync(x => x.Id == type.AssetFamilyId && x.TenantId == actor.TenantId, cancellationToken);
        if (!IsScrewCompressor(family.Code, type.Code))
        {
            return Results.Ok(new
            {
                supported = false,
                parentAssetId = asset.Id,
                parentVersion = asset.Version,
                message = "برای این نوع تجهیز هنوز الگوی ساختار و BOM مهندسی تعریف نشده است."
            });
        }

        var existing = await db.AssetBillOfMaterialItems.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.AssetId == asset.Id)
            .Select(x => new { x.PartNumber, x.ReferenceSourceCode })
            .ToListAsync(cancellationToken);

        return Results.Ok(new
        {
            supported = true,
            parentAssetId = asset.Id,
            parentCode = asset.Code,
            parentVersion = asset.Version,
            templateCode = "AIR-SCREW-COMPRESSOR-GENERIC-V1",
            source = "DABERIA generic curated template",
            manufacturer = asset.Manufacturer,
            model = asset.Model,
            oemMatched = false,
            warnings = new[]
            {
                "الگو عمومی است و با کاتالوگ OEM سازنده/مدل تطبیق نشده است.",
                "زیرتجهیز فقط پس از تأیید نصب واقعی ثبت می‌شود.",
                "شماره فنی OEM، مقدار نصب‌شده و دوره تعویض نامعلوم حدس زده نمی‌شود."
            },
            subassemblies = Children.Select(x => new
            {
                key = x.Key,
                codeSuffix = x.CodeSuffix,
                familyCode = x.FamilyCode,
                familyName = x.FamilyName,
                assetTypeCode = x.AssetTypeCode,
                name = x.Name,
                englishName = x.EnglishName,
                reviewNote = x.ReviewNote,
                requiresInstalledConfirmation = true,
                maintenancePackageAvailable = x.Key == "ELECTRIC-MOTOR"
            }),
            bomItems = Parts.Select(x => new
            {
                key = x.Key,
                itemCode = "DAB-" + x.Key,
                name = x.Name,
                englishName = x.EnglishName,
                unit = x.Unit,
                usageLocation = x.UsageLocation,
                installedQuantity = (decimal?)null,
                manufacturer = (string?)null,
                manufacturerPartNumber = (string?)null,
                importance = "ReviewRequired",
                replacementIntervalValue = (int?)null,
                replacementIntervalUnit = (string?)null,
                replacementCondition = "طبق دستورالعمل OEM همین سازنده/مدل یا وضعیت واقعی قطعه؛ پیش از تعیین دوره PM تأیید شود.",
                inventoryItemCode = (string?)null,
                alreadyRegistered = existing.Any(y =>
                    string.Equals(y.PartNumber, "DAB-" + x.Key, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(y.ReferenceSourceCode, ReferenceSourceCode(x.Key), StringComparison.OrdinalIgnoreCase)),
                verificationStatus = "NeedsReview"
            })
        });
    }

    private static async Task<IResult> Apply(
        Guid assetId,
        ApplyAssetEngineeringProposalRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (request.ExpectedParentVersion < 1)
            return Results.BadRequest(new { error = "نسخه تجهیز اصلی معتبر نیست." });

        var childKeys = (request.ConfirmedSubassemblyKeys ?? [])
            .Where(x => !string.IsNullOrWhiteSpace(x))
            .Select(x => x.Trim().ToUpperInvariant())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var bomKeys = (request.BomItemCodes ?? [])
            .Where(x => !string.IsNullOrWhiteSpace(x))
            .Select(x => x.Trim().ToUpperInvariant())
            .Distinct(StringComparer.Ordinal)
            .ToArray();

        if (childKeys.Length == 0 && bomKeys.Length == 0)
            return Results.BadRequest(new { error = "حداقل یک زیرتجهیز یا قلم BOM انتخاب شود." });
        if (childKeys.Any(key => Children.All(x => x.Key != key)) ||
            bomKeys.Any(key => Parts.All(x => x.Key != key)))
            return Results.BadRequest(new { error = "کلید انتخاب‌شده در الگوی معتبر دابریا وجود ندارد." });

        var parent = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId, cancellationToken);
        if (parent is null) return Results.NotFound();
        if (parent.Version != request.ExpectedParentVersion)
            return Results.Conflict(new { error = "شناسنامه تجهیز تغییر کرده است؛ پیشنهاد را تازه کنید." });
        if (parent.Status == AssetStatus.Retired)
            return Results.Conflict(new { error = "برای تجهیز اسقاط‌شده ساختار ایجاد نمی‌شود." });

        var parentType = await db.AssetTypes.SingleAsync(
            x => x.Id == parent.AssetTypeId && x.TenantId == actor.TenantId, cancellationToken);
        var parentFamily = await db.AssetFamilies.SingleAsync(
            x => x.Id == parentType.AssetFamilyId && x.TenantId == actor.TenantId, cancellationToken);
        if (!IsScrewCompressor(parentFamily.Code, parentType.Code))
            return Results.BadRequest(new { error = "الگوی پیشنهادی با نوع تجهیز اصلی مطابقت ندارد." });

        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);
        try
        {
            var now = DateTimeOffset.UtcNow;
            var createdChildren = new List<Asset>();
            var selectedChildren = new List<(Asset Asset, string TypeCode)>();
            var createdBomItems = new List<AssetBillOfMaterialItem>();
            var skippedExisting = 0;

            foreach (var key in childKeys)
            {
                var definition = Children.Single(x => x.Key == key);
                var childType = await EnsureTypeAsync(db, actor, definition, now, cancellationToken);
                var code = GenerateChildCode(parent.Code, definition.CodeSuffix);
                var existing = await db.Assets.SingleOrDefaultAsync(
                    x => x.TenantId == actor.TenantId && x.Code == code, cancellationToken);
                if (existing is not null)
                {
                    if (existing.ParentAssetId == parent.Id && existing.AssetTypeId == childType.Id)
                    {
                        skippedExisting++;
                        selectedChildren.Add((existing, definition.AssetTypeCode));
                        continue;
                    }

                    return Results.Conflict(new
                    {
                        error = "کد خودکار زیرتجهیز برای دارایی دیگری استفاده شده است.",
                        conflictingCode = code
                    });
                }

                var child = new Asset
                {
                    Id = Guid.NewGuid(),
                    TenantId = actor.TenantId,
                    SiteId = parent.SiteId,
                    AssetTypeId = childType.Id,
                    FunctionalLocationId = parent.FunctionalLocationId,
                    ParentAssetId = parent.Id,
                    Code = code,
                    Name = definition.Name,
                    Description = "زیرتجهیز پیشنهادی عمومی دابریا؛ پلاک و مشخصات واقعی پیش از بهره‌برداری تأیید شود.",
                    Manufacturer = null,
                    Model = null,
                    SerialNumber = null,
                    TagNumber = null,
                    Status = AssetStatus.InService,
                    Criticality = AssetCriticality.Medium,
                    SpecificationsJson = "{}",
                    CreatedAtUtc = now,
                    UpdatedAtUtc = now,
                    CreatedByUserId = actor.UserId,
                    UpdatedByUserId = actor.UserId,
                    Version = 1
                };
                db.Assets.Add(child);
                createdChildren.Add(child);
                selectedChildren.Add((child, definition.AssetTypeCode));
            }

            var nextSortOrder = await db.AssetBillOfMaterialItems
                .Where(x => x.TenantId == actor.TenantId && x.AssetId == parent.Id)
                .Select(x => (int?)x.SortOrder)
                .MaxAsync(cancellationToken) ?? -1;
            foreach (var key in bomKeys)
            {
                var definition = Parts.Single(x => x.Key == key);
                var itemCode = "DAB-" + definition.Key;
                var sourceCode = ReferenceSourceCode(definition.Key);
                var exists = await db.AssetBillOfMaterialItems.AnyAsync(
                    x => x.TenantId == actor.TenantId &&
                         x.AssetId == parent.Id &&
                         (x.PartNumber == itemCode || x.ReferenceSourceCode == sourceCode),
                    cancellationToken);
                if (exists)
                {
                    skippedExisting++;
                    continue;
                }

                nextSortOrder++;
                var item = new AssetBillOfMaterialItem
                {
                    Id = Guid.NewGuid(),
                    TenantId = actor.TenantId,
                    SiteId = parent.SiteId,
                    AssetId = parent.Id,
                    ParentItemId = null,
                    LinkedAssetId = null,
                    ReferenceSourceCode = sourceCode,
                    PartNumber = itemCode,
                    Name = definition.Name,
                    Description = definition.UsageLocation + "؛ مقدار نصب‌شده و شماره OEM باید با نقشه و پلاک تجهیز تأیید شوند.",
                    Quantity = null,
                    Unit = definition.Unit,
                    Manufacturer = null,
                    ManufacturerPartNumber = null,
                    Model = null,
                    Revision = null,
                    ReferenceDocument = null,
                    UsageLocation = definition.UsageLocation,
                    Importance = "ReviewRequired",
                    ReplacementIntervalValue = null,
                    ReplacementIntervalUnit = null,
                    ReplacementCondition = "بر اساس دستورالعمل OEM همین سازنده/مدل؛ دوره تعویض پیش از برنامه‌ریزی تأیید شود.",
                    InventoryItemCode = null,
                    VerificationStatus = "NeedsReview",
                    EvidenceSource = "DABERIA:generic-screw-compressor-template:v1",
                    IsCritical = false,
                    IsConsumable = definition.IsConsumable,
                    SortOrder = nextSortOrder,
                    CreatedAtUtc = now,
                    CreatedByUserId = actor.UserId,
                    UpdatedAtUtc = now,
                    UpdatedByUserId = actor.UserId,
                    Version = 1
                };
                db.AssetBillOfMaterialItems.Add(item);
                createdBomItems.Add(item);
            }

            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                ActorUserId = actor.UserId,
                EntityType = "AssetEngineeringProposal",
                EntityId = parent.Id,
                Action = "Applied",
                OccurredAtUtc = now,
                CorrelationId = httpContext.TraceIdentifier,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    templateCode = "AIR-SCREW-COMPRESSOR-GENERIC-V1",
                    createdChildIds = createdChildren.Select(x => x.Id).ToArray(),
                    childKeys,
                    bomKeys,
                    verificationStatus = "NeedsReview"
                }, AuditOptions)
            });

            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);

            return Results.Ok(new
            {
                parentAssetId = parent.Id,
                createdSubassemblies = createdChildren.Select(x => new
                {
                    id = x.Id,
                    code = x.Code,
                    name = x.Name,
                    parentAssetId = x.ParentAssetId,
                    assetTypeId = x.AssetTypeId
                }).ToArray(),
                selectedSubassemblies = selectedChildren.Select(x => new
                {
                    id = x.Asset.Id,
                    code = x.Asset.Code,
                    name = x.Asset.Name,
                    assetTypeCode = x.TypeCode,
                    parentAssetId = x.Asset.ParentAssetId
                }).ToArray(),
                createdBomItems = createdBomItems.Select(x => new
                {
                    id = x.Id,
                    itemCode = x.PartNumber,
                    name = x.Name,
                    quantity = x.Quantity,
                    unit = x.Unit,
                    verificationStatus = x.VerificationStatus
                }).ToArray(),
                skippedExisting
            });
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync(cancellationToken);
            return Results.Conflict(new
            {
                error = "ثبت گروهی با تعارض داده روبه‌رو شد؛ هیچ بخشی ذخیره نشد. پیشنهاد را تازه کنید."
            });
        }
    }

    private static async Task<AssetType> EnsureTypeAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        Subassembly definition,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        var family = await db.AssetFamilies.SingleOrDefaultAsync(
            x => x.TenantId == actor.TenantId && x.Code == definition.FamilyCode,
            cancellationToken);
        if (family is null)
        {
            family = new AssetFamily
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                Code = definition.FamilyCode,
                Name = definition.FamilyName,
                Description = "خانواده مرجع زیرتجهیزات پیشنهاد مهندسی دابریا.",
                IsActive = true,
                CreatedAtUtc = now,
                UpdatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                UpdatedByUserId = actor.UserId,
                Version = 1
            };
            db.AssetFamilies.Add(family);
            await db.SaveChangesAsync(cancellationToken);
        }

        var assetType = await db.AssetTypes.SingleOrDefaultAsync(
            x => x.TenantId == actor.TenantId &&
                 x.AssetFamilyId == family.Id &&
                 x.Code == definition.AssetTypeCode,
            cancellationToken);
        if (assetType is null)
        {
            assetType = new AssetType
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                AssetFamilyId = family.Id,
                Code = definition.AssetTypeCode,
                Name = definition.Name,
                Description = "نوع دارایی مستقل برای ساختار کمپرسور اسکرو؛ مشخصات پلاک پس از بازدید تکمیل شود.",
                SpecificationSchemaJson = """{"fields":[]}""",
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                Version = 1
            };
            db.AssetTypes.Add(assetType);
            await db.SaveChangesAsync(cancellationToken);
        }

        return assetType;
    }

    private static string GenerateChildCode(string parentCode, string suffix)
    {
        var safeParent = string.Concat(parentCode.ToUpperInvariant()
            .Where(character => char.IsAsciiLetterOrDigit(character) || character is '-' or '_'))
            .Trim('-', '_');
        var maximumParentLength = Math.Max(1, 40 - suffix.Length - 1);
        if (safeParent.Length > maximumParentLength)
            safeParent = safeParent[..maximumParentLength];
        return safeParent + "-" + suffix;
    }

    private static string ReferenceSourceCode(string partKey) =>
        "DABERIA:SCREW-COMPRESSOR:GENERIC:V1:" + partKey;

    private static bool IsScrewCompressor(string familyCode, string typeCode) =>
        string.Equals(familyCode, "AIR", StringComparison.OrdinalIgnoreCase) &&
        string.Equals(typeCode, "SCREW-COMPRESSOR", StringComparison.OrdinalIgnoreCase);

    private sealed record Subassembly(
        string Key,
        string CodeSuffix,
        string FamilyCode,
        string FamilyName,
        string AssetTypeCode,
        string Name,
        string EnglishName,
        string ReviewNote);

    private sealed record BomPart(
        string Key,
        string Name,
        string EnglishName,
        string Unit,
        string UsageLocation,
        bool IsConsumable);
}

public sealed record ApplyAssetEngineeringProposalRequest(
    int ExpectedParentVersion,
    string[]? ConfirmedSubassemblyKeys,
    string[]? BomItemCodes);
