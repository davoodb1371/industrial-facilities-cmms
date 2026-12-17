using System.ComponentModel.DataAnnotations;
using System.Data;
using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Security;

/// <summary>
/// Creates the first tenant administrator only through an explicit, one-time
/// deployment command. Passwords are supplied through deployment configuration
/// and are never persisted or written to audit logs in clear text.
/// </summary>
public sealed class TenantAdminBootstrapper(
    UserManager<ApplicationUser> users,
    FacilitiesDbContext db)
{
    public async Task<Guid> BootstrapAsync(
        string organizationCode,
        string email,
        string displayName,
        string password,
        CancellationToken cancellationToken = default)
    {
        var normalizedOrganizationCode = organizationCode.Trim().ToUpperInvariant();
        var normalizedEmail = email.Trim();
        var normalizedDisplayName = displayName.Trim();

        if (normalizedOrganizationCode.Length is 0 or > 40)
            throw new ArgumentException("A valid organization code is required.", nameof(organizationCode));
        if (normalizedEmail.Length is 0 or > 254 ||
            !new EmailAddressAttribute().IsValid(normalizedEmail))
            throw new ArgumentException("A valid email address is required.", nameof(email));
        if (normalizedDisplayName.Length is 0 or > 160)
            throw new ArgumentException("A display name up to 160 characters is required.", nameof(displayName));
        if (string.IsNullOrWhiteSpace(password))
            throw new ArgumentException("A bootstrap password is required.", nameof(password));

        await using var transaction = await db.Database.BeginTransactionAsync(
            IsolationLevel.Serializable,
            cancellationToken);

        try
        {
            var tenant = await db.Tenants.SingleOrDefaultAsync(
                item => item.Code == normalizedOrganizationCode,
                cancellationToken);
            if (tenant is null)
                throw new InvalidOperationException(
                    $"Organization '{normalizedOrganizationCode}' does not exist. Create the organization before bootstrapping its administrator.");

            var alreadyHasAdministrator = await (
                from candidateMembership in db.TenantMemberships.AsNoTracking()
                join role in db.TenantMembershipRoles.AsNoTracking()
                    on candidateMembership.Id equals role.MembershipId
                where candidateMembership.TenantId == tenant.Id &&
                      candidateMembership.IsActive &&
                      candidateMembership.RevokedAtUtc == null &&
                      role.RoleCode == TenantRoleCodes.TenantAdmin
                select candidateMembership.Id).AnyAsync(cancellationToken);

            if (alreadyHasAdministrator)
                throw new InvalidOperationException(
                    $"Organization '{normalizedOrganizationCode}' already has an active tenant administrator. Bootstrap is one-time.");

            if (await users.FindByEmailAsync(normalizedEmail) is not null)
                throw new InvalidOperationException(
                    $"An Identity account for '{normalizedEmail}' already exists. Bootstrap will not attach or overwrite an existing account.");

            var user = new ApplicationUser
            {
                Id = Guid.NewGuid(),
                UserName = normalizedEmail,
                Email = normalizedEmail,
                EmailConfirmed = true,
                LockoutEnabled = true
            };

            var createResult = await users.CreateAsync(user, password);
            if (!createResult.Succeeded)
            {
                var errors = string.Join(
                    "; ",
                    createResult.Errors.Select(error => error.Description));
                throw new InvalidOperationException(
                    "The initial administrator account could not be created: " + errors);
            }

            var now = DateTimeOffset.UtcNow;
            var membership = new TenantMembership
            {
                Id = Guid.NewGuid(),
                TenantId = tenant.Id,
                UserId = user.Id,
                DisplayName = normalizedDisplayName,
                Email = normalizedEmail,
                IsActive = true,
                CreatedAtUtc = now,
                Version = 1
            };

            db.TenantMemberships.Add(membership);
            db.TenantMembershipRoles.Add(new TenantMembershipRole
            {
                MembershipId = membership.Id,
                RoleCode = TenantRoleCodes.TenantAdmin,
                AssignedAtUtc = now
            });
            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = tenant.Id,
                ActorUserId = user.Id,
                EntityType = "TenantMembership",
                EntityId = membership.Id,
                Action = "InitialTenantAdminBootstrapped",
                OccurredAtUtc = now,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    userId = user.Id,
                    email = normalizedEmail,
                    source = "one-time-deployment-bootstrap"
                })
            });

            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return user.Id;
        }
        catch
        {
            await transaction.RollbackAsync(cancellationToken);
            throw;
        }
    }
}
