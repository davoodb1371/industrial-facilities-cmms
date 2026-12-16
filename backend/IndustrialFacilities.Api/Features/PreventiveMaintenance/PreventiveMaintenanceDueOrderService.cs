using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.PreventiveMaintenance;

/// <summary>
/// Generates at most one catch-up work order per due plan in a batch.
/// Missed historical cycles are consolidated instead of flooding the work queue.
/// </summary>
public sealed class PreventiveMaintenanceDueOrderService(FacilitiesDbContext db)
{
    public async Task<GenerateDueResponse> GenerateDueAsync(
        Guid? tenantId,
        Guid? requestedByUserId,
        CancellationToken cancellationToken = default)
    {
        var query = db.PreventiveMaintenancePlans
            .Where(x => x.IsActive && x.AutoGenerateWorkOrder);
        if (tenantId.HasValue)
            query = query.Where(x => x.TenantId == tenantId.Value);

        var candidates = await query
            .OrderBy(x => x.NextDueOn)
            .ToListAsync(cancellationToken);
        if (candidates.Count == 0)
            return new GenerateDueResponse(0, Array.Empty<GeneratedWorkOrderResponse>());

        var siteIds = candidates.Select(x => x.SiteId).Distinct().ToArray();
        var siteTimeZones = await db.Sites.AsNoTracking()
            .Where(x => siteIds.Contains(x.Id))
            .Select(x => new { x.Id, x.TimeZoneId })
            .ToDictionaryAsync(x => x.Id, x => x.TimeZoneId, cancellationToken);

        var todayBySite = siteTimeZones.ToDictionary(
            x => x.Key,
            x => PlantToday(x.Value));
        var duePlans = candidates
            .Where(x => todayBySite.TryGetValue(x.SiteId, out var today) && x.NextDueOn <= today)
            .ToList();
        if (duePlans.Count == 0)
            return new GenerateDueResponse(0, Array.Empty<GeneratedWorkOrderResponse>());

        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);
        var now = DateTimeOffset.UtcNow;
        var generated = new List<GeneratedWorkOrderResponse>();

        foreach (var plan in duePlans)
        {
            var dueOn = plan.NextDueOn;
            var alreadyGenerated = await db.PreventiveMaintenanceOccurrences.AnyAsync(
                x => x.TenantId == plan.TenantId && x.PlanId == plan.Id && x.DueOn == dueOn,
                cancellationToken);
            if (alreadyGenerated)
                continue;

            var actorUserId = requestedByUserId ??
                (plan.UpdatedByUserId != Guid.Empty ? plan.UpdatedByUserId : plan.CreatedByUserId);
            var generatedWorkOrder = PreventiveWorkOrderFactory.Create(plan, actorUserId, dueOn, now);
            db.WorkOrders.Add(generatedWorkOrder.WorkOrder);
            db.WorkOrderStatusHistories.Add(generatedWorkOrder.StatusHistory);
            db.AuditEvents.Add(generatedWorkOrder.AuditEvent);
            db.PreventiveMaintenanceOccurrences.Add(new PreventiveMaintenanceOccurrence
            {
                Id = Guid.NewGuid(),
                TenantId = plan.TenantId,
                PlanId = plan.Id,
                AssetId = plan.AssetId,
                WorkOrderId = generatedWorkOrder.WorkOrder.Id,
                DueOn = dueOn,
                GeneratedAtUtc = now,
                GeneratedByUserId = actorUserId
            });

            var today = todayBySite[plan.SiteId];
            var nextDueOn = MaintenanceScheduleCalculator.NextDueDate(
                dueOn,
                plan.Frequency,
                plan.IntervalValue,
                plan.AnchorDayOfMonth,
                plan.AnchorIsMonthEnd);
            var skippedCycles = 0;
            while (nextDueOn <= today && skippedCycles < 5000)
            {
                nextDueOn = MaintenanceScheduleCalculator.NextDueDate(
                    nextDueOn,
                    plan.Frequency,
                    plan.IntervalValue,
                    plan.AnchorDayOfMonth,
                    plan.AnchorIsMonthEnd);
                skippedCycles++;
            }

            if (skippedCycles > 0)
            {
                db.AuditEvents.Add(new AuditEvent
                {
                    Id = Guid.NewGuid(),
                    TenantId = plan.TenantId,
                    ActorUserId = actorUserId,
                    EntityType = "PreventiveMaintenancePlan",
                    EntityId = plan.Id,
                    Action = "MissedScheduleCyclesConsolidated",
                    OccurredAtUtc = now,
                    DetailsJson = JsonSerializer.Serialize(new
                    {
                        plan.Code,
                        plan.AssetId,
                        FirstDueDate = dueOn,
                        NextScheduledDate = nextDueOn,
                        ConsolidatedCycles = skippedCycles
                    })
                });
            }

            plan.LastGeneratedAtUtc = now;
            plan.NextDueOn = nextDueOn;
            plan.Version++;
            plan.UpdatedAtUtc = now;
            plan.UpdatedByUserId = actorUserId;

            generated.Add(new GeneratedWorkOrderResponse(
                plan.Id,
                generatedWorkOrder.WorkOrder.Id,
                plan.AssetId,
                dueOn,
                plan.NextDueOn));
        }

        await db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        return new GenerateDueResponse(generated.Count, generated);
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
}
