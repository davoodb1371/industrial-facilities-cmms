using System.ComponentModel.DataAnnotations;
using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Identity;

/// <summary>
/// One-time, operator-invoked bootstrap. There is deliberately no public registration endpoint.
/// </summary>
public sealed class IdentityBootstrapService(
    UserManager<ApplicationUser> users,
    FacilitiesDbContext facilities,
    IConfiguration configuration)
{
    public async Task BootstrapTenantAdminAsync(CancellationToken cancellationToken = default)
    {
        var tenantValue = configuration["Identity:Bootstrap:TenantId"];
        var username = configuration["Identity:Bootstrap:UserName"]?.Trim();
        var email = configuration["Identity:Bootstrap:Email"]?.Trim().ToLowerInvariant();
        var password = configuration["Identity:Bootstrap:Password"];
        var displayName = configuration["Identity:Bootstrap:DisplayName"]?.Trim();

        if (!Guid.TryParse(tenantValue, out var tenantId) ||
            string.IsNullOrWhiteSpace(username) ||
            string.IsNullOrWhiteSpace(email) ||
            string.IsNullOrWhiteSpace(password) ||
            string.IsNullOrWhiteSpace(displayName))
        {
            throw new InvalidOperationException(
                "Bootstrap requires Identity:Bootstrap:TenantId, UserName, Email, DisplayName and Password from a protected environment or secret store.");
        }

        if (password.Length < 12 || !new EmailAddressAttribute().IsValid(email))
            throw new InvalidOperationException("Bootstrap password must contain at least 12 characters and the email must be valid.");

        var tenant = await facilities.Tenants.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == tenantId && x.IsActive, cancellationToken);
        if (tenant is null)
            throw new InvalidOperationException("The selected active tenant does not exist.");

        var existingAdmin = await (
            from membership in facilities.TenantMemberships.AsNoTracking()
            join role in facilities.TenantMembershipRoles.AsNoTracking()
                on membership.Id equals role.MembershipId
            where membership.TenantId == tenantId &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  role.RoleCode == TenantRoleCodes.TenantAdmin
            select membership.Id).AnyAsync(cancellationToken);
        if (existingAdmin)
            throw new InvalidOperationException("This tenant already has an active TenantAdmin; bootstrap is one-time only.");

        if (await users.FindByNameAsync(username) is not null ||
            await users.FindByEmailAsync(email) is not null)
            throw new InvalidOperationException("The bootstrap username or email is already registered.");

        var user = new ApplicationUser
        {
            Id = Guid.NewGuid(),
            UserName = username,
            Email = email,
            EmailConfirmed = true,
            IsDisabled = false
        };

        var created = await users.CreateAsync(user, password);
        if (!created.Succeeded)
        {
            var errors = string.Join("; ", created.Errors.Select(x => x.Code + ": " + x.Description));
            throw new InvalidOperationException("TenantAdmin account creation failed: " + errors);
        }

        try
        {
            await using var transaction = await facilities.Database.BeginTransactionAsync(cancellationToken);
            var now = DateTimeOffset.UtcNow;
            var membership = new TenantMembership
            {
                Id = Guid.NewGuid(),
                TenantId = tenantId,
                UserId = user.Id,
                DisplayName = displayName,
                Email = email,
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = user.Id,
                Version = 1
            };
            facilities.TenantMemberships.Add(membership);
            facilities.TenantMembershipRoles.Add(new TenantMembershipRole
            {
                MembershipId = membership.Id,
                RoleCode = TenantRoleCodes.TenantAdmin,
                AssignedAtUtc = now,
                AssignedByUserId = user.Id
            });
            facilities.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = tenantId,
                ActorUserId = user.Id,
                EntityType = "TenantMembership",
                EntityId = membership.Id,
                Action = "BootstrapTenantAdmin",
                OccurredAtUtc = now,
                DetailsJson = JsonSerializer.Serialize(new { userId = user.Id, username, email })
            });

            await facilities.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
        }
        catch
        {
            await users.DeleteAsync(user);
            throw;
        }
    }
}
