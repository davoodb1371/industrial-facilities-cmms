using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.ReferencePlant;

public static class ReferencePlantEndpoints
{
    private const string SeedMarker = "[IFCMMS-REFERENCE-PLANT-1]";
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static IEndpointRouteBuilder MapReferencePlantEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/reference-plant/catalog", GetReferenceCatalog)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("ListReferenceEquipmentCatalog");
        endpoints.MapPost("/api/v1/reference-plant/install", InstallAsync)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderWrite)
            .RequireAuthorization(AuthenticationPolicies.FormManage)
            .WithName("InstallReferencePlant");
        endpoints.MapGet("/api/v1/reference-plant/assets/{assetId:guid}/maintenance-options", GetAssetMaintenanceOptions)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("GetAssetMaintenanceOptions");
        endpoints.MapGet("/api/v1/reference-plant/assets/{assetId:guid}/bom-options", GetAssetBomOptions)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("GetAssetBomOptions");
        endpoints.MapPost("/api/v1/reference-plant/assets/{assetId:guid}/install-bom", InstallAssetBom)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite)
            .WithName("InstallReferenceAssetBom");
        endpoints.MapPost("/api/v1/reference-plant/assets/{assetId:guid}/install-maintenance", InstallAssetMaintenanceLibraryAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderWrite)
            .RequireAuthorization(AuthenticationPolicies.FormManage)
            .WithName("InstallAssetMaintenanceLibrary");
        endpoints.MapGet("/api/v1/reference-plant/assets/{assetId:guid}/bom-options", GetAssetBomOptions)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("GetAssetBomOptions");
        endpoints.MapPost("/api/v1/reference-plant/assets/{assetId:guid}/install-bom", InstallAssetBom)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite)
            .WithName("InstallReferenceAssetBom");
        return endpoints;
    }

    private static RecommendedSystemComponent[] GetRecommendedSystemComponents(
        string familyCode,
        string typeCode) =>
        (familyCode.ToUpperInvariant(), typeCode.ToUpperInvariant()) switch
        {
            ("AIR", "SCREW-COMPRESSOR" or "RECIPROCATING-COMPRESSOR" or "CENTRIFUGAL-COMPRESSOR") =>
            [
                new("AIR", "AIR-DRYER", "درایر هوای فشرده", "در صورت نیاز به کنترل نقطه شبنم و کیفیت هوای خروجی؛ فناوری جذبی/تبریدی را از نیاز فرایند انتخاب کنید."),
                new("AIR", "AIR-RECEIVER", "مخزن ذخیره هوای فشرده", "برای ذخیره و بالانس تقاضا؛ حجم و فشار طراحی باید محاسبه و با مشخصات مجاز تطبیق شود."),
                new("AIR", "LINE-FILTER", "فیلترهای خط هوای فشرده", "درجه و تعداد فیلتر بر اساس کلاس کیفیت هوای موردنیاز و افت فشار مجاز انتخاب شود."),
                new("FLU", "SAFETY-VALVE", "شیر اطمینان", "وجود، سایز، فشار تنظیم و گواهی باید با طراحی سیستم و مرجع صلاحیت‌دار بررسی شود."),
                new("INS", "PRESSURE-TRANSMITTER", "ترانسمیتر فشار", "برای پایش یا کنترل فشار در نقاط مناسب شبکه؛ محل نصب و رنج از طراحی فرایند تعیین شود.")
            ],
            ("AIR", "AIR-DRYER") =>
            [
                new("AIR", "LINE-FILTER", "فیلترهای خط هوای فشرده", "نوع فیلتر و کلاس جداسازی تابع کیفیت هوای خروجی موردنیاز است."),
                new("INS", "PRESSURE-TRANSMITTER", "ترانسمیتر فشار", "برای پایش فشار ورودی/خروجی در صورت نیاز عملیاتی.")
            ],
            ("FLU", "PRESSURE-VESSEL") =>
            [
                new("FLU", "SAFETY-VALVE", "شیر اطمینان", "مشخصات و آزمون شیر باید با فشار طراحی و طرح بازرسی مصوب هماهنگ شود."),
                new("INS", "PRESSURE-TRANSMITTER", "ترانسمیتر فشار", "برای پایش فشار در محدوده طراحی و عملیاتی.")
            ],
            _ => []
        };

    private static ReferenceBomItemDefinition[] GetReferenceBomDefinitions(
        string familyCode,
        string typeCode)
    {
        var identity = (familyCode.ToUpperInvariant(), typeCode.ToUpperInvariant());
        return identity switch
        {
            ("AIR", "SCREW-COMPRESSOR") or ("AIR", "RECIPROCATING-COMPRESSOR") or
            ("AIR", "CENTRIFUGAL-COMPRESSOR") =>
            [
                new("PACKAGE", "REF-COMP-PACKAGE", "پکیج کمپرسور", null, 1m, "مجموعه", true, false),
                new("AIREND", "REF-COMP-AIREND", "مجموعه تراکم / Airend", "PACKAGE", 1m, "مجموعه", true, false),
                new("MOTOR", "REF-COMP-MOTOR", "محرک الکتریکی", "PACKAGE", 1m, "عدد", true, false),
                new("LUBE", "REF-COMP-LUBE", "مجموعه روانکاری", "PACKAGE", 1m, "مجموعه", true, false),
                new("OIL-FILTER", "REF-COMP-OIL-FILTER", "المان فیلتر روغن", "LUBE", 1m, "عدد", false, true),
                new("SEPARATOR", "REF-COMP-SEPARATOR", "المان جداکننده روغن/هوا", "LUBE", 1m, "عدد", true, true),
                new("AIR-FILTER", "REF-COMP-AIR-FILTER", "المان فیلتر هوای ورودی", "PACKAGE", 1m, "عدد", false, true),
                new("COOLER", "REF-COMP-COOLER", "مجموعه خنک‌کن روغن/هوا", "PACKAGE", 1m, "مجموعه", true, false),
                new("COUPLING", "REF-COMP-COUPLING", "کوپلینگ یا مجموعه انتقال قدرت", "PACKAGE", 1m, "مجموعه", true, false),
                new("CONTROL", "REF-COMP-CONTROL", "کنترلر، حفاظت و ابزار دقیق", "PACKAGE", 1m, "مجموعه", true, false)
            ],
            ("ROT", "CENTRIFUGAL-PUMP") or ("HVAC", "HVAC-PUMP") or
            ("BOI", "FEEDWATER-PUMP") or ("FIR", "FIRE-PUMP") =>
            [
                new("PUMP", "REF-PUMP-ASSEMBLY", "مجموعه پمپ", null, 1m, "مجموعه", true, false),
                new("CASING", "REF-PUMP-CASING", "پوسته پمپ", "PUMP", 1m, "عدد", true, false),
                new("IMPELLER", "REF-PUMP-IMPELLER", "پروانه", "PUMP", 1m, "عدد", true, false),
                new("SHAFT", "REF-PUMP-SHAFT", "شفت", "PUMP", 1m, "عدد", true, false),
                new("BEARING", "REF-PUMP-BEARING", "مجموعه یاتاقان/بلبرینگ", "PUMP", 1m, "مجموعه", true, false),
                new("SEAL", "REF-PUMP-SEAL", "آب‌بند مکانیکی یا پکینگ", "PUMP", 1m, "مجموعه", true, true),
                new("COUPLING", "REF-PUMP-COUPLING", "کوپلینگ و محافظ", "PUMP", 1m, "مجموعه", true, false),
                new("DRIVER", "REF-PUMP-DRIVER", "محرک (الکتروموتور/موتور)", "PUMP", 1m, "عدد", true, false)
            ],
            ("ROT", "ELECTRIC-MOTOR") =>
            [
                new("MOTOR", "REF-MOTOR-ASSEMBLY", "مجموعه الکتروموتور", null, 1m, "مجموعه", true, false),
                new("STATOR", "REF-MOTOR-STATOR", "استاتور و سیم‌پیچ", "MOTOR", 1m, "مجموعه", true, false),
                new("ROTOR", "REF-MOTOR-ROTOR", "روتور و شفت", "MOTOR", 1m, "مجموعه", true, false),
                new("BEARING", "REF-MOTOR-BEARING", "مجموعه یاتاقان‌ها", "MOTOR", 1m, "مجموعه", true, false),
                new("FAN", "REF-MOTOR-FAN", "پروانه خنک‌کاری و کاور", "MOTOR", 1m, "مجموعه", false, false),
                new("TERMINAL", "REF-MOTOR-TERMINAL", "جعبه ترمینال و اتصالات", "MOTOR", 1m, "مجموعه", true, false)
            ],
            ("ROT", "GEARBOX") =>
            [
                new("GEARBOX", "REF-GEARBOX-ASSEMBLY", "مجموعه گیربکس", null, 1m, "مجموعه", true, false),
                new("CASE", "REF-GEARBOX-CASE", "پوسته و درپوش‌ها", "GEARBOX", 1m, "مجموعه", true, false),
                new("GEARSET", "REF-GEARBOX-GEARSET", "مجموعه چرخ‌دنده‌ها", "GEARBOX", 1m, "مجموعه", true, false),
                new("SHAFTS", "REF-GEARBOX-SHAFTS", "شفت‌های ورودی/خروجی", "GEARBOX", 1m, "مجموعه", true, false),
                new("BEARINGS", "REF-GEARBOX-BEARINGS", "مجموعه یاتاقان‌ها", "GEARBOX", 1m, "مجموعه", true, false),
                new("SEALS", "REF-GEARBOX-SEALS", "آب‌بندها و کاسه‌نمدها", "GEARBOX", 1m, "مجموعه", false, true),
                new("LUBE", "REF-GEARBOX-LUBE", "متعلقات روانکاری و تنفس", "GEARBOX", 1m, "مجموعه", true, false)
            ],
            ("AIR", "AIR-DRYER") =>
            [
                new("DRYER", "REF-DRYER-ASSEMBLY", "مجموعه درایر", null, 1m, "مجموعه", true, false),
                new("CORE", "REF-DRYER-CORE", "هسته تبریدی یا برج/بستر جذبی", "DRYER", 1m, "مجموعه", true, false),
                new("PREFILTER", "REF-DRYER-PREFILTER", "فیلتر پیشین", "DRYER", 1m, "عدد", false, true),
                new("AFTERFILTER", "REF-DRYER-AFTERFILTER", "فیلتر پسین", "DRYER", 1m, "عدد", false, true),
                new("DRAIN", "REF-DRYER-DRAIN", "تخلیه‌کن کندانس", "DRYER", 1m, "مجموعه", true, false),
                new("CONTROL", "REF-DRYER-CONTROL", "کنترلر و ابزار دقیق", "DRYER", 1m, "مجموعه", true, false)
            ],
            ("GEN", "DIESEL-GENERATOR") =>
            [
                new("GENSET", "REF-GENSET-ASSEMBLY", "مجموعه دیزل‌ژنراتور", null, 1m, "مجموعه", true, false),
                new("ENGINE", "REF-GENSET-ENGINE", "موتور دیزل", "GENSET", 1m, "عدد", true, false),
                new("ALTERNATOR", "REF-GENSET-ALTERNATOR", "آلترناتور", "GENSET", 1m, "عدد", true, false),
                new("FUEL", "REF-GENSET-FUEL", "سامانه سوخت‌رسانی", "GENSET", 1m, "مجموعه", true, false),
                new("COOLING", "REF-GENSET-COOLING", "سامانه خنک‌کاری", "GENSET", 1m, "مجموعه", true, false),
                new("CONTROL", "REF-GENSET-CONTROL", "تابلو کنترل و حفاظت", "GENSET", 1m, "مجموعه", true, false),
                new("BATTERY", "REF-GENSET-BATTERY", "باتری و شارژر", "GENSET", 1m, "مجموعه", true, false)
            ],
            ("HVAC", "CHILLER") =>
            [
                new("CHILLER", "REF-CHILLER-ASSEMBLY", "مجموعه چیلر", null, 1m, "مجموعه", true, false),
                new("COMPRESSOR", "REF-CHILLER-COMPRESSOR", "مجموعه کمپرسور/تراکم", "CHILLER", 1m, "مجموعه", true, false),
                new("EVAPORATOR", "REF-CHILLER-EVAPORATOR", "اواپراتور", "CHILLER", 1m, "مجموعه", true, false),
                new("CONDENSER", "REF-CHILLER-CONDENSER", "کندانسور", "CHILLER", 1m, "مجموعه", true, false),
                new("CONTROL", "REF-CHILLER-CONTROL", "تابلو کنترل و ابزار دقیق", "CHILLER", 1m, "مجموعه", true, false),
                new("REFRIGERANT", "REF-CHILLER-REFRIGERANT", "فیلتر درایر و اجزای مدار مبرد", "CHILLER", 1m, "مجموعه", true, true)
            ],
            _ => []
        };
    }

    private static IResult GetReferenceCatalog()
    {
        var families = FamilyDefinitions.Select(family => new
        {
            code = family.Code,
            name = family.Name,
            description = family.Description,
            types = TypeDefinitions
                .Where(type => string.Equals(
                    type.FamilyCode,
                    family.Code,
                    StringComparison.OrdinalIgnoreCase))
                .Select(type =>
                {
                    var equipment = AssetDefinitions.FirstOrDefault(asset =>
                        string.Equals(asset.FamilyCode, family.Code, StringComparison.OrdinalIgnoreCase) &&
                        string.Equals(asset.TypeCode, type.Code, StringComparison.OrdinalIgnoreCase));
                    var cadences = equipment is null
                        ? Array.Empty<ReferenceCadence>()
                        : GetCadences(equipment).ToArray();
                    var requiredFormCodes = cadences
                        .Select(cadence => cadence.FormCode)
                        .Distinct(StringComparer.OrdinalIgnoreCase)
                        .ToHashSet(StringComparer.OrdinalIgnoreCase);
                    var forms = GetFormDefinitions([type])
                        .Where(form => requiredFormCodes.Contains(form.Code))
                        .GroupBy(form => form.Code, StringComparer.OrdinalIgnoreCase)
                        .Select(group => group.First())
                        .ToArray();

                    return new
                    {
                        code = type.Code,
                        name = type.Name,
                        description = type.Description,
                        fields = type.Fields.Select(field => new
                        {
                            code = field.Code,
                            label = field.Label,
                            dataType = field.DataType,
                            required = field.Required,
                            options = field.Options
                        }),
                        hasStandardMaintenance = cadences.Length > 0 && forms.Length > 0,
                        suggestedMaintenanceCount = cadences.Length,
                        suggestedFormCount = forms.Length,
                        recommendedSystemComponents = GetRecommendedSystemComponents(family.Code, type.Code),
                        reviewNote = "این موارد پیشنهاد کتابخانه مرجع هستند، نه دستورالعمل تأییدشده سازنده. تناوب، حدود پذیرش، قطعات، ابزار، صلاحیت اجراکننده و الزامات قانونی باید با مدل/سریال OEM و شرایط همین سایت تطبیق و توسط مسئول فنی تأیید شوند."
                    };
                })
                .ToArray()
        }).ToArray();

        return Results.Ok(new
        {
            families,
            source = "DABERIA reference equipment and maintenance catalog",
            note = "این فهرست فقط نوع‌ها و الگوهای مرجع را نمایش می‌دهد؛ هیچ تجهیز، برنامه PM، فرم یا دستورکاری ایجاد نمی‌کند."
        });
    }

    private static async Task<IResult> GetAssetBomOptions(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (asset is null) return Results.NotFound();

        var assetType = await db.AssetTypes.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (assetType is null) return Results.Conflict(new { error = "نوع فنی تجهیز فعال نیست." });
        var family = await db.AssetFamilies.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetType.AssetFamilyId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (family is null) return Results.Conflict(new { error = "خانواده فنی تجهیز پیدا نشد." });

        var definitions = GetReferenceBomDefinitions(family.Code, assetType.Code);
        var installedCodes = await db.AssetBillOfMaterialItems.AsNoTracking()
            .Where(x => x.AssetId == assetId && x.TenantId == actor.TenantId && x.ReferenceSourceCode != null)
            .Select(x => x.ReferenceSourceCode!)
            .ToListAsync(cancellationToken);
        var installed = installedCodes.ToHashSet(StringComparer.OrdinalIgnoreCase);

        return Results.Ok(new
        {
            assetId,
            assetCode = asset.Code,
            assetName = asset.Name,
            assetType = assetType.Name,
            hasExistingBom = await db.AssetBillOfMaterialItems.AnyAsync(
                x => x.AssetId == assetId && x.TenantId == actor.TenantId, cancellationToken),
            items = definitions.Select((item, index) => new
            {
                code = item.Code,
                partNumber = item.PartNumber,
                name = item.Name,
                parentCode = item.ParentCode,
                quantity = item.Quantity,
                unit = item.Unit,
                isCritical = item.IsCritical,
                isConsumable = item.IsConsumable,
                sortOrder = index,
                isAlreadyInstalled = installed.Contains(item.Code)
            }),
            note = "این BOM یک الگوی عمومی اولیه است، نه فهرست قطعات OEM. کد REF شماره فنی سازنده نیست؛ شماره قطعه، مقدار، تعداد و زیرمجموعه‌ها باید با نقشه انفجاری، دفترچه و مدل/سریال تجهیز تطبیق داده شوند."
        });
    }

    private static async Task<IResult> InstallAssetBom(
        Guid assetId,
        InstallReferenceBomRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId &&
                 x.Status != AssetStatus.Retired,
            cancellationToken);
        if (asset is null) return Results.NotFound();

        var type = await db.AssetTypes.SingleOrDefaultAsync(
            x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (type is null) return Results.Conflict(new { error = "نوع فنی تجهیز پیدا نشد." });
        var family = await db.AssetFamilies.SingleAsync(
            x => x.Id == type.AssetFamilyId && x.TenantId == actor.TenantId,
            cancellationToken);
        var definitions = GetReferenceBomDefinitions(family.Code, type.Code);
        if (definitions.Length == 0)
            return Results.Conflict(new { error = "برای این نوع تجهیز، الگوی BOM مرجع تعریف نشده است." });

        var selected = request.SelectedCodes?
            .Where(code => !string.IsNullOrWhiteSpace(code))
            .Select(code => code.Trim())
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        if (selected is { Count: 0 })
            return Results.BadRequest(new { error = "برای نصب سفارشی دست‌کم یک قلم BOM انتخاب کنید." });

        var allowed = definitions.Select(x => x.Code).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var unknown = selected?.Where(code => !allowed.Contains(code)).ToArray() ?? [];
        if (unknown.Length > 0)
            return Results.BadRequest(new { error = "کد قلم مرجع نامعتبر است: " + string.Join(", ", unknown) });

        // Selecting a child automatically includes its parent chain to preserve a valid tree.
        if (selected is not null)
        {
            foreach (var definition in definitions)
            {
                if (!selected.Contains(definition.Code)) continue;
                var parentCode = definition.ParentCode;
                while (parentCode is not null)
                {
                    selected.Add(parentCode);
                    parentCode = definitions.FirstOrDefault(x =>
                        string.Equals(x.Code, parentCode, StringComparison.OrdinalIgnoreCase))?.ParentCode;
                }
            }
        }

        var overrides = request.Overrides ?? [];
        var invalidOverride = overrides.FirstOrDefault(item =>
            string.IsNullOrWhiteSpace(item.Code) ||
            !allowed.Contains(item.Code) ||
            (item.PartNumber is not null && (string.IsNullOrWhiteSpace(item.PartNumber) || item.PartNumber.Trim().Length > 80)) ||
            (item.Name is not null && (string.IsNullOrWhiteSpace(item.Name) || item.Name.Trim().Length > 180)) ||
            (item.Quantity.HasValue && (item.Quantity.Value <= 0 || item.Quantity.Value > 1_000_000_000m)) ||
            (item.Unit is not null && (string.IsNullOrWhiteSpace(item.Unit) || item.Unit.Trim().Length > 24)));
        if (invalidOverride is not null)
            return Results.BadRequest(new { error = "یکی از اصلاحات BOM مرجع نامعتبر است؛ شماره فنی، عنوان، مقدار و واحد را بررسی کنید." });

        var existingItems = await db.AssetBillOfMaterialItems
            .Where(x => x.AssetId == assetId && x.TenantId == actor.TenantId)
            .ToListAsync(cancellationToken);
        var existingCodes = existingItems
            .Where(x => x.ReferenceSourceCode != null)
            .Select(x => x.ReferenceSourceCode!)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        var idByCode = existingItems
            .Where(x => x.ReferenceSourceCode != null)
            .ToDictionary(x => x.ReferenceSourceCode!, x => x.Id, StringComparer.OrdinalIgnoreCase);
        var createdCodes = new List<string>();
        var skippedCodes = new List<string>();
        var overrideByCode = overrides.ToDictionary(x => x.Code, StringComparer.OrdinalIgnoreCase);
        var now = DateTimeOffset.UtcNow;

        foreach (var definition in definitions)
        {
            if (selected is not null && !selected.Contains(definition.Code)) continue;
            if (existingCodes.Contains(definition.Code))
            {
                skippedCodes.Add(definition.Code);
                continue;
            }

            overrideByCode.TryGetValue(definition.Code, out var change);
            var parentId = definition.ParentCode is null
                ? null
                : idByCode.GetValueOrDefault(definition.ParentCode);
            var item = new AssetBillOfMaterialItem
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                SiteId = asset.SiteId,
                AssetId = assetId,
                ParentItemId = parentId,
                ReferenceSourceCode = definition.Code,
                PartNumber = change?.PartNumber?.Trim() ?? definition.PartNumber,
                Name = change?.Name?.Trim() ?? definition.Name,
                Description = "الگوی مرجع عمومی؛ مشخصات و تطابق با OEM باید تأیید شود.",
                Quantity = change?.Quantity ?? definition.Quantity,
                Unit = change?.Unit?.Trim() ?? definition.Unit,
                IsCritical = definition.IsCritical,
                IsConsumable = definition.IsConsumable,
                SortOrder = Array.IndexOf(definitions, definition),
                CreatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                UpdatedAtUtc = now,
                UpdatedByUserId = actor.UserId,
                Version = 1
            };
            db.AssetBillOfMaterialItems.Add(item);
            idByCode[definition.Code] = item.Id;
            createdCodes.Add(definition.Code);
            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                ActorUserId = actor.UserId,
                EntityType = "AssetBillOfMaterialItem",
                EntityId = item.Id,
                Action = "ImportedReference",
                OccurredAtUtc = now,
                CorrelationId = httpContext.TraceIdentifier,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    item.AssetId, item.ReferenceSourceCode, item.PartNumber, item.Name
                })
            });
        }

        await db.SaveChangesAsync(cancellationToken);
        return Results.Ok(new
        {
            assetId,
            created = createdCodes.Count,
            skippedExisting = skippedCodes.Count,
            createdCodes,
            skippedCodes,
            note = "کدهای REF شناسه مرجع موقت هستند و شماره فنی OEM محسوب نمی‌شوند؛ پیش از تأیید BOM آن‌ها را با مدارک سازنده تطبیق دهید."
        });
    }

    private static async Task<IResult> GetAssetMaintenanceOptions(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId && x.Status != AssetStatus.Retired,
            cancellationToken);
        if (asset is null) return Results.NotFound();

        var assetType = await db.AssetTypes.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (assetType is null) return Results.Conflict(new { error = "نوع فنی تجهیز فعال نیست." });

        var family = await db.AssetFamilies.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetType.AssetFamilyId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (family is null) return Results.Conflict(new { error = "خانواده فنی تجهیز فعال نیست." });

        var typeDefinition = TypeDefinitions.SingleOrDefault(
            x => string.Equals(x.FamilyCode, family.Code, StringComparison.OrdinalIgnoreCase) &&
                 string.Equals(x.Code, assetType.Code, StringComparison.OrdinalIgnoreCase));
        var equipmentDefinition = AssetDefinitions.FirstOrDefault(
            x => string.Equals(x.FamilyCode, family.Code, StringComparison.OrdinalIgnoreCase) &&
                 string.Equals(x.TypeCode, assetType.Code, StringComparison.OrdinalIgnoreCase));
        if (typeDefinition is null || equipmentDefinition is null)
            return Results.Ok(new { assetId, assetCode = asset.Code, activities = Array.Empty<object>() });

        var formsByCode = GetFormDefinitions([typeDefinition])
            .GroupBy(form => form.Code, StringComparer.OrdinalIgnoreCase)
            .ToDictionary(group => group.Key, group => group.First(), StringComparer.OrdinalIgnoreCase);
        var site = await db.Sites.AsNoTracking().SingleAsync(
            x => x.Id == asset.SiteId && x.TenantId == actor.TenantId,
            cancellationToken);
        var today = PlantToday(site.TimeZoneId);
        var activities = GetCadences(equipmentDefinition).Select(cadence =>
        {
            formsByCode.TryGetValue(cadence.FormCode, out var form);
            return new
            {
                cadenceCode = cadence.Code,
                title = cadence.Title,
                frequency = cadence.Frequency,
                intervalValue = cadence.IntervalValue,
                firstDueOn = cadence.GetFirstDueDate(today).ToString("yyyy-MM-dd"),
                formCode = cadence.FormCode,
                formTitle = form?.Title ?? cadence.FormCode,
                isOverhaulReview = cadence.IsOverhaulReview
            };
        }).ToArray();

        return Results.Ok(new
        {
            assetId,
            assetCode = asset.Code,
            assetName = asset.Name,
            assetType = assetType.Name,
            activities,
            note = "این پیشنهادها فقط برای تجهیز ثبت‌شده بالا هستند. پیش از اجرا، تناوب و دامنه کار را با مرجع OEM و شرایط سایت تطبیق دهید."
        });
    }

    private static async Task<IResult> InstallAssetMaintenanceLibraryAsync(
        Guid assetId,
        InstallAssetMaintenanceLibraryRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId && x.Status != AssetStatus.Retired,
            cancellationToken);
        if (asset is null) return Results.NotFound(new { error = "تجهیز فعال در سازمان جاری پیدا نشد." });

        var assetType = await db.AssetTypes.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (assetType is null)
            return Results.Conflict(new { error = "نوع تجهیز فعال نیست؛ ابتدا شناسنامه و نوع فنی تجهیز را اصلاح کنید." });

        var family = await db.AssetFamilies.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetType.AssetFamilyId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (family is null)
            return Results.Conflict(new { error = "خانواده فنی تجهیز فعال نیست." });

        var site = await db.Sites.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == asset.SiteId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (site is null) return Results.Conflict(new { error = "سایت تجهیز فعال نیست." });

        var typeDefinition = TypeDefinitions.SingleOrDefault(
            x => string.Equals(x.FamilyCode, family.Code, StringComparison.OrdinalIgnoreCase) &&
                 string.Equals(x.Code, assetType.Code, StringComparison.OrdinalIgnoreCase));
        if (typeDefinition is null)
        {
            return Results.Conflict(new
            {
                error = "برای نوع فنی «" + assetType.Code + "» هنوز بسته استاندارد PM و بازرسی تعریف نشده است. می‌توانید برنامه اختصاصی بسازید."
            });
        }

        // Use the reference definition only as a template for task groups and suggested
        // periodicities. The actual work orders and plans are always linked to this asset.
        var equipmentDefinition = AssetDefinitions.FirstOrDefault(
            x => string.Equals(x.FamilyCode, family.Code, StringComparison.OrdinalIgnoreCase) &&
                 string.Equals(x.TypeCode, assetType.Code, StringComparison.OrdinalIgnoreCase));
        if (equipmentDefinition is null)
            return Results.Conflict(new { error = "برای این نوع تجهیز، الگوی تناوب نگهداری هنوز تعریف نشده است." });

        var referenceCadences = GetCadences(equipmentDefinition).ToArray();
        if (referenceCadences.Length == 0)
            return Results.Conflict(new { error = "برای این نوع تجهیز هیچ برنامه دوره‌ای تعریف نشده است." });

        var selectedCodes = request.SelectedCadenceCodes?
            .Where(value => !string.IsNullOrWhiteSpace(value))
            .Select(value => value.Trim())
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToArray();
        if (selectedCodes is { Length: 0 })
            return Results.BadRequest(new { error = "برای نصب سفارشی دست‌کم یک فعالیت را انتخاب کنید." });
        if (selectedCodes is not null)
        {
            var unknownCodes = selectedCodes
                .Where(code => !referenceCadences.Any(item =>
                    string.Equals(item.Code, code, StringComparison.OrdinalIgnoreCase)))
                .ToArray();
            if (unknownCodes.Length > 0)
                return Results.BadRequest(new { error = "کد فعالیت مرجع نامعتبر است: " + string.Join(", ", unknownCodes) });
        }

        var overrides = request.Overrides ?? [];
        var invalidOverride = overrides.FirstOrDefault(item =>
            string.IsNullOrWhiteSpace(item.CadenceCode) ||
            !referenceCadences.Any(cadence =>
                string.Equals(cadence.Code, item.CadenceCode, StringComparison.OrdinalIgnoreCase)) ||
            (item.IntervalValue.HasValue && item.IntervalValue.Value is < 1 or > 365) ||
            (item.Title is not null && (string.IsNullOrWhiteSpace(item.Title) || item.Title.Trim().Length > 180)));
        if (invalidOverride is not null)
            return Results.BadRequest(new { error = "یکی از اصلاحات برنامه مرجع نامعتبر است؛ عنوان و تناوب را بازبینی کنید." });

        var selectedSet = selectedCodes?.ToHashSet(StringComparer.OrdinalIgnoreCase);
        var cadences = referenceCadences
            .Where(cadence => selectedSet is null || selectedSet.Contains(cadence.Code))
            .Select(cadence =>
            {
                var change = overrides.FirstOrDefault(item =>
                    string.Equals(item.CadenceCode, cadence.Code, StringComparison.OrdinalIgnoreCase));
                return change is null
                    ? cadence
                    : cadence with
                    {
                        Title = change.Title?.Trim() ?? cadence.Title,
                        Frequency = change.Frequency ?? cadence.Frequency,
                        IntervalValue = change.IntervalValue ?? cadence.IntervalValue
                    };
            })
            .ToArray();

        var today = PlantToday(site.TimeZoneId);
        var requiredFormCodes = cadences.Select(x => x.FormCode)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);

        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);
        var now = DateTimeOffset.UtcNow;
        var formsCreated = 0;
        var plansCreated = 0;
        var skippedExisting = 0;

        var existingForms = await db.ControlledFormTemplates
            .Where(x => x.TenantId == actor.TenantId)
            .ToListAsync(cancellationToken);
        var definitionsByCode = GetFormDefinitions([typeDefinition])
            .Where(x => requiredFormCodes.Contains(x.Code))
            .GroupBy(x => x.Code, StringComparer.OrdinalIgnoreCase)
            .ToDictionary(x => x.Key, x => x.First(), StringComparer.OrdinalIgnoreCase);
        var activeFormByCode = new Dictionary<string, ControlledFormTemplate>(StringComparer.OrdinalIgnoreCase);

        foreach (var formCode in requiredFormCodes)
        {
            var active = existingForms
                .Where(x => x.IsActive && string.Equals(x.Code, formCode, StringComparison.OrdinalIgnoreCase))
                .OrderByDescending(x => x.Version)
                .FirstOrDefault();
            if (active is not null)
            {
                activeFormByCode[formCode] = active;
                continue;
            }

            if (!definitionsByCode.TryGetValue(formCode, out var definition))
            {
                await transaction.RollbackAsync(cancellationToken);
                return Results.Conflict(new { error = "قالب استاندارد «" + formCode + "» در کتابخانه موجود نیست؛ نصب کامل نشد." });
            }

            var versions = existingForms
                .Where(x => string.Equals(x.Code, formCode, StringComparison.OrdinalIgnoreCase))
                .ToList();
            var template = new ControlledFormTemplate
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                Code = definition.Code,
                Title = definition.Title,
                Category = definition.Category,
                Description = definition.Description,
                Version = versions.Count == 0 ? 1 : versions.Max(x => x.Version) + 1,
                SchemaJson = BuildFormSchema(definition.Fields),
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = actor.UserId
            };
            db.ControlledFormTemplates.Add(template);
            existingForms.Add(template);
            activeFormByCode[formCode] = template;
            formsCreated++;
        }

        var planCodePrefix = "RFPM-" + asset.Code + "-";
        var existingPlanCodes = await db.PreventiveMaintenancePlans
            .Where(x => x.TenantId == actor.TenantId && x.AssetId == asset.Id)
            .Select(x => x.Code)
            .ToListAsync(cancellationToken);
        var planCodeSet = existingPlanCodes.ToHashSet(StringComparer.OrdinalIgnoreCase);

        foreach (var cadence in cadences)
        {
            var planCode = planCodePrefix + cadence.Code;
            if (!planCodeSet.Add(planCode))
            {
                skippedExisting++;
                continue;
            }

            var cadenceChange = overrides.FirstOrDefault(item =>
                string.Equals(item.CadenceCode, cadence.Code, StringComparison.OrdinalIgnoreCase));
            var dueOn = cadenceChange?.FirstDueOn ?? cadence.GetFirstDueDate(today);
            var linkedForm = activeFormByCode[cadence.FormCode];
            var description =
                "دامنه پیشنهادی: " + GetTaskScope(equipmentDefinition, cadence) +
                " فرم اجرایی: " + linkedForm.Code + " نسخه " + linkedForm.Version + ". " +
                "این برنامه از کتابخانه مرجع نوع تجهیز ساخته شده و به شناسنامه واقعی " +
                asset.Code + " متصل است. پیش از اجرا، تناوب، حدود پذیرش، ابزار، قطعات، OEM و صلاحیت اجراکننده باید توسط مسئول فنی سایت تأیید شوند." +
                (cadence.IsOverhaulReview
                    ? " این مورد فقط بازنگری مهندسی دامنه اورهال است، نه الزام به اورهال در این فاصله."
                    : string.Empty);

            db.PreventiveMaintenancePlans.Add(new PreventiveMaintenancePlan
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                SiteId = site.Id,
                AssetId = asset.Id,
                FormTemplateId = linkedForm.Id,
                Code = planCode,
                Title = cadence.Title + " — " + asset.Name,
                Description = description,
                Frequency = cadence.Frequency,
                IntervalValue = cadence.IntervalValue,
                AnchorDayOfMonth = dueOn.Day,
                AnchorIsMonthEnd = dueOn.Day == DateTime.DaysInMonth(dueOn.Year, dueOn.Month),
                NextDueOn = dueOn,
                LeadTimeDays = cadence.LeadTimeDays,
                AutoGenerateWorkOrder = false,
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                UpdatedAtUtc = now,
                UpdatedByUserId = actor.UserId,
                Version = 1
            });
            plansCreated++;
        }

        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "Asset",
            EntityId = asset.Id,
            Action = "StandardMaintenanceLibraryInstalled",
            OccurredAtUtc = now,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(new
            {
                siteId = site.Id,
                assetId = asset.Id,
                assetCode = asset.Code,
                familyCode = family.Code,
                assetTypeCode = assetType.Code,
                selectedCadenceCodes = cadences.Select(item => item.Code).ToArray(),
                plansCreated,
                formsCreated,
                skippedExisting
            }, JsonOptions)
        });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync(cancellationToken);
            return Results.Conflict(new { error = "کتابخانه برای این تجهیز هم‌زمان نصب شده یا تداخل داده رخ داده است؛ فهرست را تازه‌سازی کنید." });
        }

        return Results.Ok(new ReferenceAssetMaintenanceInstallResponse(
            asset.Id, asset.Code, plansCreated, formsCreated, skippedExisting,
            cadences.Length, requiredFormCodes.Count,
            "برنامه‌ها و فرم‌ها فقط به تجهیز انتخاب‌شده متصل شدند؛ هیچ تجهیز نمونه‌ای ایجاد نشد. تناوب و معیارهای پذیرش باید توسط مسئول فنی و بر اساس OEM و مقررات سایت تأیید شوند."));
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

    private static async Task<IResult> InstallAsync(
        ReferencePlantInstallRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var site = await db.Sites.SingleOrDefaultAsync(
            x => x.Id == request.SiteId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        if (site is null)
            return Results.NotFound(new { error = "سایت انتخاب‌شده در حساب جاری وجود ندارد یا غیرفعال است." });

        var knownFamilies = FamilyDefinitions.Select(x => x.Code)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        var selectedFamilies = request.FamilyCodes is { Length: > 0 }
            ? request.FamilyCodes.Select(x => x.Trim().ToUpperInvariant())
                .ToHashSet(StringComparer.OrdinalIgnoreCase)
            : knownFamilies;

        if (selectedFamilies.Count == 0)
            return Results.BadRequest(new { error = "حداقل یک خانواده تجهیز انتخاب کنید." });

        var unknown = selectedFamilies.Where(x => !knownFamilies.Contains(x)).ToArray();
        if (unknown.Length > 0)
            return Results.BadRequest(new { error = "کد خانواده نامعتبر است: " + string.Join(", ", unknown) });

        var familyDefinitions = FamilyDefinitions.Where(x => selectedFamilies.Contains(x.Code)).ToArray();
        var typeDefinitions = TypeDefinitions.Where(x => selectedFamilies.Contains(x.FamilyCode)).ToArray();
        var assetDefinitions = AssetDefinitions.Where(x => selectedFamilies.Contains(x.FamilyCode)).ToArray();

        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);
        var now = DateTimeOffset.UtcNow;
        var today = DateOnly.FromDateTime(now.UtcDateTime);
        var familiesCreated = 0;
        var typesCreated = 0;
        var locationsCreated = 0;
        var assetsCreated = 0;
        var plansCreated = 0;
        var formsCreated = 0;
        var skippedExisting = 0;

        var familyByCode = await db.AssetFamilies
            .Where(x => x.TenantId == actor.TenantId)
            .ToDictionaryAsync(x => x.Code, StringComparer.OrdinalIgnoreCase, cancellationToken);
        var activeFamilyCodes = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        foreach (var definition in familyDefinitions)
        {
            if (familyByCode.TryGetValue(definition.Code, out var existing))
            {
                if (existing.IsActive) activeFamilyCodes.Add(definition.Code);
                else skippedExisting++;
                continue;
            }

            var family = new AssetFamily
            {
                Id = Guid.NewGuid(), TenantId = actor.TenantId,
                Code = definition.Code, Name = definition.Name, Description = definition.Description,
                IsActive = true, CreatedAtUtc = now, CreatedByUserId = actor.UserId,
                UpdatedAtUtc = now, UpdatedByUserId = actor.UserId, Version = 1
            };
            db.AssetFamilies.Add(family);
            familyByCode[family.Code] = family;
            activeFamilyCodes.Add(definition.Code);
            familiesCreated++;
        }

        var typeByKey = new Dictionary<string, AssetType>(StringComparer.OrdinalIgnoreCase);
        var suppressedTypeKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var existingTypes = await db.AssetTypes
            .Where(x => x.TenantId == actor.TenantId)
            .ToListAsync(cancellationToken);

        foreach (var item in existingTypes)
        {
            var family = familyByCode.Values.FirstOrDefault(x => x.Id == item.AssetFamilyId);
            if (family is null) continue;
            var key = TypeKey(family.Code, item.Code);
            if (item.IsActive) typeByKey[key] = item;
            else suppressedTypeKeys.Add(key);
        }

        foreach (var definition in typeDefinitions)
        {
            if (!activeFamilyCodes.Contains(definition.FamilyCode)) continue;
            var key = TypeKey(definition.FamilyCode, definition.Code);
            if (typeByKey.ContainsKey(key) || suppressedTypeKeys.Contains(key))
            {
                skippedExisting++;
                continue;
            }

            var family = familyByCode[definition.FamilyCode];
            var assetType = new AssetType
            {
                Id = Guid.NewGuid(), TenantId = actor.TenantId, AssetFamilyId = family.Id,
                Code = definition.Code, Name = definition.Name, Description = definition.Description,
                SpecificationSchemaJson = BuildSpecificationSchema(definition.Fields),
                IsActive = true, CreatedAtUtc = now, CreatedByUserId = actor.UserId, Version = 1
            };
            db.AssetTypes.Add(assetType);
            typeByKey[key] = assetType;
            typesCreated++;
        }

        var locations = await db.FunctionalLocations
            .Where(x => x.TenantId == actor.TenantId && x.SiteId == site.Id)
            .ToListAsync(cancellationToken);
        var locationByCode = locations.ToDictionary(x => x.Code, StringComparer.OrdinalIgnoreCase);

        if (!locationByCode.TryGetValue("RF-PLANT", out var rootLocation))
        {
            rootLocation = new FunctionalLocation
            {
                Id = Guid.NewGuid(), TenantId = actor.TenantId, SiteId = site.Id,
                Code = "RF-PLANT", Name = "کارخانه مرجع — زیرساخت و تأسیسات",
                Description = "ریشه ساختار مکان‌های عملکردی بسته مرجع IFCMMS؛ قابل تطبیق با ساختار واقعی سایت.",
                IsActive = true, CreatedAtUtc = now, CreatedByUserId = actor.UserId, Version = 1
            };
            db.FunctionalLocations.Add(rootLocation);
            locationByCode[rootLocation.Code] = rootLocation;
            locationsCreated++;
        }

        var requiredAreas = assetDefinitions
            .Select(x => new LocationDefinition(x.AreaCode, x.AreaName))
            .DistinctBy(x => x.Code, StringComparer.OrdinalIgnoreCase)
            .ToArray();

        foreach (var area in requiredAreas)
        {
            if (locationByCode.ContainsKey(area.Code))
            {
                skippedExisting++;
                continue;
            }

            var location = new FunctionalLocation
            {
                Id = Guid.NewGuid(), TenantId = actor.TenantId, SiteId = site.Id,
                ParentLocationId = rootLocation.Id, Code = area.Code, Name = area.Name,
                Description = "ناحیه نمونه در کارخانه مرجع؛ نام و کد باید با واقعیت سایت تطبیق داده شود.",
                IsActive = true, CreatedAtUtc = now, CreatedByUserId = actor.UserId, Version = 1
            };
            db.FunctionalLocations.Add(location);
            locationByCode[location.Code] = location;
            locationsCreated++;
        }

        await db.SaveChangesAsync(cancellationToken);

        var assetCodes = assetDefinitions.Select(x => x.Code).ToArray();
        var existingAssets = await db.Assets
            .Where(x => x.TenantId == actor.TenantId && assetCodes.Contains(x.Code))
            .ToListAsync(cancellationToken);
        var assetByCode = existingAssets.ToDictionary(x => x.Code, StringComparer.OrdinalIgnoreCase);

        foreach (var definition in assetDefinitions)
        {
            if (assetByCode.ContainsKey(definition.Code))
            {
                skippedExisting++;
                continue;
            }

            if (!typeByKey.TryGetValue(TypeKey(definition.FamilyCode, definition.TypeCode), out var type) ||
                !locationByCode.TryGetValue(definition.AreaCode, out var location))
            {
                skippedExisting++;
                continue;
            }

            var asset = new Asset
            {
                Id = Guid.NewGuid(), TenantId = actor.TenantId, SiteId = site.Id,
                AssetTypeId = type.Id, FunctionalLocationId = location.Id,
                Code = definition.Code, TagNumber = "RF-" + definition.Code,
                Name = definition.Name,
                Description = SeedMarker + " " + definition.Description +
                    " نمونه مرجع است؛ سازنده، مدل، شماره سریال و داده‌های پلاک از تجهیز واقعی تکمیل شوند.",
                Status = AssetStatus.InService, Criticality = definition.Criticality,
                SpecificationsJson = "{}", CreatedAtUtc = now, CreatedByUserId = actor.UserId,
                UpdatedAtUtc = now, UpdatedByUserId = actor.UserId, Version = 1
            };
            db.Assets.Add(asset);
            assetByCode[asset.Code] = asset;
            assetsCreated++;
        }

        var existingForms = await db.ControlledFormTemplates
            .Where(x => x.TenantId == actor.TenantId)
            .ToListAsync(cancellationToken);

        if (request.IncludeForms)
        {
            foreach (var definition in GetFormDefinitions(typeDefinitions))
            {
                var versions = existingForms
                    .Where(x => string.Equals(x.Code, definition.Code, StringComparison.OrdinalIgnoreCase))
                    .ToList();
                if (versions.Any(x => x.IsActive))
                {
                    skippedExisting++;
                    continue;
                }

                var template = new ControlledFormTemplate
                {
                    Id = Guid.NewGuid(), TenantId = actor.TenantId,
                    Code = definition.Code, Title = definition.Title, Category = definition.Category,
                    Description = definition.Description,
                    Version = versions.Count == 0 ? 1 : versions.Max(x => x.Version) + 1,
                    SchemaJson = BuildFormSchema(definition.Fields),
                    IsActive = true, CreatedAtUtc = now, CreatedByUserId = actor.UserId
                };
                db.ControlledFormTemplates.Add(template);
                existingForms.Add(template);
                formsCreated++;
            }
        }

        var activeFormByCode = existingForms
            .Where(x => x.IsActive)
            .GroupBy(x => x.Code, StringComparer.OrdinalIgnoreCase)
            .ToDictionary(
                group => group.Key,
                group => group.OrderByDescending(x => x.Version).First(),
                StringComparer.OrdinalIgnoreCase);

        if (request.IncludeMaintenancePlans)
        {
            var existingPlanCodes = await db.PreventiveMaintenancePlans
                .Where(x => x.TenantId == actor.TenantId)
                .Select(x => x.Code)
                .ToListAsync(cancellationToken);
            var planCodeSet = existingPlanCodes.ToHashSet(StringComparer.OrdinalIgnoreCase);

            foreach (var definition in assetDefinitions)
            {
                if (!assetByCode.TryGetValue(definition.Code, out var asset) ||
                    asset.SiteId != site.Id ||
                    asset.Description?.Contains(SeedMarker, StringComparison.Ordinal) != true)
                    continue;

                foreach (var cadence in GetCadences(definition))
                {
                    var planCode = "RFPM-" + definition.Code + "-" + cadence.Code;
                    if (!planCodeSet.Add(planCode))
                    {
                        skippedExisting++;
                        continue;
                    }

                    var dueOn = cadence.GetFirstDueDate(today);
                    activeFormByCode.TryGetValue(cadence.FormCode, out var linkedForm);
                    var formCode = linkedForm?.Code ?? "قالب فرم مرجع نصب نشده";
                    var description =
                        "دامنه پیشنهادی: " + GetTaskScope(definition, cadence) +
                        " فرم پیشنهادی: " + formCode + ". " +
                        "مبنای طراحی: مدیریت چرخه عمر دارایی با ISO 55000:2024؛ ساختار داده قابلیت اطمینان با الگوبرداری از ISO 14224:2016؛ پایش وضعیت با ISO 17359:2018. " +
                        "این منابع به‌تنهایی تناوب قانونی یا روش سرویس سازنده را تعیین نمی‌کنند. پیش از فعال‌سازی، OEM، شرایط بهره‌برداری، ریسک، صلاحیت اجراکننده و مقررات جاری محل باید بررسی و مستند شوند." +
                        (cadence.IsOverhaulReview
                            ? " این مورد فقط بازنگری مهندسی دامنه اورهال است، نه الزام به اورهال در این فاصله."
                            : string.Empty);

                    db.PreventiveMaintenancePlans.Add(new PreventiveMaintenancePlan
                    {
                        Id = Guid.NewGuid(), TenantId = actor.TenantId, SiteId = site.Id, AssetId = asset.Id,
                        FormTemplateId = linkedForm?.Id,
                        Code = planCode, Title = cadence.Title + " — " + definition.Name,
                        Description = description, Frequency = cadence.Frequency,
                        IntervalValue = cadence.IntervalValue, AnchorDayOfMonth = dueOn.Day,
                        AnchorIsMonthEnd = dueOn.Day == DateTime.DaysInMonth(dueOn.Year, dueOn.Month),
                        NextDueOn = dueOn, LeadTimeDays = cadence.LeadTimeDays,
                        AutoGenerateWorkOrder = false, IsActive = true,
                        CreatedAtUtc = now, CreatedByUserId = actor.UserId,
                        UpdatedAtUtc = now, UpdatedByUserId = actor.UserId, Version = 1
                    });
                    plansCreated++;
                }
            }
        }

        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(), TenantId = actor.TenantId, ActorUserId = actor.UserId,
            EntityType = "ReferencePlant", EntityId = site.Id, Action = "Installed",
            OccurredAtUtc = now, CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(new
            {
                siteId = site.Id, familyCodes = selectedFamilies,
                familiesCreated, typesCreated, locationsCreated, assetsCreated,
                plansCreated, formsCreated, skippedExisting
            }, JsonOptions)
        });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync(cancellationToken);
            return Results.Conflict(new
            {
                error = "بسته کارخانه مرجع به‌علت تداخل شناسه یا داده ذخیره نشد؛ هیچ بخش ناقصی ثبت نشد. کدهای تکراری سایت را بررسی کنید."
            });
        }

        return Results.Ok(new ReferencePlantInstallResponse(
            site.Id, familyDefinitions.Length, familiesCreated, typesCreated, locationsCreated,
            assetsCreated, plansCreated, formsCreated, skippedExisting,
            request.IncludeMaintenancePlans, request.IncludeForms,
            "برنامه‌های PM با تولید خودکار دستورکار خاموش ثبت شدند؛ پس از تکمیل اطلاعات واقعی و تأیید مسئول فنی، هر برنامه را جداگانه فعال کنید."));
    }

    private static string TypeKey(string familyCode, string typeCode) => familyCode + "|" + typeCode;

    private static string BuildSpecificationSchema(IReadOnlyList<FieldDefinition> definitions)
    {
        var fields = definitions.Select(field =>
        {
            var item = new Dictionary<string, object?>
            {
                ["code"] = field.Code, ["label"] = field.Label,
                ["dataType"] = field.DataType, ["required"] = field.Required
            };
            if (field.Options.Length > 0) item["options"] = field.Options;
            return item;
        }).ToArray();
        return JsonSerializer.Serialize(new { fields }, JsonOptions);
    }

    private static string BuildFormSchema(IReadOnlyList<FormFieldDefinition> definitions)
    {
        var fields = definitions.Select(field =>
        {
            var item = new Dictionary<string, object?>
            {
                ["code"] = field.Code, ["label"] = field.Label,
                ["dataType"] = field.DataType, ["required"] = field.Required
            };
            if (field.Options.Length > 0) item["options"] = field.Options;
            return item;
        }).ToArray();
        return JsonSerializer.Serialize(new { fields }, JsonOptions);
    }

    private static IEnumerable<ReferenceCadence> GetCadences(AssetDefinition asset)
    {
        var equipmentFormCode = "FM-EQ-" + asset.TypeCode;
        if (asset.DailyRound)
            yield return new("D", "بازدید روزانه/هر شیفت", MaintenanceFrequency.Days, 1, 0, "FM-OPS-DAILY", 1, 0, 0, false);
        yield return new("M", "بازرسی ماهانه تخصصی", MaintenanceFrequency.Months, 1, 7, equipmentFormCode, 0, 1, 0, false);
        yield return new("Q", "بازرسی فصلی تخصصی", MaintenanceFrequency.Months, 3, 14, equipmentFormCode, 0, 3, 0, false);
        yield return new("H", "بازرسی شش‌ماهه تخصصی", MaintenanceFrequency.Months, 6, 21, equipmentFormCode, 0, 6, 0, false);
        yield return new("Y", "بازرسی سالانه", MaintenanceFrequency.Years, 1, 30, GetAnnualFormCode(asset), 0, 0, 1, false);
        if (asset.OverhaulReview)
            yield return new("OH", "بازنگری مهندسی اورهال", MaintenanceFrequency.Years, 5, 30, "FM-OVERHAUL", 0, 0, 5, true);
    }

    private static string GetAnnualFormCode(AssetDefinition asset) => asset.FamilyCode switch
    {
        "BOI" => "FM-INSP-BOILER",
        "FLU" => "FM-INSP-PRESSURE",
        "AIR" when asset.TypeCode == "AIR-RECEIVER" => "FM-INSP-PRESSURE",
        "ELEC" => "FM-ELECTRICAL-TEST",
        "INS" => "FM-CALIBRATION",
        "FIR" => "FM-INSP-FIRE",
        "LFT" => "FM-INSP-LIFTING",
        _ => "FM-PM-ANNUAL"
    };

    private static string GetTaskScope(AssetDefinition asset, ReferenceCadence cadence)
    {
        if (cadence.Code == "D")
            return "کنترل اپراتوری قابل مشاهده شامل نشتی، صدا، لرزش محسوس، دما/فشار/سطح و آلارم‌ها؛ بدون بازکردن حفاظ یا ورود به محدوده خطر.";
        return asset.FamilyCode switch
        {
            "ELEC" => "بازبینی محیط، تهویه، آلارم، نشانه داغی و مدارک حفاظتی؛ آزمون برقی فقط با مجوز و فرد صلاحیت‌دار.",
            "GEN" => "کنترل آماده‌به‌کاری، باتری و شارژر، سوخت، نشتی، خنک‌کاری، آزمون عملکردی و ساعت کار طبق OEM.",
            "ROT" => "بازبینی نشتی، یاتاقان، روانکاری، کوپلینگ، پایه، هم‌محوری، لرزش، دما و آمپر متناسب با نوع تجهیز.",
            "AIR" => "کنترل فشار و دما، نشتی، فیلتر و درایر، کندانس، کیفیت هوای خروجی و ساعت کار طبق OEM.",
            "BOI" => "کنترل مدار آب و سوخت، کیفیت آب، سطح/فشار/دما، مشعل، کنترل‌ها و سوابق آزمون؛ آزمون ایمنی فقط توسط مرجع مجاز.",
            "HVAC" => "بازبینی دمای رفت‌وبرگشت، فشار، دبی، کیفیت آب، فن، پمپ، فیلتر، کویل، لرزش و راندمان در بار.",
            "FLU" => "بازرسی نشتی، خوردگی، ساپورت، اتصالات، عایق، ضخامت و وضعیت شیر ایمنی؛ آزمون فشار/NDT فقط با روش مصوب.",
            "WTR" => "کنترل دبی، فشار، کیفیت آب، هدایت الکتریکی، فیلترها، ممبران، تزریق مواد و وضعیت پمپ‌ها.",
            "INS" => "کنترل سلامت سیگنال، آلارم، صحت نمایش، اتصالات، لوپ، کالیبراسیون و سوابق گواهی ابزار.",
            "FIR" => "کنترل آمادگی سامانه، خطا/آلارم، فشار و دسترس‌پذیری؛ آزمون طبق روش مصوب HSE و آتش‌نشانی سایت.",
            "LFT" => "بازبینی ترمز، قلاب، سیم‌بکسل/زنجیر، محدودکننده‌ها، ریل و تغییر شکل؛ آزمون بار فقط توسط فرد صلاحیت‌دار.",
            "CIV" => "بازبینی سازه، پوشش، خوردگی، روشنایی، زهکشی، آب‌بندی، ارت و دسترسی ایمن.",
            _ => "بازبینی وضعیت عمومی تجهیز، عملکرد، علائم خرابی و سوابق."
        };
    }

    private static readonly FamilyDefinition[] FamilyDefinitions =
    [
        new("ELEC", "برق و توزیع انرژی", "ترانس، پست، تابلوهای MV/LV، MCC، UPS، باتری و بانک خازنی."),
        new("GEN", "تولید برق اضطراری", "دیزل‌ژنراتور، ATS، تابلو سنکرون و مخزن سوخت."),
        new("ROT", "تجهیزات دوار و انتقال قدرت", "پمپ، موتور، فن، بلوئر، گیربکس و متعلقات."),
        new("AIR", "هوای فشرده", "کمپرسور، درایر، مخزن هوای فشرده و فیلترها."),
        new("BOI", "بخار و حرارت", "دیگ بخار، مشعل، پمپ تغذیه، سختی‌گیر، کندانس و تله بخار."),
        new("HVAC", "سرمایش و تهویه", "چیلر، برج خنک‌کن، هواساز، فن‌کویل، پمپ و اگزاست."),
        new("FLU", "تجهیزات سیالات و تحت فشار", "مبدل، مخزن، خطوط، شیر اطمینان و شیر کنترل."),
        new("WTR", "آب و فاضلاب", "RO، مخازن، پمپاژ، تزریق شیمیایی و تصفیه پساب."),
        new("INS", "ابزار دقیق و کنترل", "PLC، ترانسمیتر، فلومتر، لوپ و دتکتور گاز."),
        new("FIR", "آتش‌نشانی و حفاظت", "پمپ آتش، اعلام حریق، اسپرینکلر و خاموش‌کننده."),
        new("LFT", "بالابری و جابه‌جایی", "جرثقیل سقفی، بالابر، وینچ و آسانسور صنعتی."),
        new("CIV", "ابنیه و زیرساخت", "درب صنعتی، روشنایی، زهکشی و شبکه اتصال زمین.")
    ];

    private static readonly TypeDefinition[] TypeDefinitions =
    [
        new("ELEC", "POWER-TRANSFORMER", "ترانسفورماتور قدرت/توزیع", "ترانس روغنی یا خشک", [F("ratedPowerKva", "توان نامی (kVA)", "decimal"), F("primaryVoltageKv", "ولتاژ اولیه (kV)", "decimal"), F("secondaryVoltageKv", "ولتاژ ثانویه (kV)", "decimal"), F("coolingClass", "کلاس خنک‌کاری", "text")]),
        new("ELEC", "MV-SWITCHGEAR", "تابلو فشار متوسط", "سوئیچگیر و کلیدهای MV", [F("ratedVoltageKv", "ولتاژ نامی (kV)", "decimal"), F("ratedCurrentA", "جریان نامی (A)", "decimal"), F("shortCircuitKa", "قدرت قطع (kA)", "decimal"), F("breakerTechnology", "فناوری کلید", "enum", "خلأ", "SF6", "سایر")]),
        new("ELEC", "LV-MCC", "تابلو فشار ضعیف و MCC", "تابلو توزیع و کنترل موتور", [F("ratedVoltageV", "ولتاژ نامی (V)", "integer"), F("ratedCurrentA", "جریان نامی (A)", "decimal"), F("shortCircuitKa", "جریان اتصال کوتاه (kA)", "decimal")]),
        new("ELEC", "UPS", "دستگاه UPS", "منبع تغذیه بدون وقفه", [F("ratedPowerKva", "توان نامی (kVA)", "decimal"), F("backupMinutes", "زمان پشتیبانی (دقیقه)", "integer"), F("batteryTechnology", "فناوری باتری", "text")]),
        new("ELEC", "BATTERY-BANK", "بانک باتری", "بانک باتری پشتیبان", [F("batteryCount", "تعداد باتری", "integer"), F("nominalVoltageV", "ولتاژ نامی (V)", "decimal"), F("batteryTechnology", "فناوری", "text")]),
        new("ELEC", "CAPACITOR-BANK", "بانک خازنی", "اصلاح ضریب توان", [F("ratedKvar", "توان راکتیو (kVAr)", "decimal"), F("ratedVoltageV", "ولتاژ نامی (V)", "decimal"), F("stepCount", "تعداد پله", "integer")]),
        new("GEN", "DIESEL-GENERATOR", "دیزل‌ژنراتور", "مجموعه موتور و آلترناتور", [F("ratedPowerKva", "توان (kVA)", "decimal"), F("ratedVoltageV", "ولتاژ (V)", "integer"), F("frequencyHz", "فرکانس (Hz)", "integer"), F("engineHours", "ساعت کارکرد", "decimal")]),
        new("GEN", "ATS", "تابلو انتقال خودکار ATS", "انتقال خودکار برق شهر/ژنراتور", [F("ratedCurrentA", "جریان نامی (A)", "decimal"), F("ratedVoltageV", "ولتاژ (V)", "integer"), F("transferType", "نوع انتقال", "text")]),
        new("GEN", "FUEL-TANK", "مخزن سوخت", "ذخیره‌سازی سوخت ژنراتور", [F("volumeM3", "حجم (m³)", "decimal"), F("fuelType", "نوع سوخت", "text"), F("material", "جنس", "text")]),
        new("ROT", "CENTRIFUGAL-PUMP", "پمپ سانتریفیوژ", "پمپ افقی/عمودی فرایندی یا خدماتی", [F("ratedFlowM3H", "دبی نامی (m³/h)", "decimal"), F("ratedHeadM", "هد (m)", "decimal"), F("motorPowerKw", "توان موتور (kW)", "decimal"), F("sealType", "نوع آب‌بند", "text")]),
        new("ROT", "ELECTRIC-MOTOR", "الکتروموتور", "موتور القایی یا سنکرون", [F("ratedPowerKw", "توان (kW)", "decimal"), F("ratedVoltageV", "ولتاژ (V)", "integer"), F("ratedSpeedRpm", "سرعت (rpm)", "integer"), F("insulationClass", "کلاس عایقی", "text")]),
        new("ROT", "GEARBOX", "گیربکس صنعتی", "گیربکس و کاهنده دور", [F("ratedPowerKw", "توان (kW)", "decimal"), F("ratio", "نسبت تبدیل", "decimal"), F("inputSpeedRpm", "سرعت ورودی (rpm)", "integer"), F("oilGrade", "گرید روغن", "text")]),
        new("ROT", "INDUSTRIAL-FAN", "فن صنعتی", "فن محوری یا سانتریفیوژ", [F("airFlowM3H", "دبی هوا (m³/h)", "decimal"), F("staticPressurePa", "فشار استاتیک (Pa)", "decimal"), F("motorPowerKw", "توان موتور (kW)", "decimal")]),
        new("ROT", "BLOWER", "بلوئر", "بلوئر هوادهی یا خدماتی", [F("airFlowM3H", "دبی (m³/h)", "decimal"), F("dischargePressureBar", "فشار خروجی (bar)", "decimal"), F("motorPowerKw", "توان (kW)", "decimal")]),
        new("AIR", "SCREW-COMPRESSOR", "کمپرسور اسکرو", "کمپرسور هوای فشرده اسکرو؛ بسته PM مرجع در کاتالوگ موجود است.", [FR("capacityM3Min", "ظرفیت نامی (m³/min)", "decimal"), FR("workingPressureBar", "فشار کاری (bar)", "decimal"), FR("motorPowerKw", "توان موتور (kW)", "decimal"), F("oilType", "نوع روغن/سیال روانکار", "text")]),
        new("AIR", "RECIPROCATING-COMPRESSOR", "کمپرسور پیستونی / رفت‌وبرگشتی", "کمپرسور جابه‌جایی مثبت پیستونی؛ برنامه سازنده باید بر اساس مدل و سیکل بار دریافت شود.", [FR("capacityM3Min", "ظرفیت نامی (m³/min)", "decimal"), FR("workingPressureBar", "فشار کاری (bar)", "decimal"), FR("motorPowerKw", "توان موتور (kW)", "decimal"), F("numberOfStages", "تعداد مراحل تراکم", "integer"), F("lubricationType", "نوع روانکاری", "text")]),
        new("AIR", "CENTRIFUGAL-COMPRESSOR", "کمپرسور سانتریفیوژ", "کمپرسور دینامیکی گریز از مرکز؛ برنامه سازنده باید با منحنی عملکرد و شرایط فرایندی تطبیق شود.", [FR("capacityM3Min", "ظرفیت نامی (m³/min)", "decimal"), FR("workingPressureBar", "فشار خروجی/کاری (bar)", "decimal"), FR("motorPowerKw", "توان موتور (kW)", "decimal"), F("ratedSpeedRpm", "سرعت نامی (rpm)", "integer"), F("numberOfStages", "تعداد مراحل تراکم", "integer")]),
        new("AIR", "AIR-DRYER", "درایر هوای فشرده", "درایر جذبی یا تبریدی", [F("dryerTechnology", "فناوری", "text"), F("ratedFlowM3Min", "دبی نامی (m³/min)", "decimal"), F("pressureDewPointC", "نقطه شبنم فشاری (°C)", "decimal")]),
        new("AIR", "AIR-RECEIVER", "مخزن هوای فشرده", "رسیور هوای فشرده", [F("volumeM3", "حجم (m³)", "decimal"), F("designPressureBar", "فشار طراحی (bar)", "decimal"), F("designTemperatureC", "دمای طراحی (°C)", "decimal")]),
        new("AIR", "LINE-FILTER", "فیلتر خط هوای فشرده", "فیلتر ذرات/روغن/رطوبت", [F("filterGrade", "کلاس فیلتراسیون", "text"), F("ratedFlowM3Min", "دبی نامی (m³/min)", "decimal"), F("maxDifferentialPressureBar", "حد اختلاف فشار (bar)", "decimal")]),
        new("BOI", "STEAM-BOILER", "دیگ بخار", "دیگ فایرتیوب یا واترتیوب", [F("boilerTechnology", "نوع دیگ", "text"), F("steamCapacityKgH", "ظرفیت بخار (kg/h)", "decimal"), F("designPressureBar", "فشار طراحی (bar)", "decimal"), F("fuelType", "نوع سوخت", "text")]),
        new("BOI", "BURNER", "مشعل", "مشعل گازسوز یا دوگانه‌سوز", [F("fuelType", "نوع سوخت", "text"), F("thermalPowerKw", "توان حرارتی (kW)", "decimal")]),
        new("BOI", "FEEDWATER-PUMP", "پمپ تغذیه دیگ", "پمپ آب تغذیه بویلر", [F("ratedFlowM3H", "دبی (m³/h)", "decimal"), F("ratedHeadM", "هد (m)", "decimal"), F("motorPowerKw", "توان (kW)", "decimal")]),
        new("BOI", "WATER-SOFTENER", "سختی‌گیر آب", "واحد تبادل یونی و احیا", [F("capacityM3H", "ظرفیت (m³/h)", "decimal"), F("resinVolumeL", "حجم رزین (L)", "decimal"), F("regenerationType", "نوع احیا", "text")]),
        new("BOI", "CONDENSATE-TANK", "مخزن کندانس", "مخزن جمع‌آوری کندانس", [F("volumeM3", "حجم (m³)", "decimal"), F("designPressureBar", "فشار طراحی (bar)", "decimal"), F("material", "جنس", "text")]),
        new("BOI", "STEAM-TRAP", "تله بخار", "تله بخار ترمودینامیکی/شناوری/ترموستاتیک", [F("trapTechnology", "فناوری", "text"), F("connectionSize", "سایز اتصال", "text"), F("designPressureBar", "فشار طراحی (bar)", "decimal")]),
        new("HVAC", "CHILLER", "چیلر", "چیلر تراکمی یا جذبی", [F("chillerTechnology", "نوع چیلر", "text"), F("coolingCapacityKw", "ظرفیت سرمایش (kW)", "decimal"), F("refrigerant", "مبرد", "text")]),
        new("HVAC", "COOLING-TOWER", "برج خنک‌کننده", "برج مدار باز یا بسته", [F("waterFlowM3H", "دبی آب (m³/h)", "decimal"), F("fanMotorPowerKw", "توان فن (kW)", "decimal"), F("towerTechnology", "نوع برج", "text")]),
        new("HVAC", "AHU", "هواساز", "Air Handling Unit", [F("airFlowM3H", "دبی هوا (m³/h)", "decimal"), F("filterClass", "کلاس فیلتر", "text"), F("fanPowerKw", "توان فن (kW)", "decimal")]),
        new("HVAC", "FAN-COIL", "فن‌کویل", "واحد فن‌کویل", [F("coolingCapacityKw", "ظرفیت سرمایش (kW)", "decimal"), F("heatingCapacityKw", "ظرفیت گرمایش (kW)", "decimal"), F("fanSpeedCount", "تعداد دور فن", "integer")]),
        new("HVAC", "HVAC-PUMP", "پمپ مدار تهویه", "پمپ آب سرد/گرم/کندانسور", [F("ratedFlowM3H", "دبی (m³/h)", "decimal"), F("ratedHeadM", "هد (m)", "decimal"), F("motorPowerKw", "توان (kW)", "decimal")]),
        new("HVAC", "EXHAUST-FAN", "فن تخلیه", "اگزاست فن و تهویه موضعی", [F("airFlowM3H", "دبی (m³/h)", "decimal"), F("motorPowerKw", "توان (kW)", "decimal"), F("fanTechnology", "نوع فن", "text")]),
        new("FLU", "HEAT-EXCHANGER", "مبدل حرارتی", "مبدل پوسته و لوله یا صفحه‌ای", [F("exchangerTechnology", "نوع مبدل", "text"), F("heatTransferAreaM2", "سطح انتقال حرارت (m²)", "decimal"), F("designPressureBar", "فشار طراحی (bar)", "decimal")]),
        new("FLU", "PRESSURE-VESSEL", "مخزن تحت فشار", "مخزن فرایندی یا ذخیره‌سازی", [F("volumeM3", "حجم (m³)", "decimal"), F("designPressureBar", "فشار طراحی (bar)", "decimal"), F("designTemperatureC", "دمای طراحی (°C)", "decimal"), F("designCode", "کد طراحی", "text")]),
        new("FLU", "SAFETY-VALVE", "شیر اطمینان", "شیر ایمنی فشار", [F("setPressureBar", "فشار تنظیم (bar)", "decimal"), F("orifice", "سایز اوریفیس", "text"), F("lastTestDate", "تاریخ آخرین آزمون", "date")]),
        new("FLU", "PROCESS-PIPING", "خط لوله فرایندی", "خط لوله و متعلقات", [F("nominalDiameter", "قطر اسمی", "text"), F("material", "جنس", "text"), F("designPressureBar", "فشار طراحی (bar)", "decimal")]),
        new("FLU", "CONTROL-VALVE", "شیر کنترلی", "Control valve و اکچویتور", [F("valveSize", "سایز شیر", "text"), F("valveType", "نوع شیر", "text"), F("actuatorType", "نوع اکچویتور", "text")]),
        new("WTR", "REVERSE-OSMOSIS", "پکیج اسمز معکوس RO", "تصفیه آب غشایی", [F("capacityM3H", "ظرفیت (m³/h)", "decimal"), F("membraneStageCount", "تعداد استیج", "integer"), F("normalConductivityUsCm", "هدایت الکتریکی (µS/cm)", "decimal")]),
        new("WTR", "RAW-WATER-PUMP", "پمپ آب خام", "پمپ انتقال آب خام", [F("ratedFlowM3H", "دبی (m³/h)", "decimal"), F("ratedHeadM", "هد (m)", "decimal"), F("motorPowerKw", "توان (kW)", "decimal")]),
        new("WTR", "WATER-TANK", "مخزن ذخیره آب", "مخزن آب خام/آشامیدنی/آتش‌نشانی", [F("volumeM3", "حجم (m³)", "decimal"), F("material", "جنس", "text"), F("tankService", "کاربری", "text")]),
        new("WTR", "CHEMICAL-DOSING", "اسکید تزریق مواد شیمیایی", "پمپ تزریق و مخزن مواد", [F("chemicalName", "نام ماده", "text"), F("dosingRateLh", "دبی تزریق (L/h)", "decimal"), F("tankVolumeL", "حجم مخزن (L)", "decimal")]),
        new("WTR", "WASTEWATER-PACKAGE", "پکیج تصفیه فاضلاب", "واحد تصفیه پساب و لجن", [F("capacityM3Day", "ظرفیت (m³/day)", "decimal"), F("processType", "فرایند", "text"), F("blowerPowerKw", "توان بلوئر (kW)", "decimal")]),
        new("INS", "PLC-PANEL", "تابلو PLC", "کنترلر منطقی برنامه‌پذیر و I/O", [F("controllerModel", "مدل کنترلر", "text"), F("ioCount", "تعداد I/O", "integer"), F("networkProtocol", "پروتکل شبکه", "text")]),
        new("INS", "PRESSURE-TRANSMITTER", "ترانسمیتر فشار", "ابزار اندازه‌گیری فشار", [F("measurementRange", "محدوده اندازه‌گیری", "text"), F("outputSignal", "سیگنال خروجی", "text"), F("accuracyPercent", "دقت (%)", "decimal")]),
        new("INS", "FLOW-METER", "فلومتر", "دبی‌سنج خطی", [F("measurementTechnology", "فناوری اندازه‌گیری", "text"), F("nominalDiameter", "قطر اسمی", "text"), F("outputSignal", "خروجی", "text")]),
        new("INS", "INSTRUMENT-LOOP", "لوپ ابزار دقیق", "لوپ اندازه‌گیری و کنترل", [F("loopNumber", "شماره لوپ", "text"), F("signalType", "نوع سیگنال", "text"), F("loopFunction", "کارکرد", "text")]),
        new("INS", "GAS-DETECTOR", "دتکتور گاز", "آشکارساز ثابت گاز", [F("detectedGas", "گاز هدف", "text"), F("measurementRange", "محدوده", "text"), F("calibrationGas", "گاز کالیبراسیون", "text")]),
        new("FIR", "FIRE-PUMP", "پمپ آتش‌نشانی", "پمپ اصلی/رزرو/جوکی", [F("pumpRole", "نقش پمپ", "text"), F("ratedFlowM3H", "دبی (m³/h)", "decimal"), F("ratedHeadM", "هد (m)", "decimal"), F("driverType", "محرک", "text")]),
        new("FIR", "FIRE-ALARM-PANEL", "مرکز کنترل اعلام حریق", "پنل مرکزی اعلام حریق", [F("zoneCount", "تعداد زون", "integer"), F("loopCount", "تعداد لوپ", "integer"), F("panelTechnology", "فناوری", "text")]),
        new("FIR", "SPRINKLER-SYSTEM", "شبکه اسپرینکلر", "شبکه آب‌پاش خودکار", [F("zoneCount", "تعداد زون", "integer"), F("designDensity", "چگالی طراحی", "text"), F("waterSupply", "منبع آب", "text")]),
        new("FIR", "FIRE-EXTINGUISHER", "خاموش‌کننده آتش‌نشانی", "خاموش‌کننده دستی و چرخ‌دار", [F("extinguisherAgent", "عامل اطفا", "text"), F("agentCapacityKg", "ظرفیت (kg)", "decimal"), F("lastInspectionDate", "آخرین بازرسی", "date")]),
        new("LFT", "OVERHEAD-CRANE", "جرثقیل سقفی", "جرثقیل تک‌پل/دوپل", [F("ratedCapacityTon", "ظرفیت (تن)", "decimal"), F("spanM", "دهانه (m)", "decimal"), F("liftingHeightM", "ارتفاع بالابری (m)", "decimal"), F("craneClass", "کلاس کاری", "text")]),
        new("LFT", "HOIST", "بالابر/وینچ", "بالابر زنجیری/سیمی", [F("ratedCapacityTon", "ظرفیت (تن)", "decimal"), F("liftingHeightM", "ارتفاع (m)", "decimal"), F("driveType", "نوع محرک", "text")]),
        new("LFT", "INDUSTRIAL-ELEVATOR", "آسانسور صنعتی", "آسانسور نفر/بار", [F("ratedLoadKg", "ظرفیت (kg)", "integer"), F("ratedSpeedMs", "سرعت (m/s)", "decimal"), F("servedFloors", "تعداد توقف", "integer")]),
        new("CIV", "INDUSTRIAL-DOOR", "درب صنعتی", "درب سریع/سکشنال/کشویی", [F("doorTechnology", "نوع درب", "text"), F("openingWidthM", "عرض (m)", "decimal"), F("openingHeightM", "ارتفاع (m)", "decimal")]),
        new("CIV", "INDUSTRIAL-LIGHTING", "سامانه روشنایی صنعتی", "روشنایی سالن و محوطه", [F("fixtureCount", "تعداد چراغ", "integer"), F("supplyVoltageV", "ولتاژ (V)", "integer"), F("emergencyCircuit", "مدار اضطراری دارد", "boolean")]),
        new("CIV", "ROOF-DRAINAGE", "سامانه زهکشی و آبرو", "آبرو، ناودان و کف‌شور صنعتی", [F("drainCount", "تعداد آبرو", "integer"), F("roofAreaM2", "مساحت بام (m²)", "decimal")]),
        new("CIV", "EARTHING-GRID", "شبکه اتصال زمین", "ارت حفاظتی و هم‌بندی", [F("earthPitCount", "تعداد چاه/الکترود", "integer"), F("targetResistanceOhm", "حد هدف مقاومت (Ω)", "decimal"), F("lastTestDate", "تاریخ آخرین آزمون", "date")])
    ];

    private static readonly AssetDefinition[] AssetDefinitions =
    [
        A("ELEC","POWER-TRANSFORMER","TX-001","ترانسفورماتور اصلی پست برق","ELEC-SUB","پست و توزیع برق",AssetCriticality.Critical,true,true),
        A("ELEC","MV-SWITCHGEAR","SW-MV-001","تابلو سلول‌های فشار متوسط","ELEC-SUB","پست و توزیع برق",AssetCriticality.Critical,true,true),
        A("ELEC","LV-MCC","MCC-001","تابلو MCC سالن تأسیسات","ELEC-MCC","توزیع فشار ضعیف",AssetCriticality.High,true,true),
        A("ELEC","UPS","UPS-001","UPS کنترل و ابزار دقیق","ELEC-UPS","برق بدون وقفه",AssetCriticality.Critical,true,true),
        A("ELEC","BATTERY-BANK","BAT-001","بانک باتری UPS","ELEC-UPS","برق بدون وقفه",AssetCriticality.High,false,false),
        A("ELEC","CAPACITOR-BANK","CAP-001","بانک خازنی اصلاح ضریب توان","ELEC-MCC","توزیع فشار ضعیف",AssetCriticality.Medium,false,false),
        A("GEN","DIESEL-GENERATOR","GEN-001","دیزل‌ژنراتور اضطراری شماره ۱","GEN-ROOM","اتاق مولد اضطراری",AssetCriticality.Critical,true,true),
        A("GEN","ATS","ATS-001","تابلو انتقال خودکار برق","GEN-ROOM","اتاق مولد اضطراری",AssetCriticality.Critical,true,false),
        A("GEN","FUEL-TANK","FUEL-001","مخزن ذخیره سوخت ژنراتور","GEN-ROOM","اتاق مولد اضطراری",AssetCriticality.High,false,false),
        A("ROT","CENTRIFUGAL-PUMP","P-CHW-001","پمپ اصلی مدار آب سرد","HVAC-MECH","موتورخانه سرمایش",AssetCriticality.High,true,true),
        A("ROT","CENTRIFUGAL-PUMP","P-CW-001","پمپ مدار آب برج خنک‌کن","HVAC-MECH","موتورخانه سرمایش",AssetCriticality.High,true,true),
        A("ROT","CENTRIFUGAL-PUMP","P-RAW-001","پمپ انتقال آب خام","WTR-ROOM","تصفیه و انتقال آب",AssetCriticality.High,true,true),
        A("ROT","ELECTRIC-MOTOR","M-001","الکتروموتور رزرو خط خدماتی","MECH-ROOM","تجهیزات مکانیکی عمومی",AssetCriticality.Medium,false,true),
        A("ROT","GEARBOX","GB-001","گیربکس فن خنک‌کننده","HVAC-MECH","موتورخانه سرمایش",AssetCriticality.Medium,false,true),
        A("ROT","INDUSTRIAL-FAN","FAN-001","فن تهویه سالن تأسیسات","MECH-ROOM","تجهیزات مکانیکی عمومی",AssetCriticality.High,true,true),
        A("ROT","BLOWER","BLOW-001","بلوئر هوادهی تصفیه‌خانه","WTR-ROOM","تصفیه و انتقال آب",AssetCriticality.High,true,true),
        A("AIR","SCREW-COMPRESSOR","AC-001","کمپرسور اسکرو هوای ابزار دقیق","AIR-ROOM","ایستگاه هوای فشرده",AssetCriticality.Critical,true,true),
        A("AIR","SCREW-COMPRESSOR","AC-002","کمپرسور اسکرو رزرو","AIR-ROOM","ایستگاه هوای فشرده",AssetCriticality.High,true,true),
        A("AIR","AIR-DRYER","DRY-001","درایر هوای فشرده","AIR-ROOM","ایستگاه هوای فشرده",AssetCriticality.High,true,true),
        A("AIR","AIR-RECEIVER","AR-001","مخزن هوای فشرده","AIR-ROOM","ایستگاه هوای فشرده",AssetCriticality.High,true,false),
        A("AIR","LINE-FILTER","FLT-001","فیلتر اصلی خط هوای فشرده","AIR-ROOM","ایستگاه هوای فشرده",AssetCriticality.Medium,false,false),
        A("BOI","STEAM-BOILER","BLR-001","دیگ بخار شماره ۱","BOILER-HOUSE","موتورخانه بخار",AssetCriticality.Critical,true,true),
        A("BOI","BURNER","BNR-001","مشعل دیگ بخار شماره ۱","BOILER-HOUSE","موتورخانه بخار",AssetCriticality.Critical,true,true),
        A("BOI","FEEDWATER-PUMP","BFP-001","پمپ تغذیه دیگ بخار","BOILER-HOUSE","موتورخانه بخار",AssetCriticality.Critical,true,true),
        A("BOI","WATER-SOFTENER","WSF-001","سختی‌گیر آب تغذیه","BOILER-HOUSE","موتورخانه بخار",AssetCriticality.High,true,false),
        A("BOI","CONDENSATE-TANK","CNT-001","مخزن جمع‌آوری کندانس","BOILER-HOUSE","موتورخانه بخار",AssetCriticality.Medium,false,false),
        A("BOI","STEAM-TRAP","ST-001","مجموعه تله‌های بخار خط اصلی","BOILER-HOUSE","موتورخانه بخار",AssetCriticality.High,false,false),
        A("HVAC","CHILLER","CH-001","چیلر اصلی کارخانه","HVAC-MECH","موتورخانه سرمایش",AssetCriticality.Critical,true,true),
        A("HVAC","COOLING-TOWER","CTWR-001","برج خنک‌کننده شماره ۱","HVAC-ROOF","بام و برج خنک‌کننده",AssetCriticality.High,true,true),
        A("HVAC","AHU","AHU-001","هواساز سالن تولید","HVAC-AHU","تهویه سالن‌ها",AssetCriticality.High,true,true),
        A("HVAC","AHU","AHU-002","هواساز ساختمان اداری","HVAC-AHU","تهویه سالن‌ها",AssetCriticality.Medium,false,false),
        A("HVAC","FAN-COIL","FCU-001","فن‌کویل اتاق کنترل","HVAC-AHU","تهویه سالن‌ها",AssetCriticality.High,false,false),
        A("HVAC","HVAC-PUMP","P-HVAC-001","پمپ مدار تهویه","HVAC-MECH","موتورخانه سرمایش",AssetCriticality.High,true,true),
        A("HVAC","EXHAUST-FAN","EF-001","اگزاست فن موضعی","HVAC-AHU","تهویه سالن‌ها",AssetCriticality.High,true,true),
        A("FLU","HEAT-EXCHANGER","HX-001","مبدل حرارتی مدار خدماتی","PROCESS-UTIL","سیستم‌های سیالات و انتقال حرارت",AssetCriticality.High,false,true),
        A("FLU","PRESSURE-VESSEL","PV-001","مخزن تحت فشار فرایندی","PROCESS-UTIL","سیستم‌های سیالات و انتقال حرارت",AssetCriticality.Critical,true,true),
        A("FLU","SAFETY-VALVE","PSV-001","شیر اطمینان مخزن تحت فشار","PROCESS-UTIL","سیستم‌های سیالات و انتقال حرارت",AssetCriticality.Critical,false,false),
        A("FLU","PROCESS-PIPING","LINE-001","هدر اصلی آب و بخار خدماتی","PROCESS-UTIL","سیستم‌های سیالات و انتقال حرارت",AssetCriticality.High,false,true),
        A("FLU","CONTROL-VALVE","CV-001","شیر کنترلی آب سرد","PROCESS-UTIL","سیستم‌های سیالات و انتقال حرارت",AssetCriticality.High,false,true),
        A("WTR","REVERSE-OSMOSIS","RO-001","پکیج اسمز معکوس آب خدماتی","WTR-ROOM","تصفیه و انتقال آب",AssetCriticality.High,true,true),
        A("WTR","WATER-TANK","WT-001","مخزن ذخیره آب خام","WTR-ROOM","تصفیه و انتقال آب",AssetCriticality.High,true,false),
        A("WTR","CHEMICAL-DOSING","CD-001","اسکید تزریق مواد شیمیایی","WTR-ROOM","تصفیه و انتقال آب",AssetCriticality.High,true,true),
        A("WTR","WASTEWATER-PACKAGE","WWTP-001","پکیج تصفیه پساب","WTR-ROOM","تصفیه و انتقال آب",AssetCriticality.High,true,true),
        A("INS","PLC-PANEL","PLC-001","تابلو کنترل PLC موتورخانه","CONTROL-ROOM","کنترل و ابزار دقیق",AssetCriticality.Critical,true,true),
        A("INS","PRESSURE-TRANSMITTER","PT-001","ترانسمیتر فشار هدر هوای فشرده","CONTROL-ROOM","کنترل و ابزار دقیق",AssetCriticality.High,false,false),
        A("INS","FLOW-METER","FM-001","فلومتر خط آب اصلی","CONTROL-ROOM","کنترل و ابزار دقیق",AssetCriticality.High,false,false),
        A("INS","INSTRUMENT-LOOP","LOOP-001","لوپ کنترل فشار دیگ","CONTROL-ROOM","کنترل و ابزار دقیق",AssetCriticality.Critical,true,true),
        A("INS","GAS-DETECTOR","GD-001","دتکتور گاز موتورخانه","CONTROL-ROOM","کنترل و ابزار دقیق",AssetCriticality.Critical,true,false),
        A("FIR","FIRE-PUMP","FP-001","پمپ اصلی آتش‌نشانی","FIRE-PUMP-ROOM","اتاق پمپ آتش‌نشانی",AssetCriticality.Critical,true,true),
        A("FIR","FIRE-PUMP","JP-001","جوکی‌پمپ شبکه آتش‌نشانی","FIRE-PUMP-ROOM","اتاق پمپ آتش‌نشانی",AssetCriticality.Critical,true,false),
        A("FIR","FIRE-ALARM-PANEL","FAP-001","مرکز کنترل اعلام حریق","FIRE-CONTROL","سامانه اعلام حریق",AssetCriticality.Critical,true,true),
        A("FIR","SPRINKLER-SYSTEM","SPK-001","شبکه اسپرینکلر و رایزرها","FIRE-CONTROL","سامانه اعلام حریق",AssetCriticality.Critical,false,true),
        A("FIR","FIRE-EXTINGUISHER","EXT-001","ایستگاه خاموش‌کننده‌های دستی","FIRE-CONTROL","سامانه اعلام حریق",AssetCriticality.High,false,false),
        A("LFT","OVERHEAD-CRANE","CR-001","جرثقیل سقفی سالن تعمیرگاه","LIFTING-AREA","تجهیزات بالابری و جابه‌جایی",AssetCriticality.High,true,true),
        A("LFT","HOIST","HOIST-001","بالابر زنجیری تعمیرگاه","LIFTING-AREA","تجهیزات بالابری و جابه‌جایی",AssetCriticality.Medium,true,false),
        A("LFT","INDUSTRIAL-ELEVATOR","ELV-001","آسانسور صنعتی حمل بار","LIFTING-AREA","تجهیزات بالابری و جابه‌جایی",AssetCriticality.High,true,true),
        A("CIV","INDUSTRIAL-DOOR","DOOR-001","درب سکشنال سالن تولید","CIVIL-INFRA","ابنیه و زیرساخت",AssetCriticality.Medium,false,false),
        A("CIV","INDUSTRIAL-LIGHTING","LUX-001","سامانه روشنایی صنعتی سالن","CIVIL-INFRA","ابنیه و زیرساخت",AssetCriticality.High,false,false),
        A("CIV","ROOF-DRAINAGE","DRAIN-001","سامانه آبرو و زهکشی بام","CIVIL-INFRA","ابنیه و زیرساخت",AssetCriticality.Medium,false,false),
        A("CIV","EARTHING-GRID","EARTH-001","شبکه اتصال زمین کارخانه","CIVIL-INFRA","ابنیه و زیرساخت",AssetCriticality.Critical,false,true)
    ];

    private static readonly FormDefinition[] FormDefinitions =
    [
        new("FM-OPS-DAILY", "فرم بازدید روزانه/هر شیفت اپراتور", "operation", "بازدیدهای مجاز اپراتوری؛ بدون بازکردن حفاظ یا کار تعمیراتی پرخطر.", [
            FF("result","نتیجه بازدید","enum",true,"مطلوب","نیازمند اقدام","نامنطبق"),
            FF("leakage","وضعیت نشتی","enum",true,"بدون نشتی","نشتی مشاهده شد","قابل ارزیابی نیست"),
            FF("noiseVibration","صدا/لرزش غیرعادی","enum",true,"خیر","بله","قابل ارزیابی نیست"),
            FF("temperature","دمای اندازه‌گیری‌شده (°C)","decimal",false),
            FF("pressure","فشار اندازه‌گیری‌شده همراه واحد","text",false),
            FF("alarmStatus","وضعیت آلارم","enum",true,"بدون آلارم","آلارم فعال"),
            FF("actionRequired","نیاز به اقدام اصلاحی","boolean",true),
            FF("remarks","شرح مشاهده و ارجاع","text",false)
        ]),
        new("FM-PM-MONTHLY", "چک‌لیست نگهداری ماهانه", "maintenance", "چک‌لیست عمومی؛ مراحل تجهیزمحور باید با OEM تطبیق داده شود.", [
            FF("condition","وضعیت عمومی تجهیز","enum",true,"مطلوب","نیازمند اقدام","نامنطبق"),
            FF("cleanliness","نظافت و آلودگی","enum",true,"مطلوب","نیازمند نظافت"),
            FF("leakage","نشتی/خوردگی/شل‌شدگی","enum",true,"مشاهده نشد","مشاهده شد"),
            FF("measurements","مقادیر و واحدهای اندازه‌گیری","text",false),
            FF("lubrication","وضعیت روانکاری در صورت کاربرد","text",false),
            FF("parts","قطعات و مواد مصرفی","text",false),
            FF("inspector","نام اجراکننده و تأیید","text",true)
        ]),
        new("FM-PM-QUARTERLY", "فرم بازرسی فصلی و تحلیل روند", "inspection", "ثبت روند عملکرد و تغییرات نسبت به خط مبنا.", [
            FF("baseline","خط مبنا/مقدار مرجع و منبع","text",true),
            FF("readings","قرائت فعلی همراه واحد","text",true),
            FF("trend","نتیجه تحلیل روند","enum",true,"پایدار","رو به وخامت","نیازمند بررسی"),
            FF("method","روش اندازه‌گیری و ابزار","text",false),
            FF("findings","یافته‌ها و توصیه","text",true),
            FF("reviewer","بازبین فنی","text",true)
        ]),
        new("FM-PM-6M", "چک‌لیست سرویس شش‌ماهه", "maintenance", "سرویس عمیق‌تر و آزمون منتخب؛ فقط طبق مدل و دستورالعمل معتبر تجهیز.", [
            FF("scope","دامنه سرویس مصوب","text",true),
            FF("isolation","وضعیت ایزولاسیون/مجوز کار","enum",true,"تأیید شد","نیازمند تکمیل","کار متوقف شد"),
            FF("parts","قطعات و مواد مصرف‌شده","text",false),
            FF("testResults","نتایج آزمون و مقادیر واقعی","text",true),
            FF("deviations","انحراف از دستورالعمل و علت","text",false),
            FF("approval","تأیید مسئول فنی","text",true)
        ]),
        new("FM-PM-ANNUAL", "گزارش بازرسی و سرویس سالانه", "inspection", "بازرسی داخلی سالانه؛ بازرسی قانونی جداگانه ثبت شود.", [
            FF("scope","دامنه بازرسی و مرجع","text",true),
            FF("result","نتیجه","enum",true,"مطلوب","مشروط","نامنطبق"),
            FF("measurements","اندازه‌گیری‌ها و واحدها","text",false),
            FF("certificates","شماره گواهی‌ها و گزارش‌ها","text",false),
            FF("nextDueDate","موعد بعدی بر اساس مرجع تأییدشده","date",false),
            FF("recommendations","اقدام پیشنهادی و اولویت","text",true),
            FF("approval","تأیید مسئول فنی","text",true)
        ]),
        new("FM-INSP-PRESSURE", "گزارش بازرسی تجهیزات تحت فشار", "statutory-inspection", "برای ثبت گزارش مرجع صلاحیت‌دار؛ جایگزین گواهی رسمی یا تعیین دوره قانونی نیست.", [
            FF("designCode","کد طراحی و مشخصات پلاک","text",true),
            FF("inspectionBody","نام شرکت/بازرس ذی‌صلاح","text",true),
            FF("credential","شماره صلاحیت/مجوز بازرس","text",true),
            FF("method","روش بازرسی و NDT","text",true),
            FF("thickness","نتایج ضخامت‌سنجی/آزمون","text",false),
            FF("reliefCertificate","گواهی شیر اطمینان","text",false),
            FF("reportNumber","شماره گزارش رسمی","text",true),
            FF("legalNextDue","موعد بعدی طبق گزارش/مرجع جاری","date",true),
            FF("acceptance","نتیجه پذیرش","enum",true,"مجاز طبق گزارش","مشروط","ممنوع/خارج از سرویس")
        ]),
        new("FM-INSP-BOILER", "گزارش بازرسی دیگ و موتورخانه", "statutory-inspection", "نوع دیگ، مرجع و ویرایش آیین‌نامه در هر سایت جداگانه ثبت شود.", [
            FF("boilerType","نوع دیگ","enum",true,"آب گرم","آب داغ","بخار"),
            FF("standard","شماره و ویرایش استاندارد/آیین‌نامه","text",true),
            FF("authority","بازرس/مرجع ذی‌صلاح","text",true),
            FF("combustion","نتایج آزمون احتراق","text",false),
            FF("safetyDevices","نتیجه آزمون تجهیزات ایمنی","text",true),
            FF("waterTreatment","وضعیت تصفیه و کیفیت آب","text",true),
            FF("report","شماره گزارش و گواهی","text",true),
            FF("nextInspectionDate","موعد بعدی تعیین‌شده توسط مرجع","date",true)
        ]),
        new("FM-ELECTRICAL-TEST", "فرم آزمون و بازرسی تجهیزات برقی", "inspection", "آزمون فقط با ایزولاسیون، مجوز و صلاحیت لازم؛ حدود از استاندارد و سازنده اخذ شود.", [
            FF("voltage","سطح ولتاژ و پلاک","text",true),
            FF("testType","نوع آزمون","text",true),
            FF("instrument","شناسه ابزار و اعتبار کالیبراسیون","text",true),
            FF("values","مقادیر واقعی و واحدها","text",true),
            FF("limit","حد پذیرش و مرجع","text",true),
            FF("result","نتیجه","enum",true,"مطلوب","مشروط","نامنطبق"),
            FF("authorizedPerson","فرد صلاحیت‌دار","text",true)
        ]),
        new("FM-CALIBRATION", "فرم کالیبراسیون و ردیابی ابزار", "calibration", "ثبت مرجع کالیبراسیون، گواهی، عدم قطعیت و ردیابی.", [
            FF("instrumentId","شناسه/شماره سریال ابزار","text",true),
            FF("range","محدوده و واحد","text",true),
            FF("reference","استاندارد/مرجع کالیبراسیون","text",true),
            FF("certificate","شماره گواهی","text",true),
            FF("asFound","نتیجه قبل از تنظیم","text",true),
            FF("asLeft","نتیجه پس از تنظیم","text",true),
            FF("uncertainty","عدم قطعیت/دقت","text",false),
            FF("nextDue","موعد بعدی مصوب","date",true)
        ]),
        new("FM-LOTO", "فرم مجوز کار و قفل‌گذاری/برچسب‌گذاری", "safety", "فرم کمکی کنترل انرژی؛ مطابق روش اجرایی مصوب HSE سایت تکمیل شود.", [
            FF("scope","شرح کار و محدوده","text",true),
            FF("energySources","منابع انرژی شناسایی‌شده","text",true),
            FF("isolationPoints","نقاط ایزولاسیون","text",true),
            FF("locks","شماره قفل‌ها و برچسب‌ها","text",true),
            FF("zeroEnergy","تأیید بی‌انرژی بودن","enum",true,"تأیید شد","تأیید نشد — توقف کار"),
            FF("permit","شماره مجوز کار","text",true),
            FF("issuer","صادرکننده مجوز","text",true),
            FF("receiver","تحویل‌گیرنده/سرپرست کار","text",true)
        ]),
        new("FM-OVERHAUL", "پرونده فنی اورهال و بازگشت به سرویس", "overhaul", "ثبت دامنه، قطعات، اندازه‌گیری، کنترل کیفیت و تحویل نهایی.", [
            FF("scope","دامنه و دلیل اورهال","text",true),
            FF("asFound","وضعیت تجهیز قبل از بازکردن","text",true),
            FF("measurements","اندازه‌گیری‌ها و نتایج NDT","text",true),
            FF("parts","قطعات تعمیر/تعویض‌شده و شماره فنی","text",true),
            FF("assembly","کنترل مونتاژ، لقی، هم‌محوری و گشتاورها","text",true),
            FF("testRun","نتیجه آزمون عملکردی/راه‌اندازی","text",true),
            FF("asLeft","وضعیت نهایی و محدودیت‌های بهره‌برداری","text",true),
            FF("quality","تأیید کنترل کیفیت","text",true),
            FF("handover","تحویل بهره‌برداری و امضاها","text",true)
        ]),
        new("FM-FAILURE", "گزارش خرابی، توقف و تحلیل علت ریشه‌ای", "reliability", "ساختار ثبت خرابی با الگوبرداری از داده قابلیت اطمینان ISO 14224؛ در صنایع دیگر تطبیق لازم است.", [
            FF("failureMode","حالت خرابی","text",true),
            FF("cause","علت/مکانیزم خرابی","text",false),
            FF("effect","پیامد ایمنی/تولید/کیفیت/محیط‌زیست","text",true),
            FF("downtimeMinutes","مدت توقف (دقیقه)","integer",true),
            FF("repair","اقدام اصلاحی و قطعات مصرفی","text",true),
            FF("rootCause","نتیجه تحلیل علت ریشه‌ای","text",false),
            FF("lessons","اقدام پیشگیرانه و درس‌آموخته","text",false)
        ]),
        new("FM-INSP-FIRE", "گزارش آزمون و بازرسی سامانه‌های حریق", "statutory-inspection", "ثبت آزمون و بازرسی توسط فرد/مرجع صلاحیت‌دار طبق روش مصوب سایت و ضوابط مرجع آتش‌نشانی؛ این فرم جایگزین تأییدیه رسمی نیست.", [
            FF("systemType","نوع سامانه","enum",true,"اعلام حریق","پمپ و شبکه آب آتش‌نشانی","اسپرینکلر","خاموش‌کننده"),
            FF("testProcedure","روش و نسخه دستورالعمل آزمون","text",true),
            FF("alarmAndFaults","وضعیت آلارم‌ها و خطاها","text",true),
            FF("pressureAndFlow","فشار/دبی اندازه‌گیری‌شده و واحد","text",false),
            FF("functionalTest","نتیجه آزمون عملکردی و محدودیت‌ها","text",true),
            FF("authorityReport","مرجع، شماره گزارش/گواهی و موعد تأییدشده","text",false),
            FF("acceptance","نتیجه","enum",true,"مطلوب","مشروط","نامنطبق/خارج از سرویس"),
            FF("authorizedInspector","بازرس/اجراکننده صلاحیت‌دار","text",true)
        ]),
        new("FM-INSP-LIFTING", "گزارش بازرسی و آزمون تجهیزات بالابری", "statutory-inspection", "بازرسی ترمز، قلاب، زنجیر/سیم‌بکسل، محدودکننده‌ها و سوابق آزمون؛ آزمون بار و صدور گواهی فقط توسط مرجع و فرد صلاحیت‌دار طبق ضوابط جاری.", [
            FF("equipmentType","نوع تجهیز بالابری","text",true),
            FF("ratedCapacity","ظرفیت نامی و واحد","text",true),
            FF("hookRopeChain","نتیجه بازرسی قلاب/سیم‌بکسل/زنجیر","text",true),
            FF("brakeAndLimitSwitches","نتیجه آزمون ترمز و محدودکننده‌ها","text",true),
            FF("loadTest","نتیجه آزمون بار، مقدار و روش مصوب","text",false),
            FF("inspectionBody","بازرس/مرجع صلاحیت‌دار","text",true),
            FF("certificateNumber","شماره گواهی و تاریخ اعتبار","text",false),
            FF("nextDueDate","موعد بعدی درج‌شده در گواهی معتبر","date",false),
            FF("acceptance","نتیجه","enum",true,"مجاز طبق گزارش","مشروط","ممنوع/خارج از سرویس")
        ])
    ];

    private static IEnumerable<FormDefinition> GetFormDefinitions(IEnumerable<TypeDefinition> selectedTypes)
    {
        foreach (var form in FormDefinitions)
            yield return form;
        foreach (var type in selectedTypes)
            yield return BuildEquipmentFormDefinition(type);
    }

    private static FormDefinition BuildEquipmentFormDefinition(TypeDefinition type)
    {
        var fields = new List<FormFieldDefinition>
        {
            FF("assetCondition", "وضعیت تجهیز", "enum", true, "مطلوب", "نیازمند اقدام", "نامنطبق", "خارج از سرویس"),
            FF("visualFindings", "یافته‌های بازرسی ظاهری و عملکردی", "text", true),
            FF("measuredReadings", "مقادیر اندازه‌گیری‌شده همراه واحد و شرایط کار", "text", false),
            FF("safetyAndIsolation", "وضعیت ایمنی، مجوز و ایزولاسیون در صورت نیاز", "enum", true, "تأیید شد", "نیازمند تکمیل", "توقف کار")
        };
        fields.AddRange(GetFamilyInspectionFields(type.FamilyCode));
        foreach (var spec in type.Fields)
        {
            fields.Add(FF("reading_" + spec.Code, "مقدار ثبت‌شده/اندازه‌گیری‌شده: " + spec.Label,
                spec.DataType, false, spec.Options));
        }
        fields.AddRange(
        [
            FF("workPerformed", "اقدام انجام‌شده و نتیجه", "text", false),
            FF("partsConsumed", "قطعات، روانکار و مواد مصرف‌شده", "text", false),
            FF("actionRequired", "نیاز به اقدام اصلاحی", "boolean", true),
            FF("technician", "نام و امضای اجراکننده", "text", true),
            FF("technicalReviewer", "بازبین فنی/سرپرست", "text", false)
        ]);
        return new FormDefinition(
            "FM-EQ-" + type.Code,
            "چک‌لیست تخصصی " + type.Name,
            "equipment-maintenance",
            "فرم تجهیزمحور برای " + type.Name +
            ". حدود پذیرش، ابزار، روش، تناوب و صلاحیت باید از پلاک و دستورالعمل OEM، ارزیابی ریسک و مقررات معتبر سایت تکمیل و تأیید شود.",
            fields.ToArray());
    }

    private static IEnumerable<FormFieldDefinition> GetFamilyInspectionFields(string familyCode) =>
        familyCode switch
        {
            "ELEC" =>
            [
                FF("thermalScan", "وضعیت ترموگرافی/نشانه داغی و اتصالات", "enum", false, "طبیعی", "نیازمند بررسی", "نامنطبق"),
                FF("protectionStatus", "وضعیت حفاظت و اینترلاک", "text", false),
                FF("electricalTestResults", "نتایج آزمون برق، ابزار و مرجع حدود", "text", false)
            ],
            "GEN" =>
            [
                FF("engineHours", "ساعت کارکرد موتور", "decimal", false),
                FF("batteryAndCharging", "وضعیت باتری، شارژر و استارت", "text", false),
                FF("loadTest", "نتیجه آزمون عملکرد/بار و شرایط آزمون", "text", false)
            ],
            "ROT" =>
            [
                FF("vibration", "مقدار لرزش و محل/جهت اندازه‌گیری", "text", false),
                FF("bearingTemperature", "دمای یاتاقان و واحد", "decimal", false),
                FF("lubricationCondition", "وضعیت روانکاری", "enum", false, "مطلوب", "نیازمند سرویس", "نامنطبق"),
                FF("alignmentAndCoupling", "نتیجه هم‌محوری، کوپلینگ و پایه", "text", false)
            ],
            "AIR" =>
            [
                FF("filterDifferentialPressure", "افت فشار فیلتر و واحد", "decimal", false),
                FF("dewPoint", "نقطه شبنم و واحد", "decimal", false),
                FF("condensateAndDrain", "وضعیت تخلیه کندانس", "enum", false, "سالم", "نیازمند اقدام", "نامنطبق")
            ],
            "BOI" =>
            [
                FF("waterChemistry", "نتایج کیفیت آب و مواد شیمیایی", "text", false),
                FF("combustionAnalysis", "نتایج آنالیز احتراق و مرجع پذیرش", "text", false),
                FF("safetyDevices", "نتیجه بررسی تجهیزات ایمنی", "text", false)
            ],
            "HVAC" =>
            [
                FF("supplyReturnTemperatures", "دمای رفت و برگشت همراه واحد", "text", false),
                FF("temperatureDifference", "اختلاف دمای اندازه‌گیری‌شده", "decimal", false),
                FF("coilAndWaterCondition", "وضعیت کویل، فیلتر و مدار آب", "text", false)
            ],
            "FLU" =>
            [
                FF("wallThickness", "ضخامت اندازه‌گیری‌شده و محل قرائت", "text", false),
                FF("corrosionAndLeakage", "نتیجه بررسی خوردگی و نشتی", "text", false),
                FF("reliefDeviceCertificate", "وضعیت شیر اطمینان و مرجع/گواهی", "text", false)
            ],
            "WTR" =>
            [
                FF("conductivityOrTds", "هدایت الکتریکی/TDS و واحد", "decimal", false),
                FF("filterDifferentialPressure", "افت فشار فیلتر و واحد", "decimal", false),
                FF("membraneAndDosing", "وضعیت ممبران و تزریق مواد", "text", false)
            ],
            "INS" =>
            [
                FF("asFound", "نتیجه کالیبراسیون قبل از تنظیم (As Found)", "text", false),
                FF("asLeft", "نتیجه کالیبراسیون پس از تنظیم (As Left)", "text", false),
                FF("traceability", "مرجع، عدم قطعیت و ردیابی گواهی", "text", false)
            ],
            "FIR" =>
            [
                FF("systemPressure", "فشار اندازه‌گیری‌شده و محل", "text", false),
                FF("pumpFunctionalTest", "نتیجه آزمون عملکرد پمپ طبق روش مصوب", "text", false),
                FF("alarmAndDetection", "نتیجه آزمون اعلام/کشف حریق", "text", false)
            ],
            "LFT" =>
            [
                FF("ropeHookAndChain", "وضعیت سیم‌بکسل/زنجیر/قلاب", "enum", false, "مطلوب", "نیازمند اقدام", "ممنوع/خارج از سرویس"),
                FF("brakeAndLimitSwitches", "نتیجه بررسی ترمز و محدودکننده‌ها", "text", false),
                FF("competentInspectionCertificate", "شماره گواهی/بازرسی مرجع صلاحیت‌دار", "text", false)
            ],
            "CIV" =>
            [
                FF("corrosionAndCoating", "وضعیت خوردگی و پوشش", "enum", false, "مطلوب", "نیازمند ترمیم", "نامنطبق"),
                FF("drainageAndWaterproofing", "وضعیت زهکشی و آب‌بندی", "text", false),
                FF("earthingAndLighting", "نتیجه آزمون ارت و روشنایی در صورت کاربرد", "text", false)
            ],
            _ => []
        };

    private static FieldDefinition F(string code, string label, string dataType, params string[] options) =>
        new(code, label, dataType, false, options);

    private static FieldDefinition FR(string code, string label, string dataType, params string[] options) =>
        new(code, label, dataType, true, options);

    private static FormFieldDefinition FF(
        string code, string label, string dataType, bool required, params string[] options) =>
        new(code, label, dataType, required, options);

    private static AssetDefinition A(
        string familyCode, string typeCode, string code, string name,
        string areaCode, string areaName, AssetCriticality criticality,
        bool dailyRound, bool overhaulReview) =>
        new(familyCode, typeCode, code, name,
            "دارایی نمونه از کارخانه مرجع؛ اطلاعات سازنده و پلاک باید از تجهیز واقعی تکمیل شوند.",
            areaCode, areaName, criticality, dailyRound, overhaulReview);

    private sealed record FamilyDefinition(string Code, string Name, string Description);
    private sealed record LocationDefinition(string Code, string Name);
    private sealed record FieldDefinition(string Code, string Label, string DataType, bool Required, string[] Options);
    private sealed record TypeDefinition(string FamilyCode, string Code, string Name, string Description, FieldDefinition[] Fields);
    private sealed record AssetDefinition(
        string FamilyCode, string TypeCode, string Code, string Name, string Description,
        string AreaCode, string AreaName, AssetCriticality Criticality, bool DailyRound, bool OverhaulReview);
    private sealed record FormFieldDefinition(string Code, string Label, string DataType, bool Required, string[] Options);
    private sealed record FormDefinition(string Code, string Title, string Category, string Description, FormFieldDefinition[] Fields);
    private sealed record RecommendedSystemComponent(string FamilyCode, string TypeCode, string Role, string Reason);
    private sealed record ReferenceCadence(
        string Code, string Title, MaintenanceFrequency Frequency, int IntervalValue,
        int LeadTimeDays, string FormCode, int DaysOffset, int MonthsOffset, int YearsOffset, bool IsOverhaulReview)
    {
        public DateOnly GetFirstDueDate(DateOnly today) =>
            today.AddDays(DaysOffset).AddMonths(MonthsOffset).AddYears(YearsOffset);
    }
}

