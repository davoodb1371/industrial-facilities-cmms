using Microsoft.AspNetCore;
using System.Net;
using System.Security.Claims;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Antiforgery;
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
        IAntiforgery antiforgery)
    {
        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (!authentication.Succeeded || authentication.Principal is null)
            return Results.Unauthorized();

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
        }

        if (string.IsNullOrWhiteSpace(key))
            return Results.Problem("The authenticator key is unavailable.");

        return RenderMfaSetupPage(context, antiforgery, user, key, null);
    }

    private static async Task<IResult> EnableMfaAsync(
        HttpContext context,
        UserManager<ApplicationUser> users,
        SignInManager<ApplicationUser> signInManager,
        FacilitiesDbContext db,
        IAntiforgery antiforgery)
    {
        if (!context.Request.HasFormContentType)
            return Results.BadRequest("A form-encoded MFA setup request is required.");

        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("The MFA setup form expired. Reload the page and try again.");
        }

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (!authentication.Succeeded || authentication.Principal is null)
            return Results.Unauthorized();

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

        var enabled = await users.SetTwoFactorEnabledAsync(user, true);
        if (!enabled.Succeeded)
            return RenderMfaSetupPage(
                context,
                antiforgery,
                user,
                key,
                "فعال‌سازی ورود دومرحله‌ای انجام نشد.");

        var recoveryCodes = await signInManager.GenerateNewTwoFactorRecoveryCodesAsync(user, 10);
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
                DetailsJson = "{}"
            });
            await db.SaveChangesAsync(context.RequestAborted);
        }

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
              </main>
            </body>
            </html>
            """;
        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static bool IsSafeAuthorizationReturnUrl(string? value) =>
        !string.IsNullOrWhiteSpace(value) &&
        (string.Equals(value, "/connect/authorize", StringComparison.Ordinal) ||
         value.StartsWith("/connect/authorize?", StringComparison.Ordinal)) &&
        !value.StartsWith("//", StringComparison.Ordinal) &&
        value.IndexOf((char)92) < 0;
}
