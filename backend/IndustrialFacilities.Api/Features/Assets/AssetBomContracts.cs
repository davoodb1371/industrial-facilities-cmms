namespace IndustrialFacilities.Api.Features.Assets;

public sealed record CreateAssetBomItemRequest(
    string ItemCode,
    string Name,
    string? Manufacturer,
    string? ManufacturerPartNumber,
    decimal Quantity,
    string Unit,
    bool IsCriticalSpare,
    string? Notes,
    string? UsageLocation = null,
    string? Importance = null,
    int? ReplacementIntervalValue = null,
    string? ReplacementIntervalUnit = null,
    string? ReplacementCondition = null,
    string? InventoryItemCode = null,
    string? VerificationStatus = null,
    string? EvidenceSource = null);

public sealed record UpdateAssetBomItemRequest(
    int ExpectedVersion,
    string Name,
    string? Manufacturer,
    string? ManufacturerPartNumber,
    decimal? Quantity,
    string Unit,
    bool IsCriticalSpare,
    string? Notes,
    string? UsageLocation = null,
    string? Importance = null,
    int? ReplacementIntervalValue = null,
    string? ReplacementIntervalUnit = null,
    string? ReplacementCondition = null,
    string? InventoryItemCode = null,
    string? VerificationStatus = null,
    string? EvidenceSource = null);

public sealed record DeleteAssetBomItemRequest(int ExpectedVersion);

public sealed record AssetBomItemResponse(
    Guid Id,
    Guid AssetId,
    string ItemCode,
    string Name,
    string? Manufacturer,
    string? ManufacturerPartNumber,
    decimal? Quantity,
    string Unit,
    bool IsCriticalSpare,
    string? Notes,
    int Version,
    string? UsageLocation,
    string Importance,
    int? ReplacementIntervalValue,
    string? ReplacementIntervalUnit,
    string? ReplacementCondition,
    string? InventoryItemCode,
    string VerificationStatus,
    string? EvidenceSource);
