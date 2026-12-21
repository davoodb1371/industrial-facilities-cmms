using Microsoft.AspNetCore.Identity;

namespace IndustrialFacilities.Api.Domain.Entities;

/// <summary>
/// Global sign-in account. Tenant roles and permissions remain in
/// TenantMembership/TenantMembershipRole, never in global Identity roles.
/// </summary>
public sealed class ApplicationUser : IdentityUser<Guid>
{
}
