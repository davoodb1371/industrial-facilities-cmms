namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class PreventiveMaintenanceOccurrence
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid PlanId { get; set; }
    public Guid AssetId { get; set; }
    public Guid WorkOrderId { get; set; }
    public DateOnly DueOn { get; set; }
    public DateTimeOffset GeneratedAtUtc { get; set; }
    public Guid GeneratedByUserId { get; set; }
}