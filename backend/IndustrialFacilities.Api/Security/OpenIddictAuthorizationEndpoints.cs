using Microsoft.AspNetCore;
using Microsoft.AspNetCore.Hosting;
using System.Net;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using OpenIddict.Abstractions;
using OpenIddict.Server.AspNetCore;
using static OpenIddict.Abstractions.OpenIddictConstants;

namespace IndustrialFacilities.Api.Security;

public static class OpenIddictAuthorizationEndpoints
{
    private const string TenantClaim = "tenant_id";

    public static IEndpointRouteBuilder MapOpenIddictAuthorizationEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/account/login", RenderLoginAsync);
        endpoints.MapPost("/account/login", LoginAsync);
        endpoints.MapGet("/account/password/forgot", RenderPasswordResetRequestAsync);
        endpoints.MapPost("/account/password/forgot", RequestPasswordResetAsync);
        endpoints.MapGet("/account/password/reset", RenderPasswordResetAsync);
        endpoints.MapPost("/account/password/reset", ResetPasswordAsync);
        endpoints.MapGet("/account/invitations/accept", RenderInvitationAcceptanceAsync);
        endpoints.MapPost("/account/invitations/accept", AcceptInvitationAsync);
        endpoints.MapPost("/account/two-factor", TwoFactorLoginAsync);
        endpoints.MapGet("/account/mfa/setup", RenderMfaSetupAsync);
        endpoints.MapPost("/account/mfa/enable", EnableMfaAsync);
        endpoints.MapPost("/account/logout", LogoutAsync);
        endpoints.MapMethods(
            "/connect/endsession",
            [HttpMethods.Get, HttpMethods.Post],
            EndSessionAsync);
        endpoints.MapMethods(
            "/connect/authorize",
            [HttpMethods.Get, HttpMethods.Post],
            AuthorizeAsync);
        return endpoints;
    }

    private static IResult RenderLoginAsync(
        HttpContext context,
        IAntiforgery antiforgery)
    {
        var returnUrl = context.Request.Query["returnUrl"].ToString();
        if (!IsSafeAuthorizationReturnUrl(returnUrl))
        {
            return Results.BadRequest("Invalid authorization return URL.");
        }

        return RenderLoginPage(context, antiforgery, returnUrl, null);
    }

    private static async Task<IResult> LoginAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        UserManager<ApplicationUser> users,
        SignInManager<ApplicationUser> signInManager,
        FacilitiesDbContext db)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded sign-in request is required.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("The sign-in form expired. Reload the page and try again.");
        }

        var form = await context.Request.ReadFormAsync(context.RequestAborted);
        var returnUrl = form["returnUrl"].ToString();
        if (!IsSafeAuthorizationReturnUrl(returnUrl))
            return Results.BadRequest("Invalid authorization return URL.");

        var email = form["email"].ToString().Trim();
        var password = form["password"].ToString();
        var organizationCode = form["organizationCode"].ToString().Trim();

        var user = await users.FindByEmailAsync(email);
        if (user is null)
        {
            return RenderLoginPage(
                context, antiforgery, returnUrl,
                "ورود ناموفق بود. اطلاعات حساب و کد سازمان را بررسی کنید.");
        }

        // Resolve an active tenant membership before beginning either password
        // or MFA authentication. The organization code is not trusted as a claim.
        var tenantId = await (
            from membership in db.TenantMemberships.AsNoTracking()
            join tenant in db.Tenants.AsNoTracking() on membership.TenantId equals tenant.Id
            where membership.UserId == user.Id &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  tenant.Code == organizationCode
            select membership.TenantId).SingleOrDefaultAsync(context.RequestAborted);

        if (tenantId == Guid.Empty)
        {
            return RenderLoginPage(
                context, antiforgery, returnUrl,
                "ورود ناموفق بود. اطلاعات حساب و کد سازمان را بررسی کنید.");
        }

        // PasswordSignInAsync is required here: CheckPasswordSignInAsync followed
        // by SignInWithClaimsAsync would bypass Identity's two-factor challenge.
        var passwordResult = await signInManager.PasswordSignInAsync(
            user,
            password,
            isPersistent: true,
            lockoutOnFailure: true);
        if (passwordResult.RequiresTwoFactor)
        {
            return RenderTwoFactorPage(context, antiforgery, returnUrl, organizationCode, null);
        }

        if (!passwordResult.Succeeded)
        {
            return RenderLoginPage(
                context, antiforgery, returnUrl,
                "ورود ناموفق بود. اطلاعات حساب و کد سازمان را بررسی کنید.");
        }

        await signInManager.SignInWithClaimsAsync(
            user,
            new AuthenticationProperties
            {
                IsPersistent = true,
                ExpiresUtc = DateTimeOffset.UtcNow.AddHours(8)
            },
            [new Claim(TenantClaim, tenantId.ToString("D"))]);

        return Results.Redirect(returnUrl);
    }

    private static IResult RenderPasswordResetRequestAsync(
        HttpContext context,
        IAntiforgery antiforgery)
    {
        SetNoStoreHeaders(context);
        var tokens = antiforgery.GetAndStoreTokens(context);
        var encodedToken = WebUtility.HtmlEncode(tokens.RequestToken ?? string.Empty);
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>بازیابی رمز عبور</title></head>
            <body>
              <main>
                <h1>بازیابی رمز عبور دابریا</h1>
                <p>ایمیل سازمانی حساب را وارد کنید. در صورت وجود حساب تأییدشده، پیوند یک‌بارمصرف بازیابی ارسال می‌شود.</p>
                <form method="post" action="/account/password/forgot">
                  <input type="hidden" name="__RequestVerificationToken" value="{encodedToken}">
                  <label>ایمیل سازمانی
                    <input type="email" name="email" autocomplete="username" maxlength="254" required>
                  </label>
                  <button type="submit">ارسال پیوند بازیابی</button>
                </form>
                <a href="/account/login">بازگشت به ورود</a>
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static async Task<IResult> RequestPasswordResetAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        UserManager<ApplicationUser> users,
        IConfiguration configuration,
        ITransactionalEmailSender emailSender,
        ILoggerFactory loggerFactory)
    {
        var logger = loggerFactory.CreateLogger("DABERIA.Identity.PasswordRecovery");
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded password recovery request is required.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("The password recovery form expired. Reload the page and try again.");
        }

        var form = await context.Request.ReadFormAsync(context.RequestAborted);
        var email = form["email"].ToString().Trim();
        if (email.Length is > 0 and <= 254)
        {
            var user = await users.FindByEmailAsync(email);
            if (user is not null && user.EmailConfirmed)
            {
                try
                {
                    var publicBaseUrl = configuration["Email:PublicBaseUrl"];
                    if (!Uri.TryCreate(publicBaseUrl, UriKind.Absolute, out var publicUri) ||
                        (publicUri.Scheme != Uri.UriSchemeHttps &&
                         !(publicUri.Scheme == Uri.UriSchemeHttp && publicUri.IsLoopback)) ||
                        !string.IsNullOrEmpty(publicUri.UserInfo) ||
                        !string.IsNullOrEmpty(publicUri.Query) ||
                        !string.IsNullOrEmpty(publicUri.Fragment))
                    {
                        throw new InvalidOperationException(
                            "Email:PublicBaseUrl must be a trusted HTTPS public URL (HTTP is allowed only for loopback development).");
                    }

                    var resetToken = await users.GeneratePasswordResetTokenAsync(user);
                    var protectedToken = WebEncoders.Base64UrlEncode(Encoding.UTF8.GetBytes(resetToken));
                    var resetUri = new UriBuilder(new Uri(
                        new Uri(publicUri.ToString().TrimEnd('/') + "/", UriKind.Absolute),
                        "account/password/reset"))
                    {
                        Query = "email=" + Uri.EscapeDataString(user.Email ?? email) +
                                "&token=" + Uri.EscapeDataString(protectedToken)
                    }.Uri;
                    var safeLink = WebUtility.HtmlEncode(resetUri.ToString());
                    var safeName = WebUtility.HtmlEncode(user.Email ?? "کاربر");
                    var html = $"""
                        <!doctype html>
                        <html lang="fa" dir="rtl">
                        <head><meta charset="utf-8"><title>بازیابی رمز DABERIA</title></head>
                        <body>
                          <main>
                            <h1>بازیابی رمز عبور دابریا</h1>
                            <p>{safeName}، برای تعیین رمز جدید از پیوند زیر استفاده کنید.</p>
                            <p><a href="{safeLink}">تعیین رمز عبور جدید</a></p>
                            <p>این پیوند یک‌بارمصرف است. اگر این درخواست را شما ثبت نکرده‌اید، این پیام را نادیده بگیرید.</p>
                          </main>
                        </body>
                        </html>
                        """;
                    await emailSender.SendAsync(
                        user.Email ?? email,
                        "بازیابی رمز عبور DABERIA",
                        html,
                        context.RequestAborted);
                }
                catch (Exception exception)
                {
                    // Keep the response indistinguishable from an unknown account.
                    // The correlation ID is safe to log; reset tokens and addresses are not.
                    logger.LogError(
                        exception,
                        "Password reset email delivery failed. CorrelationId: {CorrelationId}",
                        context.TraceIdentifier);
                }
            }
        }

        return RenderPasswordResetNotice(context);
    }

    private static IResult RenderPasswordResetAsync(
        HttpContext context,
        IAntiforgery antiforgery)
    {
        SetNoStoreHeaders(context);
        var email = context.Request.Query["email"].ToString();
        var token = context.Request.Query["token"].ToString();
        if (string.IsNullOrWhiteSpace(email) ||
            string.IsNullOrWhiteSpace(token) ||
            email.Length > 254 ||
            token.Length > 4096)
        {
            return Results.BadRequest("پیوند بازیابی معتبر نیست یا منقضی شده است.");
        }

        var tokens = antiforgery.GetAndStoreTokens(context);
        var safeEmail = WebUtility.HtmlEncode(email);
        var safeToken = WebUtility.HtmlEncode(token);
        var safeAntiforgeryToken = WebUtility.HtmlEncode(tokens.RequestToken ?? string.Empty);
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>تعیین رمز جدید</title></head>
            <body>
              <main>
                <h1>تعیین رمز عبور جدید</h1>
                <p>برای حساب {safeEmail} یک رمز جدید با حداقل ۱۲ نویسه تعیین کنید.</p>
                <form method="post" action="/account/password/reset">
                  <input type="hidden" name="__RequestVerificationToken" value="{safeAntiforgeryToken}">
                  <input type="hidden" name="email" value="{safeEmail}">
                  <input type="hidden" name="token" value="{safeToken}">
                  <label>رمز عبور جدید
                    <input type="password" name="password" autocomplete="new-password" minlength="12" required>
                  </label>
                  <label>تکرار رمز عبور
                    <input type="password" name="confirmPassword" autocomplete="new-password" minlength="12" required>
                  </label>
                  <button type="submit">ذخیره رمز جدید</button>
                </form>
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static async Task<IResult> ResetPasswordAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        UserManager<ApplicationUser> users,
        FacilitiesDbContext db,
        OpenIddict.Abstractions.IOpenIddictAuthorizationManager authorizations)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded password reset request is required.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("The password reset form expired. Reload the page and try again.");
        }

        var form = await context.Request.ReadFormAsync(context.RequestAborted);
        var email = form["email"].ToString().Trim();
        var encodedToken = form["token"].ToString();
        var password = form["password"].ToString();
        var confirmation = form["confirmPassword"].ToString();
        if (email.Length is 0 or > 254 ||
            encodedToken.Length is 0 or > 4096 ||
            password.Length is 0 or > 1024 ||
            !string.Equals(password, confirmation, StringComparison.Ordinal))
        {
            return Results.BadRequest(new { error = "اطلاعات بازیابی معتبر نیست؛ پیوند را دوباره باز کنید و دو رمز یکسان وارد کنید." });
        }

        string token;
        try
        {
            token = Encoding.UTF8.GetString(WebEncoders.Base64UrlDecode(encodedToken));
        }
        catch (FormatException)
        {
            return Results.BadRequest(new { error = "پیوند بازیابی معتبر نیست یا منقضی شده است." });
        }

        var user = await users.FindByEmailAsync(email);
        if (user is null || !user.EmailConfirmed)
            return Results.BadRequest(new { error = "پیوند بازیابی معتبر نیست یا منقضی شده است." });

        await using var transaction = await db.Database.BeginTransactionAsync(context.RequestAborted);
        var result = await users.ResetPasswordAsync(user, token, password);
        if (!result.Succeeded)
        {
            await transaction.RollbackAsync(context.RequestAborted);
            return Results.BadRequest(new
            {
                error = "رمز جدید شرایط امنیتی سازمان را ندارد یا پیوند بازیابی معتبر نیست.",
                details = result.Errors.Select(error => error.Description).ToArray()
            });
        }

        await users.UpdateSecurityStampAsync(user);
        await foreach (var authorization in authorizations.FindBySubjectAsync(
            user.Id.ToString("D"),
            context.RequestAborted))
        {
            if (!await authorizations.TryRevokeAsync(authorization, context.RequestAborted))
            {
                await transaction.RollbackAsync(context.RequestAborted);
                return Results.Conflict(new
                {
                    error = "نشست‌های قبلی به‌طور کامل لغو نشدند؛ تغییر رمز ذخیره نشد. دوباره تلاش کنید."
                });
            }
        }

        var now = DateTimeOffset.UtcNow;
        var tenantIds = await db.TenantMemberships.AsNoTracking()
            .Where(item => item.UserId == user.Id && item.IsActive && item.RevokedAtUtc == null)
            .Select(item => item.TenantId)
            .Distinct()
            .ToListAsync(context.RequestAborted);
        foreach (var tenantId in tenantIds)
        {
            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = tenantId,
                ActorUserId = user.Id,
                EntityType = "Identity",
                EntityId = user.Id,
                Action = "PasswordReset",
                OccurredAtUtc = now,
                CorrelationId = context.TraceIdentifier,
                DetailsJson = "{}"
            });
        }

        await db.SaveChangesAsync(context.RequestAborted);
        await transaction.CommitAsync(context.RequestAborted);
        SetNoStoreHeaders(context);
        return Results.Content(
            """
            <!doctype html>
            <html lang="fa" dir="rtl">
            <meta charset="utf-8">
            <main><h1>رمز عبور با موفقیت تغییر کرد.</h1><p>برای ورود دوباره به دابریا از رمز جدید استفاده کنید.</p><a href="/account/login">ورود به دابریا</a></main>
            </html>
            """,
            "text/html; charset=utf-8");
    }

    private static IResult RenderPasswordResetNotice(HttpContext context)
    {
        SetNoStoreHeaders(context);
        return Results.Content(
            """
            <!doctype html>
            <html lang="fa" dir="rtl">
            <meta charset="utf-8">
            <main><h1>درخواست بازیابی دریافت شد.</h1><p>اگر حسابی با این نشانی وجود داشته باشد و ایمیل آن تأیید شده باشد، پیوند بازیابی ارسال می‌شود.</p><a href="/account/login">بازگشت به ورود</a></main>
            </html>
            """,
            "text/html; charset=utf-8");
    }

    private static void SetNoStoreHeaders(HttpContext context)
    {
        context.Response.Headers.CacheControl = "no-store, no-cache, max-age=0";
        context.Response.Headers.Pragma = "no-cache";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
    }

    private static async Task<IResult> RenderInvitationAcceptanceAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        FacilitiesDbContext db,
        UserManager<ApplicationUser> users,
        CancellationToken cancellationToken)
    {
        var token = context.Request.Query["token"].ToString();
        if (string.IsNullOrWhiteSpace(token))
            return Results.BadRequest("پیوند دعوت معتبر نیست.");

        var tokenHash = HashInvitationToken(token);
        var invitation = await db.TenantInvitations.AsNoTracking().SingleOrDefaultAsync(
            item => item.TokenHash == tokenHash &&
                    item.AcceptedAtUtc == null &&
                    item.RevokedAtUtc == null &&
                    item.ExpiresAtUtc > DateTimeOffset.UtcNow,
            cancellationToken);
        if (invitation is null)
            return Results.Content(
                "<!doctype html><html lang=\"fa\" dir=\"rtl\"><meta charset=\"utf-8\"><h1>پیوند دعوت معتبر نیست یا منقضی شده است.</h1></html>",
                "text/html; charset=utf-8",
                statusCode: StatusCodes.Status410Gone);

        var existingUser = await users.FindByEmailAsync(invitation.Email);
        var tokens = antiforgery.GetAndStoreTokens(context);
        context.Response.Headers.CacheControl = "no-store, no-cache, max-age=0";
        context.Response.Headers.Pragma = "no-cache";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
        var safeEmail = WebUtility.HtmlEncode(invitation.Email);
        var safeDisplayName = WebUtility.HtmlEncode(invitation.DisplayName);
        var tokenField = WebUtility.HtmlEncode(token);
        var requestToken = WebUtility.HtmlEncode(tokens.RequestToken ?? string.Empty);
        var passwordFields = existingUser is null
            ? """
              <label>رمز عبور جدید (حداقل ۱۲ نویسه)
                <input type="password" name="password" autocomplete="new-password" minlength="12" required>
              </label>
              <label>تکرار رمز عبور
                <input type="password" name="confirmPassword" autocomplete="new-password" minlength="12" required>
              </label>
              """
            : "<p>این ایمیل از قبل حساب ورود دارد؛ رمز فعلی شما حفظ می‌شود و نیازی به واردکردن رمز جدید نیست.</p>";
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>پذیرش دعوت DABERIA</title></head>
            <body>
              <main>
                <h1>پذیرش دعوت سازمانی</h1>
                <p>{safeDisplayName} عزیز،</p>
                <p>دعوت برای ایمیل {safeEmail} صادر شده است. با پذیرش، عضویت و نقش‌های سازمانی برای این حساب فعال می‌شود.</p>
                <form method="post" action="/account/invitations/accept">
                  <input type="hidden" name="__RequestVerificationToken" value="{requestToken}">
                  <input type="hidden" name="token" value="{tokenField}">
                  {passwordFields}
                  <button type="submit">پذیرش دعوت</button>
                </form>
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static async Task<IResult> AcceptInvitationAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        FacilitiesDbContext db,
        UserManager<ApplicationUser> users,
        CancellationToken cancellationToken)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("درخواست پذیرش دعوت باید به‌صورت فرم ارسال شود.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("فرم پذیرش دعوت منقضی شده است؛ پیوند دعوت را دوباره باز کنید.");
        }

        var form = await context.Request.ReadFormAsync(cancellationToken);
        var token = form["token"].ToString();
        if (string.IsNullOrWhiteSpace(token))
            return Results.BadRequest("پیوند دعوت معتبر نیست.");

        var tokenHash = HashInvitationToken(token);
        await using var transaction = await db.Database.BeginTransactionAsync(
            System.Data.IsolationLevel.Serializable,
            cancellationToken);

        var invitation = await db.TenantInvitations.SingleOrDefaultAsync(
            item => item.TokenHash == tokenHash,
            cancellationToken);
        var now = DateTimeOffset.UtcNow;
        if (invitation is null ||
            invitation.AcceptedAtUtc is not null ||
            invitation.RevokedAtUtc is not null ||
            invitation.ExpiresAtUtc <= now)
        {
            return Results.Content(
                "<!doctype html><html lang=\"fa\" dir=\"rtl\"><meta charset=\"utf-8\"><h1>پیوند دعوت معتبر نیست، قبلاً استفاده شده یا منقضی شده است.</h1></html>",
                "text/html; charset=utf-8",
                statusCode: StatusCodes.Status410Gone);
        }

        string[] roleCodes;
        try
        {
            roleCodes = JsonSerializer.Deserialize<string[]>(invitation.RoleCodesJson) ?? [];
        }
        catch (JsonException)
        {
            return Results.Problem(
                statusCode: StatusCodes.Status500InternalServerError,
                title: "اطلاعات نقش‌های دعوت‌نامه معتبر نیست.");
        }

        if (roleCodes.Length == 0 || roleCodes.Any(role => !TenantRoleCodes.All.Contains(role)))
        {
            return Results.Problem(
                statusCode: StatusCodes.Status500InternalServerError,
                title: "اطلاعات نقش‌های دعوت‌نامه معتبر نیست.");
        }

        var user = await users.FindByEmailAsync(invitation.Email);
        if (user is null)
        {
            var password = form["password"].ToString();
            var confirmation = form["confirmPassword"].ToString();
            if (string.IsNullOrWhiteSpace(password) || !string.Equals(password, confirmation, StringComparison.Ordinal))
            {
                return Results.ValidationProblem(new Dictionary<string, string[]>
                {
                    ["password"] = ["برای حساب جدید، رمز عبور و تکرار آن باید یکسان و غیرخالی باشند."]
                });
            }

            user = new ApplicationUser
            {
                Id = Guid.NewGuid(),
                UserName = invitation.Email,
                Email = invitation.Email,
                EmailConfirmed = true,
                LockoutEnabled = true
            };
            var createResult = await users.CreateAsync(user, password);
            if (!createResult.Succeeded)
            {
                return Results.ValidationProblem(
                    createResult.Errors
                        .GroupBy(error => string.IsNullOrWhiteSpace(error.Code) ? "identity" : error.Code)
                        .ToDictionary(
                            group => group.Key,
                            group => group.Select(error => error.Description).ToArray()));
            }
        }
        else
        {
            if (!string.IsNullOrWhiteSpace(form["password"]) ||
                !string.IsNullOrWhiteSpace(form["confirmPassword"]))
            {
                return Results.BadRequest("این ایمیل از قبل حساب دارد؛ رمز عبور فعلی حفظ می‌شود.");
            }

            if (!user.EmailConfirmed)
            {
                var confirmationToken = await users.GenerateEmailConfirmationTokenAsync(user);
                var confirmResult = await users.ConfirmEmailAsync(user, confirmationToken);
                if (!confirmResult.Succeeded)
                    return Results.Problem("تأیید ایمیل حساب انجام نشد.");
            }
        }

        var membership = await db.TenantMemberships.SingleOrDefaultAsync(
            item => item.TenantId == invitation.TenantId && item.UserId == user.Id,
            cancellationToken);
        if (membership is not null && membership.IsActive && membership.RevokedAtUtc is null)
            return Results.Conflict(new { error = "این حساب از قبل عضو فعال سازمان است." });

        if (membership is null)
        {
            membership = new TenantMembership
            {
                Id = Guid.NewGuid(),
                TenantId = invitation.TenantId,
                UserId = user.Id,
                DisplayName = invitation.DisplayName,
                Email = invitation.Email,
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = invitation.CreatedByUserId,
                Version = 1
            };
            db.TenantMemberships.Add(membership);
        }
        else
        {
            membership.DisplayName = invitation.DisplayName;
            membership.Email = invitation.Email;
            membership.IsActive = true;
            membership.RevokedAtUtc = null;
            membership.Version++;
        }

        var oldRoles = await db.TenantMembershipRoles
            .Where(item => item.MembershipId == membership.Id)
            .ToListAsync(cancellationToken);
        db.TenantMembershipRoles.RemoveRange(oldRoles);
        foreach (var roleCode in roleCodes)
        {
            db.TenantMembershipRoles.Add(new TenantMembershipRole
            {
                MembershipId = membership.Id,
                RoleCode = roleCode,
                AssignedAtUtc = now,
                AssignedByUserId = invitation.CreatedByUserId
            });
        }

        invitation.AcceptedAtUtc = now;
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = invitation.TenantId,
            ActorUserId = user.Id,
            EntityType = "TenantInvitation",
            EntityId = invitation.Id,
            Action = "InvitationAccepted",
            OccurredAtUtc = now,
            CorrelationId = context.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(new
            {
                userId = user.Id,
                invitation.Email,
                roleCodes
            })
        });

        await db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);

        context.Response.Headers.CacheControl = "no-store";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
        return Results.Content(
            """
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>دعوت پذیرفته شد</title></head>
            <body>
              <main>
                <h1>دعوت سازمانی پذیرفته شد.</h1>
                <p>اکنون می‌توانید با ایمیل سازمانی خود وارد DABERIA شوید.</p>
                <a href="/account/login">رفتن به صفحه ورود</a>
              </main>
            </body>
            </html>
            """,
            "text/html; charset=utf-8");
    }

    private static string HashInvitationToken(string token) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    private static async Task<IResult> TwoFactorLoginAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        SignInManager<ApplicationUser> signInManager,
        FacilitiesDbContext db)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded two-factor request is required.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("The two-factor form expired. Reload the page and try again.");
        }

        var form = await context.Request.ReadFormAsync(context.RequestAborted);
        var returnUrl = form["returnUrl"].ToString();
        var organizationCode = form["organizationCode"].ToString().Trim();
        if (!IsSafeAuthorizationReturnUrl(returnUrl))
            return Results.BadRequest("Invalid authorization return URL.");

        var user = await signInManager.GetTwoFactorAuthenticationUserAsync();
        if (user is null)
            return RenderLoginPage(
                context,
                antiforgery,
                returnUrl,
                "مرحله ورود دومرحله‌ای منقضی شده است؛ دوباره وارد شوید.");

        var code = form["code"].ToString().Replace(" ", string.Empty, StringComparison.Ordinal)
            .Replace("-", string.Empty, StringComparison.Ordinal);
        var useRecoveryCode = string.Equals(
            form["useRecoveryCode"],
            "true",
            StringComparison.OrdinalIgnoreCase);

        var result = useRecoveryCode
            ? await signInManager.TwoFactorRecoveryCodeSignInAsync(code)
            : await signInManager.TwoFactorAuthenticatorSignInAsync(
                code,
                isPersistent: true,
                rememberClient: false);

        if (!result.Succeeded)
            return RenderTwoFactorPage(
                context,
                antiforgery,
                returnUrl,
                organizationCode,
                "کد دومرحله‌ای معتبر نیست یا قبلاً استفاده شده است.");

        // Re-check the selected tenant after the second factor and before issuing
        // the application cookie that carries tenant_id.
        var tenantId = await (
            from membership in db.TenantMemberships.AsNoTracking()
            join tenant in db.Tenants.AsNoTracking() on membership.TenantId equals tenant.Id
            where membership.UserId == user.Id &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  tenant.Code == organizationCode
            select membership.TenantId).SingleOrDefaultAsync(context.RequestAborted);

        if (tenantId == Guid.Empty)
        {
            await signInManager.SignOutAsync();
            return RenderLoginPage(
                context,
                antiforgery,
                returnUrl,
                "ورود ناموفق بود. عضویت سازمانی فعال پیدا نشد.");
        }

        await signInManager.SignInWithClaimsAsync(
            user,
            new AuthenticationProperties
            {
                IsPersistent = true,
                ExpiresUtc = DateTimeOffset.UtcNow.AddHours(8)
            },
            [new Claim(TenantClaim, tenantId.ToString("D"))]);

        return Results.Redirect(returnUrl);
    }

    private static async Task<IResult> RenderMfaSetupAsync(
        HttpContext context,
        UserManager<ApplicationUser> users,
        SignInManager<ApplicationUser> signInManager,
        IAntiforgery antiforgery)
    {
        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (!authentication.Succeeded || authentication.Principal is null)
            return Results.Unauthorized();

        // This app's default authentication scheme is OpenIddict validation.
        // MFA account pages use the Identity application cookie explicitly, so
        // bind antiforgery tokens to that authenticated principal.
        context.User = authentication.Principal;

        var user = await users.GetUserAsync(authentication.Principal);
        if (user is null)
            return Results.Unauthorized();

        var key = await users.GetAuthenticatorKeyAsync(user);
        if (string.IsNullOrWhiteSpace(key))
        {
            var reset = await users.ResetAuthenticatorKeyAsync(user);
            if (!reset.Succeeded)
                return Results.Problem("Could not initialize the authenticator key.");
            key = await users.GetAuthenticatorKeyAsync(user);

            // ResetAuthenticatorKeyAsync rotates the Identity security stamp.
            // Reissue the exact application principal (including its tenant claim)
            // and set HttpContext.User to that same principal before generating the
            // antiforgery request token. Otherwise the cookie and request token can
            // be bound to different claim sets and the enable POST is rejected.
            var refreshedPrincipal = await signInManager.CreateUserPrincipalAsync(user);
            if (authentication.Principal.FindFirst(TenantClaim) is { } tenantClaim &&
                refreshedPrincipal.Identity is ClaimsIdentity refreshedIdentity &&
                !refreshedIdentity.HasClaim(tenantClaim.Type, tenantClaim.Value))
            {
                refreshedIdentity.AddClaim(tenantClaim);
            }

            var properties = authentication.Properties ?? new AuthenticationProperties();
            properties.IssuedUtc = DateTimeOffset.UtcNow;
            properties.ExpiresUtc = DateTimeOffset.UtcNow.AddHours(8);
            properties.IsPersistent = true;
            properties.AllowRefresh = true;
            await context.SignInAsync(
                IdentityConstants.ApplicationScheme,
                refreshedPrincipal,
                properties);
            context.User = refreshedPrincipal;
        }

        if (string.IsNullOrWhiteSpace(key))
            return Results.Problem("The authenticator key is unavailable.");

        return RenderMfaSetupPage(context, antiforgery, user, key, null);
    }

    private static async Task<IResult> EnableMfaAsync(
        HttpContext context,
        UserManager<ApplicationUser> users,
        SignInManager<ApplicationUser> signInManager,
        IOpenIddictAuthorizationManager authorizations,
        FacilitiesDbContext db,
        IAntiforgery antiforgery,
        ILoggerFactory loggerFactory)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded MFA setup request is required.");

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (!authentication.Succeeded || authentication.Principal is null)
            return Results.Unauthorized();

        // Validate antiforgery against the same Identity principal that owns
        // the MFA application cookie, not the default OpenIddict scheme.
        context.User = authentication.Principal;

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException exception)
        {
            var diagnosticForm = await context.Request.ReadFormAsync(context.RequestAborted);
            var antiForgeryCookiePresent = context.Request.Cookies.ContainsKey("DABERIA.AntiForgery");
            var requestTokenPresent = diagnosticForm.ContainsKey("__RequestVerificationToken") &&
                                      !string.IsNullOrWhiteSpace(diagnosticForm["__RequestVerificationToken"]);
            var authenticated = context.User.Identity?.IsAuthenticated == true;
            loggerFactory.CreateLogger("DABERIA.Identity.Mfa")
                .LogWarning(
                    exception,
                    "MFA antiforgery validation failed. CookiePresent={CookiePresent}, RequestTokenPresent={RequestTokenPresent}, Authenticated={Authenticated}",
                    antiForgeryCookiePresent,
                    requestTokenPresent,
                    authenticated);

            var diagnostic = context.RequestServices.GetRequiredService<IWebHostEnvironment>().IsDevelopment()
                ? $" [antiForgeryCookiePresent={antiForgeryCookiePresent}; requestTokenPresent={requestTokenPresent}; authenticated={authenticated}]"
                : string.Empty;
            return Results.BadRequest(
                "The MFA setup form expired. Reload the page and try again." + diagnostic);
        }

        var user = await users.GetUserAsync(authentication.Principal);
        if (user is null)
            return Results.Unauthorized();

        var form = await context.Request.ReadFormAsync(context.RequestAborted);
        var code = form["code"].ToString().Replace(" ", string.Empty, StringComparison.Ordinal)
            .Replace("-", string.Empty, StringComparison.Ordinal);
        var key = await users.GetAuthenticatorKeyAsync(user);
        if (string.IsNullOrWhiteSpace(key))
            return Results.BadRequest("Authenticator setup has not been initialized.");

        var valid = await users.VerifyTwoFactorTokenAsync(
            user,
            TokenOptions.DefaultAuthenticatorProvider,
            code);
        if (!valid)
            return RenderMfaSetupPage(
                context,
                antiforgery,
                user,
                key,
                "کد واردشده معتبر نیست؛ ساعت دستگاه و کد برنامه Authenticator را بررسی کنید.");

        await using var transaction = await db.Database.BeginTransactionAsync(context.RequestAborted);
        var enabled = await users.SetTwoFactorEnabledAsync(user, true);
        if (!enabled.Succeeded)
        {
            await transaction.RollbackAsync(context.RequestAborted);
            return RenderMfaSetupPage(
                context,
                antiforgery,
                user,
                key,
                "فعال‌سازی ورود دومرحله‌ای انجام نشد.");
        }

        var recoveryCodes = await users.GenerateNewTwoFactorRecoveryCodesAsync(user, 10);
        var stampResult = await users.UpdateSecurityStampAsync(user);
        if (!stampResult.Succeeded)
        {
            await transaction.RollbackAsync(context.RequestAborted);
            return Results.Conflict(new
            {
                error = "نشست‌های قبلی به‌طور کامل باطل نشدند؛ فعال‌سازی MFA ذخیره نشد."
            });
        }

        // A refresh token issued before MFA was enabled must not bypass the new
        // second-factor requirement. Revoke every prior grant for this identity.
        var revokedAuthorizationCount = 0;
        await foreach (var authorization in authorizations.FindBySubjectAsync(
            user.Id.ToString("D"),
            context.RequestAborted))
        {
            if (!await authorizations.TryRevokeAsync(authorization, context.RequestAborted))
            {
                await transaction.RollbackAsync(context.RequestAborted);
                return Results.Conflict(new
                {
                    error = "نشست‌های قبلی به‌طور کامل لغو نشدند؛ فعال‌سازی MFA ذخیره نشد."
                });
            }

            revokedAuthorizationCount++;
        }

        var tenantIdValue = authentication.Principal.FindFirstValue(TenantClaim);
        if (Guid.TryParse(tenantIdValue, out var tenantId))
        {
            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = tenantId,
                ActorUserId = user.Id,
                EntityType = "Identity",
                EntityId = user.Id,
                Action = "MfaEnabled",
                OccurredAtUtc = DateTimeOffset.UtcNow,
                CorrelationId = context.TraceIdentifier,
                DetailsJson = JsonSerializer.Serialize(new { revokedAuthorizationCount })
            });
        }

        await db.SaveChangesAsync(context.RequestAborted);
        await transaction.CommitAsync(context.RequestAborted);
        await signInManager.RefreshSignInAsync(user);

        // Recovery codes are credentials. Prevent intermediary/browser caches and
        // suppress Referer propagation while the one-time values are rendered.
        context.Response.Headers.CacheControl = "no-store, no-cache, max-age=0";
        context.Response.Headers.Pragma = "no-cache";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
        var encodedCodes = string.Join(
            string.Empty,
            (recoveryCodes ?? Enumerable.Empty<string>())
                .Select(codeValue => "<li><code>" + WebUtility.HtmlEncode(codeValue) + "</code></li>"));
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>ورود دومرحله‌ای فعال شد</title></head>
            <body>
              <main>
                <h1>ورود دومرحله‌ای فعال شد</h1>
                <p>کدهای بازیابی را در محل امن نگهداری کنید. هر کد فقط یک‌بار قابل استفاده است.</p>
                <ol>{encodedCodes}</ol>
                <p>این کدها فقط در همین مرحله نمایش داده می‌شوند. آن‌ها را در پیام یا تصویر عمومی ذخیره نکنید.</p>
                <a href="/account/login">بازگشت به ورود</a>
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static IResult RenderMfaSetupPage(
        HttpContext context,
        IAntiforgery antiforgery,
        ApplicationUser user,
        string key,
        string? error)
    {
        context.Response.Headers.CacheControl = "no-store, no-cache, max-age=0";
        context.Response.Headers.Pragma = "no-cache";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
        var tokens = antiforgery.GetAndStoreTokens(context);
        var email = WebUtility.HtmlEncode(user.Email ?? user.UserName ?? "account");
        var encodedKey = WebUtility.HtmlEncode(key);
        var encodedToken = WebUtility.HtmlEncode(tokens.RequestToken ?? string.Empty);
        var encodedError = string.IsNullOrWhiteSpace(error)
            ? string.Empty
            : "<p role=\"alert\">" + WebUtility.HtmlEncode(error) + "</p>";
        var issuer = Uri.EscapeDataString("DABERIA");
        var label = Uri.EscapeDataString("DABERIA:" + (user.Email ?? user.UserName ?? "account"));
        var otpAuthUri = WebUtility.HtmlEncode(
            $"otpauth://totp/{label}?secret={Uri.EscapeDataString(key)}&issuer={issuer}&digits=6&period=30");
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>تنظیم ورود دومرحله‌ای</title></head>
            <body>
              <main>
                <h1>تنظیم ورود دومرحله‌ای</h1>
                <p>حساب: {email}</p>
                <p>این حساب را در برنامه Authenticator اضافه کنید. در صورت نداشتن امکان اسکن QR، کلید زیر را دستی وارد کنید.</p>
                <p><code>{encodedKey}</code></p>
                <p>URI تنظیم: <code>{otpAuthUri}</code></p>
                {encodedError}
                <form method="post" action="/account/mfa/enable">
                  <input type="hidden" name="__RequestVerificationToken" value="{encodedToken}">
                  <label>کد شش‌رقمی برنامه Authenticator
                    <input name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9 ]{6,8}" required>
                  </label>
                  <button type="submit">تأیید و فعال‌سازی</button>
                </form>
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static IResult RenderTwoFactorPage(
        HttpContext context,
        IAntiforgery antiforgery,
        string returnUrl,
        string organizationCode,
        string? error)
    {
        var tokens = antiforgery.GetAndStoreTokens(context);
        var encodedReturnUrl = WebUtility.HtmlEncode(returnUrl);
        var encodedOrganizationCode = WebUtility.HtmlEncode(organizationCode);
        var encodedToken = WebUtility.HtmlEncode(tokens.RequestToken ?? string.Empty);
        var encodedError = string.IsNullOrWhiteSpace(error)
            ? string.Empty
            : "<p role=\"alert\">" + WebUtility.HtmlEncode(error) + "</p>";
        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>تأیید دومرحله‌ای</title></head>
            <body>
              <main>
                <h1>تأیید دومرحله‌ای</h1>
                <p>کد برنامه Authenticator یا یکی از کدهای بازیابی را وارد کنید.</p>
                {encodedError}
                <form method="post" action="/account/two-factor">
                  <input type="hidden" name="__RequestVerificationToken" value="{encodedToken}">
                  <input type="hidden" name="returnUrl" value="{encodedReturnUrl}">
                  <input type="hidden" name="organizationCode" value="{encodedOrganizationCode}">
                  <label>کد تأیید
                    <input name="code" inputmode="numeric" autocomplete="one-time-code" required>
                  </label>
                  <label><input type="checkbox" name="useRecoveryCode" value="true"> استفاده از کد بازیابی</label>
                  <button type="submit">تأیید ورود</button>
                </form>
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static async Task<IResult> LogoutAsync(
        HttpContext context,
        IAntiforgery antiforgery,
        SignInManager<ApplicationUser> signInManager)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded sign-out request is required.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("The sign-out form expired. Reload the page and try again.");
        }

        await signInManager.SignOutAsync();
        return Results.Redirect("/account/login");
    }

    private static async Task<IResult> EndSessionAsync(
        HttpContext context,
        SignInManager<ApplicationUser> signInManager)
    {
        var request = context.GetOpenIddictServerRequest()
            ?? throw new InvalidOperationException("The OpenID Connect end-session request is missing.");

        await signInManager.SignOutAsync();

        return Results.SignOut(
            properties: new AuthenticationProperties
            {
                RedirectUri = request.PostLogoutRedirectUri
            },
            authenticationSchemes: [OpenIddictServerAspNetCoreDefaults.AuthenticationScheme]);
    }

    private static async Task<IResult> AuthorizeAsync(
        HttpContext context,
        UserManager<ApplicationUser> users,
        FacilitiesDbContext db)
    {
        var request = context.GetOpenIddictServerRequest()
            ?? throw new InvalidOperationException("The OpenID Connect authorization request is missing.");

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (!authentication.Succeeded || authentication.Principal?.Identity?.IsAuthenticated != true)
        {
            var returnUrl = context.Request.Path + context.Request.QueryString;
            return Results.Redirect("/account/login?returnUrl=" + Uri.EscapeDataString(returnUrl));
        }

        var userIdValue = authentication.Principal.FindFirstValue(ClaimTypes.NameIdentifier);
        var tenantIdValue = authentication.Principal.FindFirstValue(TenantClaim);
        if (!Guid.TryParse(userIdValue, out var userId) ||
            !Guid.TryParse(tenantIdValue, out var tenantId))
        {
            return Results.Forbid(
                authenticationSchemes: [OpenIddictServerAspNetCoreDefaults.AuthenticationScheme]);
        }

        var membershipIsActive = await db.TenantMemberships.AsNoTracking().AnyAsync(
            membership => membership.UserId == userId &&
                          membership.TenantId == tenantId &&
                          membership.IsActive &&
                          membership.RevokedAtUtc == null,
            context.RequestAborted);
        var user = membershipIsActive
            ? await users.FindByIdAsync(userId.ToString("D"))
            : null;

        if (user is null || (user.LockoutEnd is { } lockoutEnd && lockoutEnd > DateTimeOffset.UtcNow))
        {
            return Results.Forbid(
                authenticationSchemes: [OpenIddictServerAspNetCoreDefaults.AuthenticationScheme]);
        }

        var identity = new ClaimsIdentity(
            OpenIddictServerAspNetCoreDefaults.AuthenticationScheme,
            Claims.Name,
            Claims.Role);
        identity.AddClaim(new Claim(Claims.Subject, user.Id.ToString("D")));
        identity.AddClaim(new Claim(Claims.Name, user.UserName ?? user.Email ?? user.Id.ToString("D")));
        if (!string.IsNullOrWhiteSpace(user.Email))
            identity.AddClaim(new Claim(Claims.Email, user.Email));
        identity.AddClaim(new Claim(TenantClaim, tenantId.ToString("D")));

        var principal = new ClaimsPrincipal(identity);
        var supportedScopes = new[]
        {
            Scopes.OpenId,
            Scopes.Profile,
            Scopes.Email,
            Scopes.OfflineAccess,
            "daberia-api"
        };
        principal.SetScopes(request.GetScopes().Intersect(supportedScopes));
        if (principal.GetScopes().Contains("daberia-api", StringComparer.Ordinal))
            principal.SetResources("daberia-api");

        principal.SetDestinations(claim => claim.Type switch
        {
            Claims.Subject or Claims.Name or Claims.Email =>
                [Destinations.AccessToken, Destinations.IdentityToken],
            TenantClaim => [Destinations.AccessToken, Destinations.IdentityToken],
            _ => [Destinations.AccessToken]
        });

        return Results.SignIn(
            principal,
            authenticationScheme: OpenIddictServerAspNetCoreDefaults.AuthenticationScheme);
    }

    private static IResult RenderLoginPage(
        HttpContext context,
        IAntiforgery antiforgery,
        string returnUrl,
        string? error)
    {
        var tokens = antiforgery.GetAndStoreTokens(context);
        var encodedReturnUrl = WebUtility.HtmlEncode(returnUrl);
        var encodedRequestToken = WebUtility.HtmlEncode(tokens.RequestToken ?? string.Empty);
        var encodedError = string.IsNullOrWhiteSpace(error)
            ? string.Empty
            : "<p role=\"alert\">" + WebUtility.HtmlEncode(error) + "</p>";

        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1">
              <title>ورود به دابریا</title>
            </head>
            <body>
              <main>
                <h1>DABERIA | دابریا</h1>
                <h2>ورود سازمانی</h2>
                {encodedError}
                <form method="post" action="/account/login">
                  <input type="hidden" name="__RequestVerificationToken" value="{encodedRequestToken}">
                  <input type="hidden" name="returnUrl" value="{encodedReturnUrl}">
                  <label>ایمیل سازمانی
                    <input type="email" name="email" autocomplete="username" required>
                  </label>
                  <label>رمز عبور
                    <input type="password" name="password" autocomplete="current-password" required>
                  </label>
                  <label>کد سازمان
                    <input type="text" name="organizationCode" autocomplete="organization" required>
                  </label>
                  <button type="submit">ورود</button>
                </form>
                <p><a href="/account/password/forgot">بازیابی رمز عبور</a></p>
              </main>
            </body>
            </html>
            """;
        SetNoStoreHeaders(context);
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static bool IsSafeAuthorizationReturnUrl(string? value) =>
        !string.IsNullOrWhiteSpace(value) &&
        (string.Equals(value, "/connect/authorize", StringComparison.Ordinal) ||
         value.StartsWith("/connect/authorize?", StringComparison.Ordinal)) &&
        !value.StartsWith("//", StringComparison.Ordinal) &&
        value.IndexOf((char)92) < 0;
}
