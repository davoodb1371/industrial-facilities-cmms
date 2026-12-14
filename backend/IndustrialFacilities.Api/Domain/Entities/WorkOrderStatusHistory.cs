using IndustrialFacilities.Api.Domain.Enums;

namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class WorkOrderStatusHistory
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid WorkOrderId { get; set; }
    public WorkOrderStatus? FromStatus { get; set; }
    public WorkOrderStatus ToStatus { get; set; }
    public DateTimeOffset ChangedAtUtc { get; set; }
    public Guid ChangedByUserId { get; set; }
    public string? Comment { get; set; }
}