namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class FormSubmission
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid TemplateId { get; set; }
    public int TemplateVersion { get; set; }
    public string TemplateCode { get; set; } = string.Empty;
    public string TemplateTitle { get; set; } = string.Empty;
    public Guid SiteId { get; set; }
    public Guid? AssetId { get; set; }
    public Guid? WorkOrderId { get; set; }
    public string ValuesJson { get; set; } = "{}";
    public string SchemaSnapshotJson { get; set; } = """{"fields":[]}""";
    public DateTimeOffset SubmittedAtUtc { get; set; }
    public Guid SubmittedByUserId { get; set; }
}
