using IndustrialFacilities.Api.Domain.Enums;

namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class PreventiveMaintenancePlan
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid SiteId { get; set; }
    public Guid AssetId { get; set; }
    public Guid? FormTemplateId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public MaintenanceFrequency Frequency { get; set; }
    public int IntervalValue { get; set; }
    public int AnchorDayOfMonth { get; set; }
    public bool AnchorIsMonthEnd { get; set; }
    public DateOnly NextDueOn { get; set; }
    public int LeadTimeDays { get; set; }
    public bool AutoGenerateWorkOrder { get; set; } = true;
    public bool IsActive { get; set; } = true;
    public DateTimeOffset? LastGeneratedAtUtc { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid CreatedByUserId { get; set; }
    public DateTimeOffset UpdatedAtUtc { get; set; }
    public Guid UpdatedByUserId { get; set; }
    public int Version { get; set; } = 1;
}