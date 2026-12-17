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

        var passwordResult = await signInManager.CheckPasswordSignInAsync(
            user, password, lockoutOnFailure: true);
        if (!passwordResult.Succeeded)
        {
            return RenderLoginPage(
                context, antiforgery, returnUrl,
                "ورود ناموفق بود. اطلاعات حساب و کد سازمان را بررسی کنید.");
        }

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
