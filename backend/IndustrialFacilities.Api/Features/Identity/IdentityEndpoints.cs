using System.Security.Claims;
using System.Collections.Immutable;
using System.Text.Encodings.Web;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore;
using Microsoft.AspNetCore.Antiforgery;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Primitives;
using Microsoft.IdentityModel.Tokens;
using OpenIddict.Abstractions;
using OpenIddict.Server.AspNetCore;
using static OpenIddict.Abstractions.OpenIddictConstants;

namespace IndustrialFacilities.Api.Features.Identity;

public static class IdentityEndpoints
{
    private const string TenantClaim = "tenant_id";
    private const string SecurityStampClaim = "daberia_security_stamp";
    private static readonly string[] SupportedScopes =
    [
        Scopes.OpenId,
        Scopes.Profile,
        Scopes.Email,
        Scopes.Roles,
        Scopes.OfflineAccess,
        "daberia_api"
    ];

    public static IEndpointRouteBuilder MapIdentityEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/auth/login", LoginPage);
        endpoints.MapPost("/auth/login", Login)
            .RequireRateLimiting("identity-login");

        endpoints.MapGet("/auth/select-tenant", SelectTenantPage);
        endpoints.MapPost("/auth/select-tenant", SelectTenant);

        endpoints.MapMethods("/connect/authorize", ["GET", "POST"], Authorize);
        endpoints.MapPost("/connect/token", Token);
        endpoints.MapMethods("/connect/endsession", ["GET", "POST"], EndSession);

