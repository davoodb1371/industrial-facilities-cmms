namespace IndustrialFacilities.Api.Features.Assets;

public sealed record CreateAssetBomItemRequest(
    string ItemCode,
    string Name,
    string? Manufacturer,
    string? ManufacturerPartNumber,
    decimal Quantity,
    string Unit,
    bool IsCriticalSpare,
    string? Notes);

public sealed record UpdateAssetBomItemRequest(
    int ExpectedVersion,
    string Name,
    string? Manufacturer,
    string? ManufacturerPartNumber,
    decimal Quantity,
    string Unit,
    bool IsCriticalSpare,
    string? Notes);

public sealed record DeleteAssetBomItemRequest(int ExpectedVersion);

public sealed record AssetBomItemResponse(
    Guid Id,
    Guid AssetId,
    string ItemCode,
    string Name,
    string? Manufacturer,
    string? ManufacturerPartNumber,
    decimal Quantity,
    string Unit,
    bool IsCriticalSpare,
    string? Notes,
    int Version);
