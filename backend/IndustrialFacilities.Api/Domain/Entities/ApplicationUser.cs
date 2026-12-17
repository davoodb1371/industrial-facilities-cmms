using Microsoft.AspNetCore.Identity;

namespace IndustrialFacilities.Api.Domain.Entities;

/// <summary>
/// Global login account. Tenant permissions remain in TenantMembership and its role table.
/// </summary>
public sealed class ApplicationUser : IdentityUser<Guid>
{
    public bool IsDisabled { get; set; }
    public DateTimeOffset? DisabledAtUtc { get; set; }
}
