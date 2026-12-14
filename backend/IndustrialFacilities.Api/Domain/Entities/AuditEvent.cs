namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class AuditEvent
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid ActorUserId { get; set; }
    public string EntityType { get; set; } = string.Empty;
    public Guid EntityId { get; set; }
    public string Action { get; set; } = string.Empty;
    public DateTimeOffset OccurredAtUtc { get; set; }
    public string? CorrelationId { get; set; }
    public string DetailsJson { get; set; } = "{}";
}
