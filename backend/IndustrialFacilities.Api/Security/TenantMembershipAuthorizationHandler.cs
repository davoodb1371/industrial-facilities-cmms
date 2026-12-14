using System.Security.Claims;
using IndustrialFacilities.Api.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Security;

public sealed class TenantMembershipAuthorizationHandler(
    FacilitiesDbContext db,
    IHttpContextAccessor httpContextAccessor)
    : AuthorizationHandler<TenantMembershipRequirement>
{
    protected override async Task HandleRequirementAsync(
        AuthorizationHandlerContext context,
        TenantMembershipRequirement requirement)
    {
        var userIdValue = context.User.FindFirstValue("sub");
        var tenantIdValue = context.User.FindFirstValue("tenant_id");

        if (!Guid.TryParse(userIdValue, out var userId) ||
            !Guid.TryParse(tenantIdValue, out var tenantId))
        {
            return;
        }

        var cancellationToken = httpContextAccessor.HttpContext?.RequestAborted
            ?? CancellationToken.None;

        var membershipId = await db.TenantMemberships
            .AsNoTracking()
            .Where(m => m.TenantId == tenantId &&
                        m.UserId == userId &&
                        m.IsActive &&
                        m.RevokedAtUtc == null)
            .Select(m => m.Id)
            .SingleOrDefaultAsync(cancellationToken);

        if (membershipId == Guid.Empty)
        {
            return;
        }

        var allowedRoleCodes = requirement.AllowedRoleCodes.ToArray();
        var hasRequiredRole = await db.TenantMembershipRoles
            .AsNoTracking()
            .AnyAsync(
                role => role.MembershipId == membershipId &&
                        allowedRoleCodes.Contains(role.RoleCode),
                cancellationToken);

        if (hasRequiredRole)
        {
            context.Succeed(requirement);
        }
    }
}
