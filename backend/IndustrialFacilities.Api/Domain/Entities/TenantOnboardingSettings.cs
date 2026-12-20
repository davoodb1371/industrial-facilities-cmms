namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class TenantOnboardingSettings
{
    public Guid TenantId { get; set; }
    public string RequiredStepsJson { get; set; } = "[\"site\",\"asset\",\"workOrder\"]";
    public DateTimeOffset UpdatedAtUtc { get; set; }
    public Guid UpdatedByUserId { get; set; }
    public int Version { get; set; } = 1;
}
