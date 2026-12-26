using System.Text.Json;
using IndustrialFacilities.Api.Domain.Enums;

namespace IndustrialFacilities.Api.Features.Assets;

public sealed record CreateSiteRequest(
    string Code,
    string Name,
    string? Description,
    string? TimeZoneId);

public sealed record SiteResponse(
    Guid Id,
    string Code,
    string Name,
    string? Description,
    string TimeZoneId,
    bool IsActive,
    int Version);

public sealed record CreateAssetFamilyRequest(
    string Code,
    string Name,
    string? Description);

public sealed record AssetFamilyResponse(
    Guid Id,
    string Code,
    string Name,
    string? Description,
    bool IsActive,
    int Version);

public sealed record CreateAssetTypeRequest(
    string Code,
    string Name,
    string? Description,
    JsonElement? SpecificationSchema);

public sealed record AssetTypeResponse(
    Guid Id,
    Guid AssetFamilyId,
    string Code,
    string Name,
    string? Description,
    JsonElement SpecificationSchema,
    bool IsActive,
    int Version,
    string? FamilyCode = null);

public sealed record CreateFunctionalLocationRequest(
    string Code,
    string Name,
    string? Description,
    Guid? ParentLocationId);

public sealed record FunctionalLocationResponse(
    Guid Id,
    Guid SiteId,
    Guid? ParentLocationId,
    string Code,
    string Name,
    string? Description,
    bool IsActive,
    int Version);

public sealed record CreateAssetRequest(
    string Code,
    string Name,
    Guid SiteId,
    Guid AssetTypeId,
    Guid? FunctionalLocationId,
    Guid? ParentAssetId,
    string? TagNumber,
    string? Description,
    string? Manufacturer,
    string? Model,
    string? SerialNumber,
    AssetStatus? Status,
    AssetCriticality? Criticality,
    DateOnly? CommissionedOn,
    DateOnly? InstalledOn,
    JsonElement? Specifications);

public sealed record UpdateAssetRequest(
    int ExpectedVersion,
    string Name,
    Guid? FunctionalLocationId,
    string? TagNumber,
    string? Description,
    string? Manufacturer,
    string? Model,
    string? SerialNumber,
    AssetStatus Status,
    AssetCriticality Criticality,
    JsonElement Specifications);

public sealed record AssetResponse(
    Guid Id,
    Guid SiteId,
    Guid AssetTypeId,
    Guid? FunctionalLocationId,
    Guid? ParentAssetId,
    string Code,
    string? TagNumber,
    string Name,
    string? Description,
    string? Manufacturer,
    string? Model,
    string? SerialNumber,
    AssetStatus Status,
    AssetCriticality Criticality,
    DateOnly? CommissionedOn,
    DateOnly? InstalledOn,
    JsonElement Specifications,
    int Version);