public sealed record ReferencePlantInstallRequest(
    Guid SiteId,
    string[]? FamilyCodes,
    bool IncludeMaintenancePlans = true,
    bool IncludeForms = true);

public sealed record ReferenceBomItemDefinition(
    string Code,
    string PartNumber,
    string Name,
    string? ParentCode,
    decimal Quantity,
    string Unit,
    bool IsCritical,
    bool IsConsumable);

public sealed record InstallReferenceBomRequest(
    string[]? SelectedCodes = null,
    ReferenceBomInstallOverride[]? Overrides = null);

public sealed record ReferenceBomInstallOverride(
    string Code,
    string? PartNumber = null,
    string? Name = null,
    decimal? Quantity = null,
    string? Unit = null);

public sealed record InstallAssetMaintenanceLibraryRequest(
    string[]? SelectedCadenceCodes = null,
    ReferenceCadenceInstallOverride[]? Overrides = null);

public sealed record ReferenceCadenceInstallOverride(
    string CadenceCode,
    string? Title = null,
    IndustrialFacilities.Api.Domain.Enums.MaintenanceFrequency? Frequency = null,
    int? IntervalValue = null,
    DateOnly? FirstDueOn = null);

public sealed record ReferenceAssetMaintenanceInstallResponse(
    Guid AssetId,
    string AssetCode,
    int PlansCreated,
    int FormsCreated,
    int SkippedExisting,
    int StandardCadences,
    int RequiredForms,
    string ActivationNote);

public sealed record ReferencePlantInstallResponse(
    Guid SiteId,
    int FamiliesSelected,
    int FamiliesCreated,
    int TypesCreated,
    int LocationsCreated,
    int AssetsCreated,
    int PlansCreated,
    int FormsCreated,
    int SkippedExisting,
    bool MaintenancePlansIncluded,
    bool FormsIncluded,
    string ActivationNote);
