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
        new("AIR-END","AE","AIR","هوای فشرده","COMPRESSOR-AIR-END","واحد هواساز","Air End","نوع مجموعه با پلاک تجهیز تطبیق داده شود."),
        new("ELECTRIC-MOTOR","MTR","ROT","تجهیزات دوار و انتقال قدرت","ELECTRIC-MOTOR","الکتروموتور","Electric Motor","وجود موتور مستقل و نوع کوپلینگ تأیید شود."),
        new("COOLING-SYSTEM","CLG","AIR","هوای فشرده","COMPRESSOR-COOLING-SYSTEM","سیستم خنک‌کاری","Oil / Air Cooler","آرایش خنک‌کاری و یکپارچه یا مستقل بودن آن تأیید شود."),
        new("SEPARATOR-VESSEL","SEP","FLU","سیالات و تجهیزات تحت فشار","COMPRESSOR-SEPARATOR-VESSEL","مخزن سپراتور","Separator Vessel","مرز تجهیز مستقل با نقشه و پلاک مخزن تأیید شود."),
        new("CONTROL-PANEL","CTL","ELEC","برق و توزیع انرژی","COMPRESSOR-CONTROL-PANEL","تابلو برق و کنترل","Control Panel","استقلال تابلو از پکیج با آرایش واقعی تأیید شود.")
    ];
    private static readonly BomPart[] Parts =
    [
        new("AIR-FILTER-INLET","فیلتر هوای ورودی","Inlet Air Filter","عدد","مسیر ورودی هوا؛ محل دقیق بررسی شود."),
        new("OIL-FILTER","فیلتر روغن","Oil Filter","عدد","مدار روغن؛ تعداد واقعی تأیید شود."),
        new("SEPARATOR-ELEMENT","المنت سپراتور","Separator Element","عدد","سازگاری با مخزن و مدل تأیید شود."),
        new("COMPRESSOR-OIL","روغن کمپرسور","Compressor Oil","لیتر","گرید و ظرفیت فقط از OEM تکمیل شود."),
        new("SEAL-KIT","کیت آب‌بندی","Seal Kit","ست","محل مصرف و ابعاد وابسته به مدل است."),
        new("BEARING-KIT","کیت یاتاقان","Bearing Kit","ست","محل مصرف و شماره فنی وابسته به مدل است.")
    ];

    public static IEndpointRouteBuilder MapAssetEngineeringProposalEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group=endpoints.MapGroup("/api/v1/assets/{assetId:guid}/engineering-proposal").WithTags("AssetEngineeringProposal");
        group.MapGet("",GetProposal).RequireAuthorization(AuthenticationPolicies.AssetRead);
        group.MapPost("/apply",Apply).RequireAuthorization(AuthenticationPolicies.AssetWrite);
        return endpoints;
    }

    private static async Task<IResult> GetProposal(Guid assetId,FacilitiesDbContext db,RequestActor actor,CancellationToken ct)
    {
        var asset=await db.Assets.AsNoTracking().SingleOrDefaultAsync(x=>x.Id==assetId&&x.TenantId==actor.TenantId,ct);
        if(asset is null)return Results.NotFound();
        var type=await db.AssetTypes.AsNoTracking().SingleAsync(x=>x.Id==asset.AssetTypeId&&x.TenantId==actor.TenantId,ct);
        var family=await db.AssetFamilies.AsNoTracking().SingleAsync(x=>x.Id==type.AssetFamilyId&&x.TenantId==actor.TenantId,ct);
        if(!IsScrew(family.Code,type.Code))return Results.Ok(new{supported=false,parentAssetId=asset.Id,parentVersion=asset.Version,message="برای این نوع تجهیز هنوز الگوی ساختار و BOM مهندسی تعریف نشده است."});
        var existing=await db.AssetBomItems.AsNoTracking().Where(x=>x.TenantId==actor.TenantId&&x.AssetId==asset.Id).Select(x=>x.ItemCode).ToListAsync(ct);
        return Results.Ok(new{
            supported=true,parentAssetId=asset.Id,parentCode=asset.Code,parentVersion=asset.Version,
            templateCode="AIR-SCREW-COMPRESSOR-GENERIC-V1",source="DABERIA generic curated template",
            manufacturer=asset.Manufacturer,model=asset.Model,oemMatched=false,
            warnings=new[]{"الگو عمومی است و با کاتالوگ OEM سازنده/مدل تطبیق نشده است.","زیرتجهیز فقط پس از تأیید نصب واقعی ثبت می‌شود.","شماره فنی، مقدار نصب‌شده و دوره تعویض نامعلوم حدس زده نمی‌شود."},
            subassemblies=Children.Select(x=>new{key=x.Key,codeSuffix=x.Suffix,familyCode=x.FamilyCode,familyName=x.FamilyName,assetTypeCode=x.TypeCode,name=x.Name,englishName=x.EnglishName,reviewNote=x.ReviewNote,requiresInstalledConfirmation=true,maintenancePackageAvailable=x.Key=="ELECTRIC-MOTOR"}),
            bomItems=Parts.Select(x=>new{key=x.Key,itemCode="DAB-"+x.Key,name=x.Name,englishName=x.EnglishName,unit=x.Unit,usageLocation=x.Location,
                installedQuantity=(decimal?)null,manufacturer=(string?)null,manufacturerPartNumber=(string?)null,importance="ReviewRequired",
                replacementIntervalValue=(int?)null,replacementIntervalUnit=(string?)null,replacementCondition="طبق دستورالعمل OEM همین سازنده/مدل یا وضعیت واقعی قطعه؛ پیش از تعیین دوره PM تأیید شود.",
                inventoryItemCode=(string?)null,alreadyRegistered=existing.Contains("DAB-"+x.Key,StringComparer.OrdinalIgnoreCase),verificationStatus="NeedsReview"})
        });
    }

    private static async Task<IResult> Apply(Guid assetId,ApplyAssetEngineeringProposalRequest request,FacilitiesDbContext db,RequestActor actor,HttpContext http,CancellationToken ct)
    {
        if(request.ExpectedParentVersion<1)return Results.BadRequest(new{error="نسخه تجهیز اصلی معتبر نیست."});
        var childKeys=(request.ConfirmedSubassemblyKeys??[]).Where(x=>!string.IsNullOrWhiteSpace(x)).Select(x=>x.Trim().ToUpperInvariant()).Distinct().ToArray();
        var bomKeys=(request.BomItemCodes??[]).Where(x=>!string.IsNullOrWhiteSpace(x)).Select(x=>x.Trim().ToUpperInvariant()).Distinct().ToArray();
        if(childKeys.Length==0&&bomKeys.Length==0)return Results.BadRequest(new{error="حداقل یک زیرتجهیز یا قلم BOM انتخاب شود."});
        if(childKeys.Any(k=>!Children.Any(x=>x.Key==k))||bomKeys.Any(k=>!Parts.Any(x=>x.Key==k)))return Results.BadRequest(new{error="کلید انتخاب‌شده در الگوی معتبر دابریا وجود ندارد."});
        var parent=await db.Assets.SingleOrDefaultAsync(x=>x.Id==assetId&&x.TenantId==actor.TenantId,ct);
        if(parent is null)return Results.NotFound();
        if(parent.Version!=request.ExpectedParentVersion)return Results.Conflict(new{error="شناسنامه تجهیز تغییر کرده است؛ پیشنهاد را تازه کنید."});
        if(parent.Status==AssetStatus.Retired)return Results.Conflict(new{error="برای تجهیز اسقاط‌شده ساختار ایجاد نمی‌شود."});
        var parentType=await db.AssetTypes.SingleAsync(x=>x.Id==parent.AssetTypeId&&x.TenantId==actor.TenantId,ct);
        var parentFamily=await db.AssetFamilies.SingleAsync(x=>x.Id==parentType.AssetFamilyId&&x.TenantId==actor.TenantId,ct);
        if(!IsScrew(parentFamily.Code,parentType.Code))return Results.BadRequest(new{error="الگو با نوع تجهیز اصلی مطابقت ندارد."});

        await using var tx=await db.Database.BeginTransactionAsync(ct);
        try{
            var now=DateTimeOffset.UtcNow;var children=new List<Asset>();var selectedChildren=new List<(Asset Asset,string TypeCode)>();var createdBom=new List<AssetBomItem>();var skipped=0;
            foreach(var key in childKeys){
                var d=Children.Single(x=>x.Key==key);var type=await EnsureType(db,actor,d,now,ct);var code=GenerateCode(parent.Code,d.Suffix);
                var existing=await db.Assets.SingleOrDefaultAsync(x=>x.TenantId==actor.TenantId&&x.Code==code,ct);
                if(existing is not null){if(existing.ParentAssetId==parent.Id&&existing.AssetTypeId==type.Id){skipped++;selectedChildren.Add((existing,d.TypeCode));continue;}return Results.Conflict(new{error="کد خودکار برای دارایی دیگری استفاده شده است.",conflictingCode=code});}
                var child=new Asset{Id=Guid.NewGuid(),TenantId=actor.TenantId,SiteId=parent.SiteId,AssetTypeId=type.Id,
                    FunctionalLocationId=parent.FunctionalLocationId,ParentAssetId=parent.Id,Code=code,Name=d.Name,
                    Description="زیرتجهیز از پیشنهاد عمومی دابریا؛ سازنده، مدل، سریال و مشخصات پلاک با تجهیز واقعی تطبیق شود. "+d.ReviewNote,
                    Manufacturer=null,Model=null,SerialNumber=null,TagNumber=null,Status=AssetStatus.InService,Criticality=AssetCriticality.Medium,
                    SpecificationsJson="{}",CreatedAtUtc=now,UpdatedAtUtc=now,CreatedByUserId=actor.UserId,UpdatedByUserId=actor.UserId,Version=1};
                db.Assets.Add(child);children.Add(child);selectedChildren.Add((child,d.TypeCode));
            }
            foreach(var key in bomKeys){
                var d=Parts.Single(x=>x.Key==key);var code="DAB-"+d.Key;
                if(await db.AssetBomItems.AnyAsync(x=>x.TenantId==actor.TenantId&&x.AssetId==parent.Id&&x.ItemCode==code,ct)){skipped++;continue;}
                var item=new AssetBomItem{Id=Guid.NewGuid(),TenantId=actor.TenantId,SiteId=parent.SiteId,AssetId=parent.Id,
                    ItemCode=code,Name=d.Name,Manufacturer=null,ManufacturerPartNumber=null,Quantity=null,Unit=d.Unit,
                    UsageLocation=d.Location,Importance="ReviewRequired",ReplacementIntervalValue=null,ReplacementIntervalUnit=null,
                    ReplacementCondition="طبق دستورالعمل OEM همین سازنده/مدل یا وضعیت واقعی قطعه؛ دوره تعویض تأیید شود.",
                    InventoryItemCode=null,VerificationStatus="NeedsReview",EvidenceSource="DABERIA:generic-screw-compressor-template:v1",
                    IsCriticalSpare=false,Notes="کد DABERIA شناسه داخلی پیشنهاد است، نه شماره فنی سازنده. مقدار نصب‌شده و موجودی انبار جداگانه تأیید شوند.",
                    CreatedAtUtc=now,CreatedByUserId=actor.UserId,UpdatedAtUtc=now,UpdatedByUserId=actor.UserId,Version=1};
                db.AssetBomItems.Add(item);createdBom.Add(item);
            }
            db.AuditEvents.Add(new AuditEvent{Id=Guid.NewGuid(),TenantId=actor.TenantId,ActorUserId=actor.UserId,EntityType="AssetEngineeringProposal",
                EntityId=parent.Id,Action="Applied",OccurredAtUtc=now,CorrelationId=http.TraceIdentifier,
                DetailsJson=JsonSerializer.Serialize(new{templateCode="AIR-SCREW-COMPRESSOR-GENERIC-V1",childIds=children.Select(x=>x.Id).ToArray(),childKeys,bomKeys,verificationStatus="NeedsReview"},AuditOptions)});
            await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);
            return Results.Ok(new{parentAssetId=parent.Id,createdSubassemblies=children.Select(x=>new{id=x.Id,code=x.Code,name=x.Name,parentAssetId=x.ParentAssetId,assetTypeId=x.AssetTypeId}).ToArray(),
                selectedSubassemblies=selectedChildren.Select(x=>new{id=x.Asset.Id,code=x.Asset.Code,name=x.Asset.Name,assetTypeCode=x.TypeCode,parentAssetId=x.Asset.ParentAssetId}).ToArray(),
                createdBomItems=createdBom.Select(x=>new{id=x.Id,itemCode=x.ItemCode,name=x.Name,quantity=x.Quantity,unit=x.Unit,verificationStatus=x.VerificationStatus}).ToArray(),skippedExisting=skipped});
        }catch(DbUpdateException){await tx.RollbackAsync(ct);return Results.Conflict(new{error="ثبت گروهی با تعارض داده روبه‌رو شد؛ هیچ بخشی ذخیره نشد. صفحه را تازه کنید."});}
    }

    private static async Task<AssetType> EnsureType(FacilitiesDbContext db,RequestActor actor,Subassembly d,DateTimeOffset now,CancellationToken ct)
    {
        var family=await db.AssetFamilies.SingleOrDefaultAsync(x=>x.TenantId==actor.TenantId&&x.Code==d.FamilyCode,ct);
        if(family is null){family=new AssetFamily{Id=Guid.NewGuid(),TenantId=actor.TenantId,Code=d.FamilyCode,Name=d.FamilyName,
            Description="خانواده مرجع زیرتجهیزات پیشنهاد مهندسی دابریا.",IsActive=true,CreatedAtUtc=now,UpdatedAtUtc=now,
            CreatedByUserId=actor.UserId,UpdatedByUserId=actor.UserId,Version=1};db.AssetFamilies.Add(family);await db.SaveChangesAsync(ct);}
        var type=await db.AssetTypes.SingleOrDefaultAsync(x=>x.TenantId==actor.TenantId&&x.AssetFamilyId==family.Id&&x.Code==d.TypeCode,ct);
        if(type is null){type=new AssetType{Id=Guid.NewGuid(),TenantId=actor.TenantId,AssetFamilyId=family.Id,Code=d.TypeCode,Name=d.Name,
            Description="نوع دارایی مستقل برای ساختار کمپرسور اسکرو؛ اطلاعات پلاک تا بازدید خالی است.",
            SpecificationSchemaJson="""{"fields":[]}""",IsActive=true,CreatedAtUtc=now,CreatedByUserId=actor.UserId,Version=1};
            db.AssetTypes.Add(type);await db.SaveChangesAsync(ct);}
        return type;
    }
    private static string GenerateCode(string parent,string suffix){var safe=string.Concat(parent.ToUpperInvariant().Where(c=>char.IsAsciiLetterOrDigit(c)||c=='-'||c=='_')).Trim('-','_');var limit=Math.Max(1,40-suffix.Length-1);if(safe.Length>limit)safe=safe[..limit];return safe+"-"+suffix;}
    private static bool IsScrew(string family,string type)=>string.Equals(family,"AIR",StringComparison.OrdinalIgnoreCase)&&string.Equals(type,"SCREW-COMPRESSOR",StringComparison.OrdinalIgnoreCase);
    private sealed record Subassembly(string Key,string Suffix,string FamilyCode,string FamilyName,string TypeCode,string Name,string EnglishName,string ReviewNote);
    private sealed record BomPart(string Key,string Name,string EnglishName,string Unit,string Location);
}
public sealed record ApplyAssetEngineeringProposalRequest(int ExpectedParentVersion,string[]? ConfirmedSubassemblyKeys,string[]? BomItemCodes);
