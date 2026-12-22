namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class AssetBillOfMaterialItem
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid SiteId { get; set; }
    public Guid AssetId { get; set; }
    public Guid? ParentItemId { get; set; }
    public Guid? LinkedAssetId { get; set; }
    public string? ReferenceSourceCode { get; set; }
    public string PartNumber { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal? Quantity { get; set; }
    public string Unit { get; set; } = "عدد";
    public string? Manufacturer { get; set; }
    public string? Model { get; set; }
    public string? Revision { get; set; }
    public string? ReferenceDocument { get; set; }
    public string? ManufacturerPartNumber { get; set; }
    public string? UsageLocation { get; set; }
    public string Importance { get; set; } = "ReviewRequired";
    public int? ReplacementIntervalValue { get; set; }
    public string? ReplacementIntervalUnit { get; set; }
    public string? ReplacementCondition { get; set; }
    public string? InventoryItemCode { get; set; }
    public string VerificationStatus { get; set; } = "NeedsReview";
    public string? EvidenceSource { get; set; }
    public bool IsCritical { get; set; }
    public bool IsConsumable { get; set; }
    public int SortOrder { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid CreatedByUserId { get; set; }
    public DateTimeOffset UpdatedAtUtc { get; set; }
    public Guid UpdatedByUserId { get; set; }
    public int Version { get; set; } = 1;
}
