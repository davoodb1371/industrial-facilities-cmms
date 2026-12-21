using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using System.ComponentModel.DataAnnotations;
using Microsoft.EntityFrameworkCore;
using Microsoft.AspNetCore.Identity;
using OpenIddict.Abstractions;

namespace IndustrialFacilities.Api.Features.Access;

public static class AccessManagementEndpoints
{
    public static IEndpointRouteBuilder MapAccessManagementEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/v1/access/members")
            .WithTags("AccessManagement")
            .RequireAuthorization(AuthenticationPolicies.TenantAdminOnly);

        group.MapGet("", ListMembers).WithName("ListTenantMembers");
        group.MapGet("/invitations", ListInvitations).WithName("ListTenantInvitations");
        group.MapPost("/invitations", CreateInvitation).WithName("CreateTenantInvitation");
        group.MapDelete("/invitations/{invitationId:guid}", RevokeInvitation).WithName("RevokeTenantInvitation");
        group.MapPut("/{userId:guid}", UpsertMember).WithName("UpsertTenantMember");
        group.MapDelete("/{userId:guid}", RevokeMember).WithName("RevokeTenantMember");
        return app;
    }

    private static async Task<IResult> ListInvitations(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var now = DateTimeOffset.UtcNow;
        var invitations = await db.TenantInvitations.AsNoTracking()
            .Where(item => item.TenantId == actor.TenantId &&
                           item.AcceptedAtUtc == null &&
                           item.RevokedAtUtc == null &&
                           item.ExpiresAtUtc > now)
            .OrderByDescending(item => item.CreatedAtUtc)
            .Select(item => new TenantInvitationResponse(
                item.Id,
                item.Email,
                item.DisplayName,
                item.RoleCodesJson,
                item.CreatedAtUtc,
                item.ExpiresAtUtc))
            .ToListAsync(cancellationToken);
        return Results.Ok(invitations);
    }

    private static async Task<IResult> CreateInvitation(
        CreateTenantInvitationRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        IConfiguration configuration,
        ITransactionalEmailSender emailSender,
        CancellationToken cancellationToken)
    {
        var email = request.Email?.Trim();
        var displayName = request.DisplayName?.Trim();
        if (string.IsNullOrWhiteSpace(email) ||
            email.Length > 254 ||
            !new EmailAddressAttribute().IsValid(email))
        {
            return Invalid("email", "نشانی ایمیل معتبر الزامی است.");
        }
        if (string.IsNullOrWhiteSpace(displayName) || displayName.Length > 160)
            return Invalid("displayName", "نام نمایشی معتبر و حداکثر ۱۶۰ نویسه الزامی است.");
        if (request.RoleCodes is null || request.RoleCodes.Length == 0)
            return Invalid("roles", "حداقل یک نقش باید انتخاب شود.");

        var normalizedEmail = email.ToUpperInvariant();
        var roles = request.RoleCodes.Select(value => value.Trim())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var unknown = roles.Where(value => !TenantRoleCodes.All.Contains(value)).ToArray();
        if (unknown.Length > 0)
            return Invalid("roles", "نقش نامعتبر: " + string.Join(", ", unknown));

        var baseUrl = configuration["Email:PublicBaseUrl"];
        if (!Uri.TryCreate(baseUrl, UriKind.Absolute, out var publicUri) ||
            publicUri.Scheme != Uri.UriSchemeHttps ||
            string.IsNullOrWhiteSpace(publicUri.Host))
        {
            return Results.Problem(
                statusCode: StatusCodes.Status503ServiceUnavailable,
                title: "نشانی امن دعوت سازمانی پیکربندی نشده است.",
                detail: "Email:PublicBaseUrl باید یک نشانی HTTPS معتبر باشد.");
        }

        var alreadyMember = await db.TenantMemberships.AsNoTracking().AnyAsync(
            item => item.TenantId == actor.TenantId &&
                    item.IsActive &&
                    item.RevokedAtUtc == null &&
                    item.Email != null &&
                    item.Email.ToUpper() == normalizedEmail,
            cancellationToken);
        if (alreadyMember)
            return Results.Conflict(new { error = "این ایمیل از قبل عضو فعال همین سازمان است." });

        var now = DateTimeOffset.UtcNow;
        var existingInvitations = await db.TenantInvitations
            .Where(item => item.TenantId == actor.TenantId &&
                           item.NormalizedEmail == normalizedEmail &&
                           item.AcceptedAtUtc == null &&
                           item.RevokedAtUtc == null)
            .ToListAsync(cancellationToken);
        foreach (var oldInvitation in existingInvitations)
            oldInvitation.RevokedAtUtc = now;

        var token = Base64Url(RandomNumberGenerator.GetBytes(32));
        var invitation = new TenantInvitation
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            Email = email,
            NormalizedEmail = normalizedEmail,
            DisplayName = displayName,
            TokenHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token))),
            RoleCodesJson = JsonSerializer.Serialize(roles),
            CreatedAtUtc = now,
            CreatedByUserId = actor.UserId,
            ExpiresAtUtc = now.AddHours(48)
        };

        await using (var transaction = await db.Database.BeginTransactionAsync(
            System.Data.IsolationLevel.Serializable,
            cancellationToken))
        {
            db.TenantInvitations.Add(invitation);
            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                ActorUserId = actor.UserId,
                EntityType = "TenantInvitation",
                EntityId = invitation.Id,
                Action = "InvitationCreated",
                OccurredAtUtc = now,
                CorrelationId = httpContext.TraceIdentifier,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    invitation.Email,
                    invitation.DisplayName,
                    roles,
                    invitation.ExpiresAtUtc
                })
            });
            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
        }

        var inviteUrl = publicUri.AbsoluteUri.TrimEnd('/') +
            "/account/invitations/accept?token=" + Uri.EscapeDataString(token);
        var safeName = WebUtility.HtmlEncode(displayName);
        var safeUrl = WebUtility.HtmlEncode(inviteUrl);
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>دعوت به DABERIA</title></head>
            <body>
              <main>
                <h1>دعوت به سازمان در DABERIA</h1>
                <p>{safeName} عزیز،</p>
                <p>برای فعال‌کردن عضویت سازمانی خود و تعیین رمز عبور، از پیوند زیر استفاده کنید.</p>
                <p><a href="{safeUrl}">پذیرش دعوت و ساخت حساب</a></p>
                <p>این پیوند تا ۴۸ ساعت و فقط یک‌بار معتبر است.</p>
                <p>اگر این دعوت را انتظار نداشتید، این پیام را نادیده بگیرید.</p>
              </main>
            </body>
            </html>
            """;

        try
        {
            await emailSender.SendAsync(
                email,
                "دعوت سازمانی DABERIA",
                html,
                cancellationToken);
        }
        catch
        {
            invitation.RevokedAtUtc = DateTimeOffset.UtcNow;
            await db.SaveChangesAsync(cancellationToken);
            return Results.Problem(
                statusCode: StatusCodes.Status503ServiceUnavailable,
                title: "ارسال دعوت‌نامه انجام نشد.",
                detail: "تنظیمات سرویس ایمیل را بررسی کنید و دوباره تلاش کنید.");
        }

        return Results.Accepted(
            $"/api/v1/access/members/invitations/{invitation.Id}",
            new
            {
                invitation.Id,
                invitation.Email,
                invitation.ExpiresAtUtc,
                message = "دعوت‌نامه ارسال شد؛ پیوند پذیرش فقط به ایمیل گیرنده ارسال شده است."
            });
    }

    private static async Task<IResult> RevokeInvitation(
        Guid invitationId,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var invitation = await db.TenantInvitations.SingleOrDefaultAsync(
            item => item.Id == invitationId && item.TenantId == actor.TenantId,
            cancellationToken);
        if (invitation is null) return Results.NotFound();
        if (invitation.AcceptedAtUtc is not null)
            return Results.Conflict(new { error = "دعوت پذیرفته‌شده قابل لغو نیست؛ دسترسی عضو را لغو کنید." });
        if (invitation.RevokedAtUtc is not null) return Results.NoContent();

        invitation.RevokedAtUtc = DateTimeOffset.UtcNow;
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "TenantInvitation",
            EntityId = invitation.Id,
            Action = "InvitationRevoked",
            OccurredAtUtc = invitation.RevokedAtUtc.Value,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(new { invitation.Email })
        });
        await db.SaveChangesAsync(cancellationToken);
        return Results.NoContent();
    }

    private static string Base64Url(byte[] value) =>
        Convert.ToBase64String(value).TrimEnd('=').Replace('+', '-').Replace('/', '_');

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
            member.DisplayName,
            member.Email,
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
        var displayName = request.DisplayName?.Trim();
        var email = string.IsNullOrWhiteSpace(request.Email) ? null : request.Email.Trim().ToLowerInvariant();
        if (userId == Guid.Empty || string.IsNullOrWhiteSpace(displayName) || displayName.Length > 160)
            return Invalid("displayName", "شناسه کاربر و نام نمایشی معتبر الزامی است.");
        if (email is { Length: > 254 } || (email is not null && !new EmailAddressAttribute().IsValid(email)))
            return Invalid("email", "نشانی ایمیل واردشده معتبر نیست.");
        if (request.RoleCodes is null || request.RoleCodes.Length == 0)
            return Invalid("roles", "حداقل یک نقش باید انتخاب شود.");

        var duplicateEmail = email is not null && await db.TenantMemberships.AsNoTracking().AnyAsync(
            x => x.TenantId == actor.TenantId && x.UserId != userId &&
                 x.IsActive && x.Email != null && x.Email.ToLower() == email,
            cancellationToken);
        if (duplicateEmail)
            return Results.Conflict(new { error = "این ایمیل قبلاً به عضو دیگری در همین سازمان اختصاص یافته است." });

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
                DisplayName = displayName,
                Email = email,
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
            membership.DisplayName = displayName;
            membership.Email = email;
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
            DetailsJson = System.Text.Json.JsonSerializer.Serialize(new { userId, displayName, email, roles })
        });

        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateException)
        {
            return Results.Conflict(new { error = "ذخیره نقش‌ها با تداخل هم‌زمان روبه‌رو شد؛ فهرست اعضا را تازه‌سازی کنید." });
        }

        return Results.Ok(new TenantMemberResponse(
            membership.UserId, membership.DisplayName, membership.Email, membership.IsActive, roles, membership.CreatedAtUtc, membership.Version));
    }

    private static async Task<IResult> RevokeMember(
        Guid userId,
        FacilitiesDbContext db,
        UserManager<ApplicationUser> users,
        IOpenIddictAuthorizationManager authorizations,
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

        // OpenIddict authorization records are linked to the global Identity subject,
        // not to a tenant membership row. Revoke every grant for this account so an
        // old refresh token cannot become usable again if the membership is reactivated.
        // This intentionally signs the user out of all tenants on all clients.
        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);
        var targetUser = await users.FindByIdAsync(userId.ToString("D"));
        if (targetUser is not null)
        {
            var stampResult = await users.UpdateSecurityStampAsync(targetUser);
            if (!stampResult.Succeeded)
            {
                await transaction.RollbackAsync(cancellationToken);
                return Results.Conflict(new
                {
                    error = "نشست‌های Identity کاربر به‌طور کامل باطل نشدند؛ عملیات لغو عضویت انجام نشد."
                });
            }
        }

        var revokedAuthorizationCount = 0;
        await foreach (var authorization in authorizations.FindBySubjectAsync(
            userId.ToString("D"),
            cancellationToken))
        {
            if (!await authorizations.TryRevokeAsync(authorization, cancellationToken))
            {
                await transaction.RollbackAsync(cancellationToken);
                return Results.Conflict(new
                {
                    error = "نشست‌های فعال کاربر به‌طور کامل لغو نشدند؛ عملیات لغو عضویت انجام نشد."
                });
            }

            revokedAuthorizationCount++;
        }

        var now = DateTimeOffset.UtcNow;
        membership.IsActive = false;
        membership.RevokedAtUtc = now;
        membership.Version++;
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = "TenantMembership",
            EntityId = membership.Id,
            Action = "Revoked",
            OccurredAtUtc = now,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = System.Text.Json.JsonSerializer.Serialize(new
            {
                userId,
                revokedAuthorizationCount
            })
        });
        await db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        return Results.NoContent();
    }

    private static IResult Invalid(string key, string message) =>
        Results.ValidationProblem(new Dictionary<string, string[]> { [key] = [message] });
}

public sealed record CreateTenantInvitationRequest(string DisplayName, string Email, string[] RoleCodes);

public sealed record TenantInvitationResponse(
    Guid Id,
    string Email,
    string DisplayName,
    string RoleCodesJson,
    DateTimeOffset CreatedAtUtc,
    DateTimeOffset ExpiresAtUtc);

public sealed record UpsertTenantMemberRequest(string DisplayName, string? Email, string[] RoleCodes);

public sealed record TenantMemberResponse(
    Guid UserId,
    string? DisplayName,
    string? Email,
    bool IsActive,
    IReadOnlyList<string> RoleCodes,
    DateTimeOffset CreatedAtUtc,
    int Version);
