using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Data;

/// <summary>
/// Identity and OpenIddict storage. Operational CMMS data remains in FacilitiesDbContext.
/// </summary>
public sealed class AuthenticationDbContext(
    DbContextOptions<AuthenticationDbContext> options)
    : IdentityDbContext<ApplicationUser, IdentityRole<Guid>, Guid>(options)
{
    protected override void OnModelCreating(ModelBuilder builder)
    {
        base.OnModelCreating(builder);

        builder.Entity<ApplicationUser>(entity =>
        {
            entity.Property(user => user.IsDisabled)
                .HasDefaultValue(false)
                .IsRequired();
            entity.Property(user => user.DisabledAtUtc);
        });
    }
}
