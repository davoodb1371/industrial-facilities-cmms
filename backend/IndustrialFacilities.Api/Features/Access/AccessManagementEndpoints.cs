using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Access;

public static class AccessManagementEndpoints
{
    public static IEndpointRouteBuilder MapAccessManagementEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/v1/access/members")
            .WithTags("AccessManagement")
            .RequireAuthorization(AuthenticationPolicies.TenantAdminOnly);

        group.MapGet("", ListMembers).WithName("ListTenantMembers");
        group.MapPut("/{userId:guid}", UpsertMember).WithName("UpsertTenantMember");
        group.MapDelete("/{userId:guid}", RevokeMember).WithName("RevokeTenantMember");
        return app;
    }

    private static async Task<IResult> ListMembers(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var memberships = await db.TenantMemberships.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId)
            .OrderBy(x => x.CreatedAtUtc)
            .ToListAsync(cancellationToken);
        var ids = memberships.Select(x => x.Id).ToArray();
        var roles = await db.TenantMembershipRoles.AsNoTracking()
            .Where(x => ids.Contains(x.MembershipId))
            .OrderBy(x => x.RoleCode)
            .ToListAsync(cancellationToken);
        var rolesByMembership = roles.GroupBy(x => x.MembershipId)
            .ToDictionary(x => x.Key, x => x.Select(role => role.RoleCode).ToArray());

        return Results.Ok(memberships.Select(member => new TenantMemberResponse(
            member.UserId,
            member.IsActive && member.RevokedAtUtc == null,
            rolesByMembership.GetValueOrDefault(member.Id, Array.Empty<string>()),
            member.CreatedAtUtc,
            member.Version)).ToList());
    }

    private static async Task<IResult> UpsertMember(
        Guid userId,
        UpsertTenantMemberRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (userId == Guid.Empty || request.RoleCodes is null || request.RoleCodes.Length == 0)
            return Invalid("roles", "شناسه کاربر و حداقل یک نقش باید مشخص شود.");

        var roles = request.RoleCodes.Select(x => x.Trim()).Distinct(StringComparer.Ordinal).ToArray();
        var unknown = roles.Where(x => !TenantRoleCodes.All.Contains(x)).ToArray();
        if (unknown.Length > 0) return Invalid("roles", "نقش نامعتبر: " + string.Join(", ", unknown));

        var membership = await db.TenantMemberships.SingleOrDefaultAsync(
            x => x.TenantId == actor.TenantId && x.UserId == userId,
            cancellationToken);
        var now = DateTimeOffset.UtcNow;
        if (membership is null)
        {
            membership = new TenantMembership
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                UserId = userId,
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                Version = 1
            };
            db.TenantMemberships.Add(membership);
        }
        else
        {
            if (!membership.IsActive && roles.Contains(TenantRoleCodes.TenantAdmin) == false && userId == actor.UserId)
                return Results.Conflict(new { error = "مدیر جاری نمی‌تواند دسترسی مدیریتی خودش را حذف کند." });
            membership.IsActive = true;
            membership.RevokedAtUtc = null;
            membership.Version++;
        }

        if (userId == actor.UserId && !roles.Contains(TenantRoleCodes.TenantAdmin))
        {
            var otherActiveAdmins = await (
                from item in db.TenantMemberships.AsNoTracking()
                join role in db.TenantMembershipRoles.AsNoTracking() on item.Id equals role.MembershipId
                where item.TenantId == actor.TenantId && item.UserId != actor.UserId &&
                      item.IsActive && item.RevokedAtUtc == null &&
                      role.RoleCode == TenantRoleCodes.TenantAdmin
                select item.Id).AnyAsync(cancellationToken);
            if (!otherActiveAdmins)
                return Results.Conflict(new { error = "حداقل یک مدیر فعال باید در سازمان باقی بماند." });
        }

        var previousRoles = await db.TenantMembershipRoles
            .Where(x => x.MembershipId == membership.Id)
            .ToListAsync(cancellationToken);
        db.TenantMembershipRoles.RemoveRange(previousRoles);
        foreach (var role in roles)
        {
            db.TenantMembershipRoles.Add(new TenantMembershipRole
            {
                MembershipId = membership.Id,
                RoleCode = role,
                AssignedAtUtc = now,
                AssignedByUserId = actor.UserId
            });
        }

        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "TenantMembership",
            EntityId = membership.Id,
            Action = "RolesUpdated",
            OccurredAtUtc = now,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = System.Text.Json.JsonSerializer.Serialize(new { userId, roles })
        });

        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "ذخیره نقش‌ها با تداخل هم‌زمان روبه‌رو شد؛ فهرست اعضا را تازه‌سازی کنید." });
        }

        return Results.Ok(new TenantMemberResponse(
            membership.UserId, membership.IsActive, roles, membership.CreatedAtUtc, membership.Version));
    }

    private static async Task<IResult> RevokeMember(
        Guid userId,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (userId == actor.UserId)
            return Results.Conflict(new { error = "برای جلوگیری از قفل‌شدن حساب، مدیر نمی‌تواند دسترسی خودش را از این صفحه لغو کند." });

        var membership = await db.TenantMemberships.SingleOrDefaultAsync(
            x => x.TenantId == actor.TenantId && x.UserId == userId,
            cancellationToken);
        if (membership is null) return Results.NotFound();

        var hasAdminRole = await db.TenantMembershipRoles.AnyAsync(
            x => x.MembershipId == membership.Id && x.RoleCode == TenantRoleCodes.TenantAdmin,
            cancellationToken);
        if (hasAdminRole)
        {
            var anotherAdmin = await (
                from item in db.TenantMemberships.AsNoTracking()
                join role in db.TenantMembershipRoles.AsNoTracking() on item.Id equals role.MembershipId
                where item.TenantId == actor.TenantId && item.UserId != userId &&
                      item.IsActive && item.RevokedAtUtc == null &&
                      role.RoleCode == TenantRoleCodes.TenantAdmin
                select item.Id).AnyAsync(cancellationToken);
            if (!anotherAdmin)
                return Results.Conflict(new { error = "لغو دسترسی آخرین مدیر مجاز نیست." });
        }

        membership.IsActive = false;
        membership.RevokedAtUtc = DateTimeOffset.UtcNow;
        membership.Version++;
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "TenantMembership",
            EntityId = membership.Id,
            Action = "Revoked",
            OccurredAtUtc = DateTimeOffset.UtcNow,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = System.Text.Json.JsonSerializer.Serialize(new { userId })
        });
        await db.SaveChangesAsync(cancellationToken);
        return Results.NoContent();
    }

    private static IResult Invalid(string key, string message) =>
        Results.ValidationProblem(new Dictionary<string, string[]> { [key] = [message] });
}

public sealed record UpsertTenantMemberRequest(string[] RoleCodes);

public sealed record TenantMemberResponse(
    Guid UserId,
    bool IsActive,
    IReadOnlyList<string> RoleCodes,
    DateTimeOffset CreatedAtUtc,
    int Version);
