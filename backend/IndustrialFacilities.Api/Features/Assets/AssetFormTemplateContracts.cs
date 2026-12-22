using System.Text.Json;

namespace IndustrialFacilities.Api.Features.Assets;

public sealed record AttachAssetFormTemplateRequest(Guid FormTemplateId);
public sealed record AssetFormTemplateResponse(
    Guid Id, string Code, string Title, string Category,
    string? Description, int Version, JsonElement Schema);
public sealed record UpdateAssetFormTemplateRequest(
    int ExpectedVersion, string Title, string Category,
    string? Description, JsonElement Schema);
