namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class AssetMeterReading
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid SiteId { get; set; }
    public Guid AssetId { get; set; }
    public string MeterCode { get; set; } = string.Empty;
    public string UnitCode { get; set; } = string.Empty;
    public decimal Value { get; set; }
    public DateTimeOffset ReadingAtUtc { get; set; }
    public DateTimeOffset RecordedAtUtc { get; set; }
    public Guid RecordedByUserId { get; set; }
    public string? SourceCode { get; set; }
    public string? CounterResetReason { get; set; }
    public int Version { get; set; } = 1;
}
