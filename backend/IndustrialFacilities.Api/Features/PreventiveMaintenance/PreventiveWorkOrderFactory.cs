using System.Text.Json;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;

namespace IndustrialFacilities.Api.Features.PreventiveMaintenance;

public static class PreventiveWorkOrderFactory
{
    public static (WorkOrder WorkOrder, WorkOrderStatusHistory StatusHistory, AuditEvent AuditEvent) Create(
        PreventiveMaintenancePlan plan,
        Guid actorUserId,
        DateOnly dueOn,
        DateTimeOffset now)
    {
        var workOrderId = Guid.NewGuid();
        var safePlanCode = plan.Code.Length > 18 ? plan.Code[..18] : plan.Code;
        var workOrderSuffix = workOrderId.ToString("N")[..8];
        var workOrderNumber = $"PM-{safePlanCode}-{dueOn:yyyyMMdd}-{workOrderSuffix}";
        var dueAtUtc = new DateTimeOffset(dueOn.ToDateTime(TimeOnly.MinValue), TimeSpan.Zero);
        var description = $"Preventive maintenance generated from plan {plan.Code}: {plan.Title}. {plan.Description}";
        if (description.Length > 2000) description = description[..2000];

        var workOrder = new WorkOrder
        {
            Id = workOrderId,
            TenantId = plan.TenantId,
            SiteId = plan.SiteId,
            AssetId = plan.AssetId,
            FormTemplateId = plan.FormTemplateId,
            PreventiveMaintenancePlanId = plan.Id,
            WorkOrderNumber = workOrderNumber,
            Title = plan.Title,
            Description = description,
            WorkOrderType = WorkOrderType.Preventive,
            Priority = WorkOrderPriority.Medium,
            Status = WorkOrderStatus.Open,
            RequestedByUserId = actorUserId,
            RequestedAtUtc = now,
            ScheduledStartAtUtc = dueAtUtc,
            DueAtUtc = dueAtUtc,
            CreatedAtUtc = now,
            UpdatedAtUtc = now,
            Version = 1
        };

        var history = new WorkOrderStatusHistory
        {
            Id = Guid.NewGuid(),
            TenantId = plan.TenantId,
            WorkOrderId = workOrderId,
            FromStatus = null,
            ToStatus = WorkOrderStatus.Open,
            ChangedAtUtc = now,
            ChangedByUserId = actorUserId,
            Comment = $"Automatically generated from preventive-maintenance plan {plan.Code}."
        };

        var audit = new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = plan.TenantId,
            ActorUserId = actorUserId,
            EntityType = "WorkOrder",
            EntityId = workOrderId,
            Action = "GeneratedByPreventiveMaintenance",
            OccurredAtUtc = now,
            DetailsJson = JsonSerializer.Serialize(new
            {
                plan.Id,
                plan.Code,
                plan.AssetId,
                DueOn = dueOn,
                WorkOrderNumber = workOrderNumber
            })
        };

        return (workOrder, history, audit);
    }
}