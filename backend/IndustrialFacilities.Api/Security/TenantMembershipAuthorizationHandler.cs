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

        var allowedRoleCodes = requirement.AllowedRoleCodes.ToArray();
        var hasRequiredRole = await db.TenantMembershipRoles
            .AsNoTracking()
            .Where(role => allowedRoleCodes.Contains(role.RoleCode))
            .Join(
                db.TenantMemberships
                    .AsNoTracking()
                    .Where(membership =>
                        membership.TenantId == tenantId &&
                        membership.UserId == userId &&
                        membership.IsActive &&
                        membership.RevokedAtUtc == null),
                role => role.MembershipId,
                membership => membership.Id,
                (role, membership) => membership.Id)
            .AnyAsync(cancellationToken);

        if (hasRequiredRole)
        {
            context.Succeed(requirement);
        }
    }
}
