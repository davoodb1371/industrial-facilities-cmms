using Microsoft.AspNetCore.Authorization;

namespace IndustrialFacilities.Api.Security;

public sealed class TenantMembershipRequirement : IAuthorizationRequirement
{
    public TenantMembershipRequirement(params string[] allowedRoleCodes)
    {
        if (allowedRoleCodes.Length == 0)
        {
            throw new ArgumentException("At least one role code must be specified.", nameof(allowedRoleCodes));
        }

        if (allowedRoleCodes.Any(code => !TenantRoleCodes.All.Contains(code)))
        {
            throw new ArgumentException("One or more role codes are not recognized.", nameof(allowedRoleCodes));
        }

        AllowedRoleCodes = new HashSet<string>(allowedRoleCodes, StringComparer.Ordinal);
    }

    public IReadOnlySet<string> AllowedRoleCodes { get; }
}
