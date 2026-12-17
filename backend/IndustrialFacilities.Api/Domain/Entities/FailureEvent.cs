namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class FailureEvent
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid SiteId { get; set; }
    public Guid AssetId { get; set; }
    public Guid? WorkOrderId { get; set; }
    public string FailureModeCode { get; set; } = string.Empty;
    public string CauseCode { get; set; } = string.Empty;
    public string ConsequenceCode { get; set; } = string.Empty;
    public string ActionTaken { get; set; } = string.Empty;
    public string DowntimeCategory { get; set; } = string.Empty;
    public DateTimeOffset StartedAtUtc { get; set; }
    public DateTimeOffset? EndedAtUtc { get; set; }
    public int DowntimeMinutes { get; set; }
    public decimal? OperatingHoursAtFailure { get; set; }
    public Guid ReportedByUserId { get; set; }
    public DateTimeOffset RecordedAtUtc { get; set; }
    public int Version { get; set; } = 1;
}
