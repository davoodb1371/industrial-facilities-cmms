using IndustrialFacilities.Api.Domain.Enums;

namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class Asset
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid SiteId { get; set; }
    public Guid AssetTypeId { get; set; }
    public Guid? FunctionalLocationId { get; set; }
    public Guid? ParentAssetId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string? TagNumber { get; set; }
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? Manufacturer { get; set; }
    public string? Model { get; set; }
    public string? SerialNumber { get; set; }
    public AssetStatus Status { get; set; } = AssetStatus.InService;
    public AssetCriticality Criticality { get; set; } = AssetCriticality.Medium;
    public DateOnly? CommissionedOn { get; set; }
    public DateOnly? InstalledOn { get; set; }
    public string SpecificationsJson { get; set; } = "{}";
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid CreatedByUserId { get; set; }
    public DateTimeOffset UpdatedAtUtc { get; set; }
    public Guid UpdatedByUserId { get; set; }
    public int Version { get; set; } = 1;
}
