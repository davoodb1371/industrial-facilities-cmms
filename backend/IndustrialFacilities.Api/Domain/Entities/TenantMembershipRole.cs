namespace IndustrialFacilities.Api.Domain.Entities;

public sealed class TenantMembershipRole
{
    public Guid MembershipId { get; set; }
    public string RoleCode { get; set; } = string.Empty;
    public DateTimeOffset AssignedAtUtc { get; set; }
    public Guid? AssignedByUserId { get; set; }
}
