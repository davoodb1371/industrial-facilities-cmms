using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Features.PreventiveMaintenance;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

public sealed class PreventiveWorkOrderFactoryTests
{
    [Fact]
    public void Generated_work_order_is_preventive_and_scoped_to_plan_asset_and_tenant()
    {
        var plan = new PreventiveMaintenancePlan
        {
            Id = Guid.NewGuid(), TenantId = Guid.NewGuid(), SiteId = Guid.NewGuid(), AssetId = Guid.NewGuid(),
            FormTemplateId = Guid.NewGuid(),
            Code = "PM-PUMP-01", Title = "Monthly pump inspection", Description = "Inspect seals and bearings"
        };
        var dueOn = new DateOnly(2027, 3, 31);
        var now = DateTimeOffset.UtcNow;
        var generated = PreventiveWorkOrderFactory.Create(plan, Guid.NewGuid(), dueOn, now);

        Assert.Equal(plan.TenantId, generated.WorkOrder.TenantId);
        Assert.Equal(plan.SiteId, generated.WorkOrder.SiteId);
        Assert.Equal<Guid?>(plan.AssetId, generated.WorkOrder.AssetId);
        Assert.Equal(plan.FormTemplateId, generated.WorkOrder.FormTemplateId);
        Assert.Equal(WorkOrderType.Preventive, generated.WorkOrder.WorkOrderType);
        Assert.Equal(WorkOrderPriority.Medium, generated.WorkOrder.Priority);
        Assert.Equal(WorkOrderStatus.Open, generated.WorkOrder.Status);
        Assert.Equal(dueOn, DateOnly.FromDateTime(generated.WorkOrder.DueAtUtc!.Value.UtcDateTime));
        Assert.StartsWith("PM-PM-PUMP-01-20270331-", generated.WorkOrder.WorkOrderNumber);
    }

    [Fact]
    public void Generated_work_order_has_initial_history_and_audit_event()
    {
        var plan = new PreventiveMaintenancePlan
        {
            Id = Guid.NewGuid(), TenantId = Guid.NewGuid(), SiteId = Guid.NewGuid(), AssetId = Guid.NewGuid(),
            Code = "PM-AHU", Title = "AHU service"
        };
        var actor = Guid.NewGuid();
        var generated = PreventiveWorkOrderFactory.Create(plan, actor, new DateOnly(2027, 4, 15), DateTimeOffset.UtcNow);

        Assert.Equal(generated.WorkOrder.Id, generated.StatusHistory.WorkOrderId);
        Assert.Equal(WorkOrderStatus.Open, generated.StatusHistory.ToStatus);
        Assert.Equal(actor, generated.StatusHistory.ChangedByUserId);
        Assert.Equal(generated.WorkOrder.Id, generated.AuditEvent.EntityId);
        Assert.Equal("WorkOrder", generated.AuditEvent.EntityType);
        Assert.Equal("GeneratedByPreventiveMaintenance", generated.AuditEvent.Action);
    }
}