        endpoints.MapPost("/auth/logout", Logout);
        return endpoints;
    }

    private static IResult LoginPage(
        HttpContext context,
        IAntiforgery antiforgery,
        string? returnUrl)
    {
        var safeReturnUrl = IsLocalReturnUrl(returnUrl) ? returnUrl! : "/";
        return Results.Content(
            RenderLoginPage(context, antiforgery, safeReturnUrl, null),
            "text/html; charset=utf-8");
    }

    private static async Task<IResult> Login(
        HttpContext context,
        IAntiforgery antiforgery,
        SignInManager<ApplicationUser> signInManager,
        UserManager<ApplicationUser> userManager,
        CancellationToken cancellationToken)
    {
        var form = await context.Request.ReadFormAsync(cancellationToken);
        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("درخواست ورود معتبر نیست؛ صفحه را تازه‌سازی کنید.");
        }

        var username = form["username"].ToString().Trim();
        var password = form["password"].ToString();
        var returnUrl = form["returnUrl"].ToString();
        if (!IsLocalReturnUrl(returnUrl))
            returnUrl = "/";

        var user = await userManager.FindByNameAsync(username);
        if (user is null && username.Contains('@'))
            user = await userManager.FindByEmailAsync(username);

        if (user is null || user.IsDisabled || !await signInManager.CanSignInAsync(user))
        {
            return Results.Content(
                RenderLoginPage(context, antiforgery, returnUrl, "نام کاربری یا رمز عبور معتبر نیست."),
                "text/html; charset=utf-8",
                statusCode: StatusCodes.Status401Unauthorized);
        }

        var result = await signInManager.PasswordSignInAsync(
            user,
            password,
            isPersistent: false,
            lockoutOnFailure: true);

        if (!result.Succeeded)
        {
            var message = result.IsLockedOut
                ? "حساب موقتاً قفل شده است. بعداً دوباره تلاش کنید."
                : "نام کاربری یا رمز عبور معتبر نیست.";
            return Results.Content(
                RenderLoginPage(context, antiforgery, returnUrl, message),
                "text/html; charset=utf-8",
                statusCode: StatusCodes.Status401Unauthorized);
        }

        return Results.LocalRedirect(returnUrl);
    }

    private static async Task<IResult> SelectTenantPage(
        HttpContext context,
        IAntiforgery antiforgery,
        UserManager<ApplicationUser> users,
        FacilitiesDbContext facilities,
        string? returnUrl,
        CancellationToken cancellationToken)
    {
        if (!IsAuthorizationReturnUrl(returnUrl))
            return Results.BadRequest("مسیر بازگشت انتخاب سازمان معتبر نیست.");

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (authentication.Principal is null)
            return Results.Redirect("/auth/login?returnUrl=" + Uri.EscapeDataString(returnUrl!));

        var user = await users.GetUserAsync(authentication.Principal);
        if (user is null || user.IsDisabled)
            return Results.Unauthorized();

        var choices = await GetActiveTenantChoicesAsync(facilities, user.Id, cancellationToken);
        if (choices.Count == 0)
            return OpenIddictForbid(Errors.AccessDenied, "این حساب عضو هیچ سازمان فعالی نیست.");

        var token = antiforgery.GetAndStoreTokens(context);
        var options = string.Join(
            Environment.NewLine,
            choices.Select(choice =>
                $"<option value=\"{HtmlEncoder.Default.Encode(choice.TenantId.ToString("D"))}\">{HtmlEncoder.Default.Encode(choice.TenantName)}</option>"));

        var html = $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
            <title>انتخاب سازمان | دابریا</title></head>
            <body style="font-family:Tahoma,Arial,sans-serif;max-width:520px;margin:48px auto;padding:24px">
              <h2>انتخاب سازمان</h2>
              <p>برای ادامه ورود، سازمان فعال موردنظر را انتخاب کنید.</p>
              <form method="post" action="/auth/select-tenant">
                <input type="hidden" name="{HtmlEncoder.Default.Encode(token.FormFieldName)}" value="{HtmlEncoder.Default.Encode(token.RequestToken ?? string.Empty)}">
                <input type="hidden" name="returnUrl" value="{HtmlEncoder.Default.Encode(returnUrl!)}">
                <label for="tenantId">سازمان</label>
                <select id="tenantId" name="tenantId" required style="display:block;width:100%;padding:12px;margin:12px 0">{options}</select>
                <button type="submit" style="padding:12px 24px">ادامه</button>
              </form>
            </body></html>
            """;

        return Results.Content(html, "text/html; charset=utf-8");
    }

    private static async Task<IResult> SelectTenant(
        HttpContext context,
        IAntiforgery antiforgery,
        UserManager<ApplicationUser> users,
        FacilitiesDbContext facilities,
        CancellationToken cancellationToken)
    {
        var form = await context.Request.ReadFormAsync(cancellationToken);
        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("درخواست انتخاب سازمان معتبر نیست؛ صفحه را تازه‌سازی کنید.");
        }

        var returnUrl = form["returnUrl"].ToString();
        if (!IsAuthorizationReturnUrl(returnUrl))
            return Results.BadRequest("مسیر بازگشت انتخاب سازمان معتبر نیست.");

        if (!Guid.TryParse(form["tenantId"], out var tenantId))
            return Results.BadRequest("شناسه سازمان معتبر نیست.");

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (authentication.Principal is null)
            return Results.Unauthorized();

        var user = await users.GetUserAsync(authentication.Principal);
        if (user is null || user.IsDisabled)
            return Results.Unauthorized();

        var allowed = await (
            from membership in facilities.TenantMemberships.AsNoTracking()
            join tenant in facilities.Tenants.AsNoTracking()
                on membership.TenantId equals tenant.Id
            where membership.UserId == user.Id &&
                  membership.TenantId == tenantId &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  tenant.IsActive
            select membership.Id).AnyAsync(cancellationToken);

        if (!allowed)
            return Results.Forbid();

        return Results.LocalRedirect(ReplaceTenantQueryValue(returnUrl, tenantId.ToString("D")));
    }

    private static async Task<IResult> Authorize(
        HttpContext context,
        UserManager<ApplicationUser> users,
        SignInManager<ApplicationUser> signInManager,
        FacilitiesDbContext facilities,
        IConfiguration configuration,
        CancellationToken cancellationToken)
    {
        var request = context.GetOpenIddictServerRequest()
            ?? throw new InvalidOperationException("درخواست OpenID Connect قابل بازیابی نیست.");

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (authentication.Principal is null)
        {
            if (request.HasPromptValue(PromptValues.None))
                return OpenIddictForbid(Errors.LoginRequired, "برای این درخواست ورود تعاملی لازم است.");

            var localReturnUrl = context.Request.Path + context.Request.QueryString;
            return Results.Redirect("/auth/login?returnUrl=" + Uri.EscapeDataString(localReturnUrl));
        }

        var user = await users.GetUserAsync(authentication.Principal);
        if (user is null || user.IsDisabled || !await signInManager.CanSignInAsync(user))
            return OpenIddictForbid(Errors.LoginRequired, "حساب ورود دیگر فعال نیست.");

        var choices = await GetActiveTenantChoicesAsync(facilities, user.Id, cancellationToken);
        if (choices.Count == 0)
            return OpenIddictForbid(Errors.AccessDenied, "این حساب عضو هیچ سازمان فعالی نیست.");

        var requestedTenant = context.Request.Query["tenant_id"].FirstOrDefault();
        if (string.IsNullOrWhiteSpace(requestedTenant) && context.Request.HasFormContentType)
            requestedTenant = context.Request.Form["tenant_id"].FirstOrDefault();

        Guid tenantId;
        if (string.IsNullOrWhiteSpace(requestedTenant) && choices.Count == 1)
        {
            tenantId = choices[0].TenantId;
        }
        else if (!Guid.TryParse(requestedTenant, out tenantId))
        {
            if (request.HasPromptValue(PromptValues.None))
                return OpenIddictForbid(Errors.LoginRequired, "انتخاب سازمان برای این درخواست لازم است.");

            var returnUrl = context.Request.Path + context.Request.QueryString;
            return Results.Redirect("/auth/select-tenant?returnUrl=" + Uri.EscapeDataString(returnUrl));
        }

        var selected = choices.SingleOrDefault(x => x.TenantId == tenantId);
        if (selected is null)
            return OpenIddictForbid(Errors.AccessDenied, "این حساب به سازمان انتخاب‌شده دسترسی ندارد.");

        var roleCodes = await (
            from membership in facilities.TenantMemberships.AsNoTracking()
            join role in facilities.TenantMembershipRoles.AsNoTracking()
                on membership.Id equals role.MembershipId
            where membership.TenantId == tenantId &&
                  membership.UserId == user.Id &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null
            orderby role.RoleCode
            select role.RoleCode).ToListAsync(cancellationToken);

        if (roleCodes.Count == 0)
            return OpenIddictForbid(Errors.AccessDenied, "برای این حساب در سازمان انتخاب‌شده نقشی تعریف نشده است.");

        var requestedScopes = request.GetScopes();
        if (requestedScopes.Any(scope => !SupportedScopes.Contains(scope, StringComparer.Ordinal)))
            return OpenIddictForbid(Errors.InvalidScope, "یکی از دسترسی‌های درخواستی پشتیبانی نمی‌شود.");

        var identity = new ClaimsIdentity(
            TokenValidationParameters.DefaultAuthenticationType,
            Claims.Name,
            Claims.Role);

        identity.SetClaim(Claims.Subject, user.Id.ToString("D"))
            .SetClaim(Claims.Name, user.UserName ?? user.Email)
            .SetClaim(Claims.Email, user.Email)
            .SetClaim(TenantClaim, tenantId.ToString("D"))
            .SetClaim(SecurityStampClaim, user.SecurityStamp)
            .SetClaims(Claims.Role, roleCodes.ToImmutableArray());

        identity.SetScopes(requestedScopes);
        identity.SetResources(new[] { configuration["Authentication:Audience"]! });
        identity.SetDestinations(GetDestinations);

        return Results.SignIn(
            new ClaimsPrincipal(identity),
            authenticationScheme: OpenIddictServerAspNetCoreDefaults.AuthenticationScheme);
    }

    private static async Task<IResult> Token(
        HttpContext context,
        UserManager<ApplicationUser> users,
        SignInManager<ApplicationUser> signInManager,
        FacilitiesDbContext facilities,
        CancellationToken cancellationToken)
    {
        var request = context.GetOpenIddictServerRequest()
            ?? throw new InvalidOperationException("درخواست token قابل بازیابی نیست.");

        if (!request.IsAuthorizationCodeGrantType() && !request.IsRefreshTokenGrantType())
            return OpenIddictForbid(Errors.UnsupportedGrantType, "فقط Authorization Code و Refresh Token مجاز هستند.");

        var authentication = await context.AuthenticateAsync(OpenIddictServerAspNetCoreDefaults.AuthenticationScheme);
        var principal = authentication.Principal;
        var subject = principal?.GetClaim(Claims.Subject);
        var tenantText = principal?.GetClaim(TenantClaim);

        if (principal is null || string.IsNullOrWhiteSpace(subject) ||
            !Guid.TryParse(tenantText, out var tenantId))
            return OpenIddictForbid(Errors.InvalidGrant, "اعتبارنامه دیگر معتبر نیست.");

        var user = await users.FindByIdAsync(subject);
        if (user is null || user.IsDisabled || !await signInManager.CanSignInAsync(user) ||
            !string.Equals(user.SecurityStamp, principal.GetClaim(SecurityStampClaim), StringComparison.Ordinal))
            return OpenIddictForbid(Errors.InvalidGrant, "حساب ورود غیرفعال یا تغییر داده شده است؛ دوباره وارد شوید.");

        var membership = await (
            from item in facilities.TenantMemberships.AsNoTracking()
            join tenant in facilities.Tenants.AsNoTracking()
                on item.TenantId equals tenant.Id
            where item.TenantId == tenantId &&
                  item.UserId == user.Id &&
                  item.IsActive &&
                  item.RevokedAtUtc == null &&
                  tenant.IsActive
            select item.Id).SingleOrDefaultAsync(cancellationToken);

        if (membership == Guid.Empty)
            return OpenIddictForbid(Errors.InvalidGrant, "عضویت این کاربر در سازمان انتخاب‌شده لغو یا غیرفعال شده است.");

        var roleCodes = await facilities.TenantMembershipRoles.AsNoTracking()
            .Where(x => x.MembershipId == membership)
            .OrderBy(x => x.RoleCode)
            .Select(x => x.RoleCode)
            .ToListAsync(cancellationToken);
        if (roleCodes.Count == 0)
            return OpenIddictForbid(Errors.InvalidGrant, "نقش‌های این حساب در سازمان انتخاب‌شده لغو شده‌اند.");

        var identity = new ClaimsIdentity(
            principal.Claims,
            TokenValidationParameters.DefaultAuthenticationType,
            Claims.Name,
            Claims.Role);

        identity.SetClaim(Claims.Subject, user.Id.ToString("D"))
            .SetClaim(Claims.Name, user.UserName ?? user.Email)
            .SetClaim(Claims.Email, user.Email)
            .SetClaim(TenantClaim, tenantId.ToString("D"))
            .SetClaims(Claims.Role, roleCodes.ToImmutableArray())
            .SetDestinations(GetDestinations);

        return Results.SignIn(
            new ClaimsPrincipal(identity),
            authenticationScheme: OpenIddictServerAspNetCoreDefaults.AuthenticationScheme);
    }

    private static async Task<IResult> EndSession(
        HttpContext context,
        UserManager<ApplicationUser> users)
    {
        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (authentication.Principal is not null)
        {
            var user = await users.GetUserAsync(authentication.Principal);
            if (user is not null)
                await users.UpdateSecurityStampAsync(user);
        }

        await context.SignOutAsync(IdentityConstants.ApplicationScheme);
        return Results.SignOut(
            authenticationSchemes: [OpenIddictServerAspNetCoreDefaults.AuthenticationScheme]);
    }

    private static async Task<IResult> Logout(
        HttpContext context,
        IAntiforgery antiforgery,
        UserManager<ApplicationUser> users)
    {
        try
        {
            await antiforgery.ValidateRequestAsync(context);
        }
        catch (AntiforgeryValidationException)
        {
            return Results.BadRequest("درخواست خروج معتبر نیست.");
        }

        var authentication = await context.AuthenticateAsync(IdentityConstants.ApplicationScheme);
        if (authentication.Principal is not null)
        {
            var user = await users.GetUserAsync(authentication.Principal);
            if (user is not null)
                await users.UpdateSecurityStampAsync(user);
        }

        await context.SignOutAsync(IdentityConstants.ApplicationScheme);
        return Results.Redirect("/auth/login");
    }

    private static async Task<List<TenantChoice>> GetActiveTenantChoicesAsync(
        FacilitiesDbContext facilities,
        Guid userId,
        CancellationToken cancellationToken) =>
        await (
            from membership in facilities.TenantMemberships.AsNoTracking()
            join tenant in facilities.Tenants.AsNoTracking()
                on membership.TenantId equals tenant.Id
            where membership.UserId == userId &&
                  membership.IsActive &&
                  membership.RevokedAtUtc == null &&
                  tenant.IsActive
            orderby tenant.Name
            select new TenantChoice(membership.TenantId, tenant.Name)
        ).ToListAsync(cancellationToken);

    private static IResult OpenIddictForbid(string error, string description) =>
        Results.Forbid(
            authenticationSchemes: [OpenIddictServerAspNetCoreDefaults.AuthenticationScheme],
            properties: new AuthenticationProperties(new Dictionary<string, string?>
            {
                [OpenIddictServerAspNetCoreConstants.Properties.Error] = error,
                [OpenIddictServerAspNetCoreConstants.Properties.ErrorDescription] = description
            }));

    private static IEnumerable<string> GetDestinations(Claim claim)
    {
        if (claim.Type == Claims.Subject)
        {
            yield return Destinations.AccessToken;
            yield return Destinations.IdentityToken;
            yield break;
        }

        if (claim.Type == TenantClaim)
        {
            yield return Destinations.AccessToken;
            yield break;
        }

        if (claim.Type == Claims.Name)
        {
            yield return Destinations.AccessToken;
            if (claim.Subject?.HasScope(Scopes.Profile) == true)
                yield return Destinations.IdentityToken;
            yield break;
        }

        if (claim.Type == Claims.Email)
        {
            yield return Destinations.AccessToken;
            if (claim.Subject?.HasScope(Scopes.Email) == true)
                yield return Destinations.IdentityToken;
            yield break;
        }

        if (claim.Type == Claims.Role)
        {
            yield return Destinations.AccessToken;
            if (claim.Subject?.HasScope(Scopes.Roles) == true)
                yield return Destinations.IdentityToken;
            yield break;
        }

        // Security stamps are retained only in the authorization-code/refresh-token principal.
        if (claim.Type == SecurityStampClaim)
            yield break;

        yield return Destinations.AccessToken;
    }

    private static string RenderLoginPage(
        HttpContext context,
        IAntiforgery antiforgery,
        string returnUrl,
        string? error)
    {
        var token = antiforgery.GetAndStoreTokens(context);
        var errorMarkup = error is null
            ? string.Empty
            : $"<p role=\"alert\" style=\"color:#a12727\">{HtmlEncoder.Default.Encode(error)}</p>";

        return $"""
            <!doctype html>
            <html lang="fa" dir="rtl">
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1">
              <title>ورود به دابریا</title>
            </head>
            <body style="font-family:Tahoma,Arial,sans-serif;max-width:420px;margin:48px auto;padding:24px">
              <h2>DABERIA | دابریا</h2>
              <p>برای ورود از حساب سازمانی خود استفاده کنید.</p>
              {errorMarkup}
              <form method="post" action="/auth/login">
                <input type="hidden" name="{HtmlEncoder.Default.Encode(token.FormFieldName)}" value="{HtmlEncoder.Default.Encode(token.RequestToken ?? string.Empty)}">
                <input type="hidden" name="returnUrl" value="{HtmlEncoder.Default.Encode(returnUrl)}">
                <label for="username">نام کاربری یا ایمیل</label>
                <input id="username" name="username" autocomplete="username" required style="display:block;width:100%;padding:12px;margin:8px 0 16px">
                <label for="password">رمز عبور</label>
                <input id="password" type="password" name="password" autocomplete="current-password" required style="display:block;width:100%;padding:12px;margin:8px 0 20px">
                <button type="submit" style="padding:12px 24px">ورود</button>
              </form>
            </body>
            </html>
            """;
    }

    private static bool IsAuthorizationReturnUrl(string? value)
    {
        if (!IsLocalReturnUrl(value)) return false;
        var path = value!.Split('?', 2)[0];
        return string.Equals(path, "/connect/authorize", StringComparison.Ordinal);
    }

    private static bool IsLocalReturnUrl(string? value)
    {
        if (string.IsNullOrWhiteSpace(value) ||
            !value.StartsWith("/", StringComparison.Ordinal) ||
            value.StartsWith("//", StringComparison.Ordinal) ||
            value.Contains('\\') ||
            value.Contains('\r') ||
            value.Contains('\n'))
            return false;

        return Uri.TryCreate(value, UriKind.Relative, out _);
    }

    private static string ReplaceTenantQueryValue(string returnUrl, string tenantId)
    {
        var question = returnUrl.IndexOf('?');
        var path = question < 0 ? returnUrl : returnUrl[..question];
        var existingQuery = question < 0
            ? new Dictionary<string, StringValues>()
            : QueryHelpers.ParseQuery(returnUrl[(question + 1)..]);

        var remaining = existingQuery
            .Where(pair => !string.Equals(pair.Key, "tenant_id", StringComparison.OrdinalIgnoreCase))
            .ToDictionary(pair => pair.Key, pair => pair.Value, StringComparer.OrdinalIgnoreCase);

        return QueryHelpers.AddQueryString(path + QueryString.Create(remaining), "tenant_id", tenantId);
    }

    private sealed record TenantChoice(Guid TenantId, string TenantName);
}
