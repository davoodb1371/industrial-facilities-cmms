using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Failures;

public static class FailureEventEndpoints
{
    private static readonly HashSet<string> DowntimeCategories =
    [
        "active-repair",
        "waiting-parts",
        "waiting-permit",
        "contractor",
        "planned-stop",
        "other"
    ];

    public static IEndpointRouteBuilder MapFailureEventEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/assets/{assetId:guid}/failure-events");

        group.MapGet("", ListAsync)
            .RequireAuthorization(AuthenticationPolicies.AssetRead)
            .WithName("ListAssetFailureEvents");

        group.MapPost("", CreateAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderExecute)
            .WithName("CreateAssetFailureEvent");

        return endpoints;
    }

    private static async Task<IResult> ListAsync(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var exists = await db.Assets.AsNoTracking().AnyAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (!exists) return Results.NotFound();

        var events = await db.FailureEvents.AsNoTracking()
            .Where(x => x.AssetId == assetId && x.TenantId == actor.TenantId)
            .OrderByDescending(x => x.StartedAtUtc)
            .Take(250)
            .ToListAsync(cancellationToken);

        return Results.Ok(events.Select(ToResponse));
    }

    private static async Task<IResult> CreateAsync(
        Guid assetId,
        CreateFailureEventRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var errors = Validate(request);
        if (errors.Count > 0) return Results.ValidationProblem(errors);

        var asset = await db.Assets.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (asset is null) return Results.NotFound();

        if (request.WorkOrderId is { } workOrderId)
        {
            var linkedOrderExists = await db.WorkOrders.AsNoTracking().AnyAsync(
                x => x.Id == workOrderId &&
                     x.AssetId == assetId &&
                     x.TenantId == actor.TenantId,
                cancellationToken);
            if (!linkedOrderExists) return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["workOrderId"] = ["دستورکار انتخاب‌شده به همین تجهیز و سازمان تعلق ندارد."]
            });
        }

        var failureEvent = new FailureEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = asset.SiteId,
            AssetId = assetId,
            WorkOrderId = request.WorkOrderId,
            FailureModeCode = request.FailureModeCode.Trim().ToUpperInvariant(),
            CauseCode = request.CauseCode.Trim().ToUpperInvariant(),
            ConsequenceCode = request.ConsequenceCode.Trim().ToUpperInvariant(),
            ActionTaken = request.ActionTaken.Trim(),
            DowntimeCategory = request.DowntimeCategory.Trim().ToLowerInvariant(),
            StartedAtUtc = request.StartedAtUtc.ToUniversalTime(),
            EndedAtUtc = request.EndedAtUtc?.ToUniversalTime(),
            DowntimeMinutes = request.DowntimeMinutes,
            OperatingHoursAtFailure = request.OperatingHoursAtFailure,
            ReportedByUserId = actor.UserId,
            RecordedAtUtc = DateTimeOffset.UtcNow,
            Version = 1
        };

        db.FailureEvents.Add(failureEvent);
        await db.SaveChangesAsync(cancellationToken);
        return Results.Created(
            $"/api/v1/assets/{assetId}/failure-events",
            ToResponse(failureEvent));
    }

    private static Dictionary<string, string[]> Validate(CreateFailureEventRequest request)
    {
        var errors = new Dictionary<string, string[]>();
        if (string.IsNullOrWhiteSpace(request.FailureModeCode) || request.FailureModeCode.Trim().Length > 40)
            errors["failureModeCode"] = ["کد حالت خرابی الزامی است و باید حداکثر ۴۰ نویسه باشد."];
        if (string.IsNullOrWhiteSpace(request.CauseCode) || request.CauseCode.Trim().Length > 40)
            errors["causeCode"] = ["کد علت خرابی الزامی است و باید حداکثر ۴۰ نویسه باشد."];
        if (string.IsNullOrWhiteSpace(request.ConsequenceCode) || request.ConsequenceCode.Trim().Length > 40)
            errors["consequenceCode"] = ["کد پیامد خرابی الزامی است و باید حداکثر ۴۰ نویسه باشد."];
        if (string.IsNullOrWhiteSpace(request.ActionTaken) || request.ActionTaken.Trim().Length > 2000)
            errors["actionTaken"] = ["شرح اقدام اصلاحی الزامی است و باید حداکثر ۲۰۰۰ نویسه باشد."];
        if (string.IsNullOrWhiteSpace(request.DowntimeCategory) ||
            !DowntimeCategories.Contains(request.DowntimeCategory.Trim().ToLowerInvariant()))
            errors["downtimeCategory"] = ["دسته زمان توقف معتبر نیست."];
        if (request.StartedAtUtc == default)
            errors["startedAtUtc"] = ["زمان شروع خرابی الزامی است."];
        if (request.EndedAtUtc is { } ended && ended < request.StartedAtUtc)
            errors["endedAtUtc"] = ["زمان پایان نمی‌تواند قبل از شروع باشد."];
        if (request.DowntimeMinutes < 0 || request.DowntimeMinutes > 10_000_000)
            errors["downtimeMinutes"] = ["مدت توقف باید در محدوده مجاز باشد."];
        if (request.OperatingHoursAtFailure is < 0)
            errors["operatingHoursAtFailure"] = ["ساعت کارکرد نمی‌تواند منفی باشد."];
        if (request.StartedAtUtc > DateTimeOffset.UtcNow.AddMinutes(5))
            errors["startedAtUtc"] = ["زمان شروع خرابی نمی‌تواند بیش از پنج دقیقه در آینده باشد."];
        return errors;
    }

    private static FailureEventResponse ToResponse(FailureEvent x) => new(
        x.Id,
        x.AssetId,
        x.WorkOrderId,
        x.FailureModeCode,
        x.CauseCode,
        x.ConsequenceCode,
        x.ActionTaken,
        x.DowntimeCategory,
        x.StartedAtUtc,
        x.EndedAtUtc,
        x.DowntimeMinutes,
        x.OperatingHoursAtFailure,
        x.ReportedByUserId,
        x.RecordedAtUtc,
        x.Version);
}

public sealed record CreateFailureEventRequest(
    Guid? WorkOrderId,
    string FailureModeCode,
    string CauseCode,
    string ConsequenceCode,
    string ActionTaken,
    string DowntimeCategory,
    DateTimeOffset StartedAtUtc,
    DateTimeOffset? EndedAtUtc,
    int DowntimeMinutes,
    decimal? OperatingHoursAtFailure = null);

public sealed record FailureEventResponse(
    Guid Id,
    Guid AssetId,
    Guid? WorkOrderId,
    string FailureModeCode,
    string CauseCode,
    string ConsequenceCode,
    string ActionTaken,
    string DowntimeCategory,
    DateTimeOffset StartedAtUtc,
    DateTimeOffset? EndedAtUtc,
    int DowntimeMinutes,
    decimal? OperatingHoursAtFailure,
    Guid ReportedByUserId,
    DateTimeOffset RecordedAtUtc,
    int Version);
