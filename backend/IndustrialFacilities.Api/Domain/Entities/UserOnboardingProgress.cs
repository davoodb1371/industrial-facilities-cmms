namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class UserOnboardingProgress
{
    public Guid Id { get; set; }
    public Guid TenantId { get; set; }
    public Guid UserId { get; set; }
    public string CompletedStepsJson { get; set; } = "[]";
    public DateTimeOffset UpdatedAtUtc { get; set; }
    public int Version { get; set; } = 1;
}
