namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class TenantUserOnboardingProgress
{
    public Guid TenantId { get; set; }
    public Guid UserId { get; set; }
    public string CompletedStepsJson { get; set; } = "[]";
    public bool HasContinuedToWorkspace { get; set; }
    public DateTimeOffset UpdatedAtUtc { get; set; }
    public int Version { get; set; } = 1;
}
