namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class AssetType
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid AssetFamilyId { get; set; }
    public string Code { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string SpecificationSchemaJson { get; set; } = """{"fields":[]}""";
    public bool IsActive { get; set; } = true;
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid CreatedByUserId { get; set; }
    public int Version { get; set; } = 1;
}
