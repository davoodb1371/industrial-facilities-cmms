namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class AssetFormTemplateLink
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid SiteId { get; set; }
    public Guid AssetId { get; set; }
    public Guid FormTemplateId { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid CreatedByUserId { get; set; }
    public int Version { get; set; } = 1;
}
