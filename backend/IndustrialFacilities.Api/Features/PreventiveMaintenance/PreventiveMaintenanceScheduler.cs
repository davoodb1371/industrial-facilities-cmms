using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace IndustrialFacilities.Api.Features.PreventiveMaintenance;

/// <summary>
/// Polls enabled preventive plans in each site's local calendar. Plans are opted in
/// explicitly; existing plans are not bulk-enabled by this scheduler.
/// </summary>
public sealed class PreventiveMaintenanceScheduler(
    IServiceScopeFactory scopeFactory,
    ILogger<PreventiveMaintenanceScheduler> logger) : BackgroundService
{
    private static readonly TimeSpan PollInterval = TimeSpan.FromMinutes(10);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        await RunCycleAsync(stoppingToken);
        using var timer = new PeriodicTimer(PollInterval);
        while (await timer.WaitForNextTickAsync(stoppingToken))
            await RunCycleAsync(stoppingToken);
    }

    private async Task RunCycleAsync(CancellationToken cancellationToken)
    {
        try
        {
            await using var scope = scopeFactory.CreateAsyncScope();
            var generator = scope.ServiceProvider.GetRequiredService<PreventiveMaintenanceDueOrderService>();
            var result = await generator.GenerateDueAsync(null, null, cancellationToken);
            if (result.GeneratedCount > 0)
                logger.LogInformation(
                    "DABERIA generated {Count} due preventive-maintenance work orders across tenants.",
                    result.GeneratedCount);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            // Expected during application shutdown.
        }
        catch (Exception exception)
        {
            logger.LogError(exception, "Scheduled preventive-maintenance generation failed; the next cycle will retry.");
        }
    }
}
