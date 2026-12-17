using System.Text.RegularExpressions;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.MeterReadings;

public static partial class AssetMeterReadingEndpoints
{
    private static readonly Regex MeterCodePattern = new(
        "^[A-Z0-9][A-Z0-9._-]{0,39}$",
        RegexOptions.Compiled | RegexOptions.CultureInvariant);

    private static readonly Regex UnitCodePattern = new(
        "^[A-Za-z0-9][A-Za-z0-9._%/-]{0,23}$",
        RegexOptions.Compiled | RegexOptions.CultureInvariant);

    public static IEndpointRouteBuilder MapAssetMeterReadingEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/assets/{assetId:guid}/meter-readings");

        group.MapGet("", ListAsync)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("ListAssetMeterReadings");

        group.MapPost("", CreateAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderExecute)
            .WithName("CreateAssetMeterReading");

        return endpoints;
    }

    private static async Task<IResult> ListAsync(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var assetExists = await db.Assets.AsNoTracking().AnyAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (!assetExists) return Results.NotFound();

        var readings = await db.AssetMeterReadings.AsNoTracking()
            .Where(x => x.AssetId == assetId && x.TenantId == actor.TenantId)
            .OrderByDescending(x => x.ReadingAtUtc)
            .ThenByDescending(x => x.RecordedAtUtc)
            .Take(500)
            .Select(x => ToResponse(x))
            .ToListAsync(cancellationToken);

        return Results.Ok(readings);
    }

    private static async Task<IResult> CreateAsync(
        Guid assetId,
        CreateAssetMeterReadingRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var validation = Validate(request);
        if (validation.Count > 0) return Results.ValidationProblem(validation);

        var asset = await db.Assets.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (asset is null) return Results.NotFound();

        var meterCode = request.MeterCode.Trim().ToUpperInvariant();
        var previous = await db.AssetMeterReadings.AsNoTracking()
            .Where(x =>
                x.AssetId == assetId &&
                x.TenantId == actor.TenantId &&
                x.MeterCode == meterCode &&
                x.ReadingAtUtc <= request.ReadingAtUtc)
            .OrderByDescending(x => x.ReadingAtUtc)
            .ThenByDescending(x => x.RecordedAtUtc)
            .FirstOrDefaultAsync(cancellationToken);

        var resetReason = request.CounterResetReason?.Trim();
        if (previous is not null &&
            request.Value < previous.Value &&
            string.IsNullOrWhiteSpace(resetReason))
        {
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["counterResetReason"] =
                [
                    "مقدار قرائت از مقدار قبلی کمتر است؛ علت صفرشدن یا تعویض کنتور را ثبت کنید."
                ]
            });
        }

        var now = DateTimeOffset.UtcNow;
        var reading = new AssetMeterReading
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = asset.SiteId,
            AssetId = asset.Id,
            MeterCode = meterCode,
            UnitCode = request.UnitCode.Trim(),
            Value = request.Value,
            ReadingAtUtc = request.ReadingAtUtc.ToUniversalTime(),
            RecordedAtUtc = now,
            RecordedByUserId = actor.UserId,
            SourceCode = string.IsNullOrWhiteSpace(request.SourceCode)
                ? null
                : request.SourceCode.Trim(),
            CounterResetReason = string.IsNullOrWhiteSpace(resetReason)
                ? null
                : resetReason,
            Version = 1
        };

        db.AssetMeterReadings.Add(reading);
        await db.SaveChangesAsync(cancellationToken);

        return Results.Created(
            $"/api/v1/assets/{assetId}/meter-readings",
            ToResponse(reading));
    }

    private static Dictionary<string, string[]> Validate(
        CreateAssetMeterReadingRequest request)
    {
        var errors = new Dictionary<string, string[]>();
        var meterCode = request.MeterCode?.Trim() ?? string.Empty;
        var unitCode = request.UnitCode?.Trim() ?? string.Empty;

        if (!MeterCodePattern.IsMatch(meterCode.ToUpperInvariant()))
            errors["meterCode"] = ["کد کنتور باید با حرف یا عدد شروع شود و فقط از حروف، اعداد، نقطه، خط تیره و زیرخط تشکیل شود."];

        if (!UnitCodePattern.IsMatch(unitCode))
            errors["unitCode"] = ["واحد اندازه‌گیری معتبر نیست."];

        if (request.Value < 0 || request.Value > 999999999999999999m)
            errors["value"] = ["مقدار قرائت باید بین صفر و حد مجاز باشد."];

        if (request.ReadingAtUtc == default)
            errors["readingAtUtc"] = ["زمان قرائت الزامی است."];
        else if (request.ReadingAtUtc > DateTimeOffset.UtcNow.AddMinutes(5))
            errors["readingAtUtc"] = ["زمان قرائت نمی‌تواند بیش از پنج دقیقه در آینده باشد."];

        if (request.SourceCode?.Length > 40)
            errors["sourceCode"] = ["کد منبع نباید بیشتر از ۴۰ نویسه باشد."];

        if (request.CounterResetReason?.Length > 500)
            errors["counterResetReason"] = ["علت reset نباید بیشتر از ۵۰۰ نویسه باشد."];

        return errors;
    }

    private static AssetMeterReadingResponse ToResponse(AssetMeterReading reading) => new(
        reading.Id,
        reading.AssetId,
        reading.MeterCode,
        reading.UnitCode,
        reading.Value,
        reading.ReadingAtUtc,
        reading.RecordedAtUtc,
        reading.RecordedByUserId,
        reading.SourceCode,
        reading.CounterResetReason,
        reading.Version);
}

public sealed record CreateAssetMeterReadingRequest(
    string MeterCode,
    string UnitCode,
    decimal Value,
    DateTimeOffset ReadingAtUtc,
    string? SourceCode = null,
    string? CounterResetReason = null);

public sealed record AssetMeterReadingResponse(
    Guid Id,
    Guid AssetId,
    string MeterCode,
    string UnitCode,
    decimal Value,
    DateTimeOffset ReadingAtUtc,
    DateTimeOffset RecordedAtUtc,
    Guid RecordedByUserId,
    string? SourceCode,
    string? CounterResetReason,
    int Version);
