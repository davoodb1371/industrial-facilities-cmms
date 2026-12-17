using IndustrialFacilities.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Infrastructure;

/// <summary>
/// Removes expired idempotency receipts after the replay window has elapsed.
/// The first cleanup is delayed so hosts that apply SQL migrations after startup
/// are not queried before the schema is ready.
/// </summary>
public sealed class IdempotencyRecordCleanupService(
    IServiceScopeFactory scopeFactory,
    ILogger<IdempotencyRecordCleanupService> logger) : BackgroundService
{
    private static readonly TimeSpan CleanupInterval = TimeSpan.FromDays(1);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(CleanupInterval);
        while (await timer.WaitForNextTickAsync(stoppingToken))
        {
            try
            {
                await using var scope = scopeFactory.CreateAsyncScope();
                var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
                var deleted = await CleanupExpiredRecordsAsync(db, DateTimeOffset.UtcNow, stoppingToken);
                if (deleted > 0)
                    logger.LogInformation("Removed {Count} expired DABERIA idempotency receipts.", deleted);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception exception)
            {
                logger.LogError(exception, "Idempotency receipt cleanup failed; it will retry on the next daily cycle.");
            }
        }
    }

    public static Task<int> CleanupExpiredRecordsAsync(
        FacilitiesDbContext db,
        DateTimeOffset nowUtc,
        CancellationToken cancellationToken = default) =>
        db.IdempotencyRecords
            .Where(record => record.ExpiresAtUtc <= nowUtc)
            .ExecuteDeleteAsync(cancellationToken);
}
