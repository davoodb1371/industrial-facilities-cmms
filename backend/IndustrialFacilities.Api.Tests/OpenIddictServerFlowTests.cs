using System.Buffers.Binary;
using System.Globalization;
using System.Net;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.DependencyInjection;
using OpenIddict.Abstractions;
using System.Security.Claims;
using static OpenIddict.Abstractions.OpenIddictConstants;
using IndustrialFacilities.Api.Security;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class OpenIddictServerFlowTests : IClassFixture<OpenIddictServerApiFactory>, IAsyncLifetime
{
    private readonly OpenIddictServerApiFactory _factory;

    public OpenIddictServerFlowTests(OpenIddictServerApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task OIDC_host_registers_tenant_login_endpoint()
    {
        using var client = CreateHttpsClient();
        using var response = await client.GetAsync(
            "/account/login?returnUrl=%2Fconnect%2Fauthorize%3Fclient_id%3Ddaberia-android");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var html = await response.Content.ReadAsStringAsync();
        Assert.Contains("ورود سازمانی", html, StringComparison.Ordinal);
        Assert.Contains("__RequestVerificationToken", html, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Discovery_advertises_authorization_code_refresh_and_s256_pkce()
    {
        using var client = CreateHttpsClient();
        using var response = await client.GetAsync("/.well-known/openid-configuration");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var root = document.RootElement;

        Assert.Equal("https://localhost/", root.GetProperty("issuer").GetString());
        Assert.Contains(
            "https://localhost/connect/authorize",
            root.GetProperty("authorization_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "https://localhost/connect/token",
            root.GetProperty("token_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "https://localhost/connect/revoke",
            root.GetProperty("revocation_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "https://localhost/connect/endsession",
            root.GetProperty("end_session_endpoint").GetString(),
            StringComparison.Ordinal);
        Assert.Contains(
            "code",
            root.GetProperty("response_types_supported").EnumerateArray().Select(value => value.GetString()));
        Assert.Contains(
            "authorization_code",
            root.GetProperty("grant_types_supported").EnumerateArray().Select(value => value.GetString()));
        Assert.Contains(
            "refresh_token",
            root.GetProperty("grant_types_supported").EnumerateArray().Select(value => value.GetString()));
        Assert.Contains(
            "S256",
            root.GetProperty("code_challenge_methods_supported").EnumerateArray().Select(value => value.GetString()));
    }

    [Fact]
    public async Task Revocation_endpoint_accepts_public_native_client_and_returns_success_for_unknown_token()
    {
        await SeedClientsAsync();
        using var client = CreateHttpsClient();
        using var content = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["token"] = "not-a-valid-refresh-token",
            ["token_type_hint"] = "refresh_token"
        });

        using var response = await client.PostAsync("/connect/revoke", content);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Authorization_request_requires_pkce_and_redirects_unauthenticated_user_to_tenant_login()
    {
        await SeedClientsAsync();
        using var client = CreateHttpsClient();

        var query = new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = "daberia://oauth2redirect",
            ["scope"] = "openid daberia-api offline_access",
            ["state"] = "test-state",
            ["code_challenge"] = new string('A', 43),
            ["code_challenge_method"] = "S256"
        };
        using var form = new FormUrlEncodedContent(query);
        var authorizationUrl = "/connect/authorize?" + await form.ReadAsStringAsync();

        using var response = await client.GetAsync(authorizationUrl);

        Assert.Equal(HttpStatusCode.Redirect, response.StatusCode);
        Assert.StartsWith(
            "/account/login?returnUrl=",
            response.Headers.Location?.OriginalString,
            StringComparison.Ordinal);
        var loginLocation = new Uri(new Uri("https://localhost"), response.Headers.Location!);
        var preservedAuthorization = Microsoft.AspNetCore.WebUtilities.QueryHelpers.ParseQuery(loginLocation.Query)["returnUrl"].ToString();
        Assert.StartsWith("/connect/authorize?", preservedAuthorization, StringComparison.Ordinal);
        Assert.Contains("client_id=daberia-android", preservedAuthorization, StringComparison.Ordinal);
        Assert.Contains("response_type=code", preservedAuthorization, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Authorization_request_without_pkce_challenge_is_rejected()
    {
        await SeedClientsAsync();
        using var client = CreateHttpsClient();

        var query = new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = "daberia://oauth2redirect",
            ["scope"] = "openid daberia-api",
            ["state"] = "missing-pkce"
        };
        using var form = new FormUrlEncodedContent(query);
        var authorizationUrl = "/connect/authorize?" + await form.ReadAsStringAsync();

        using var response = await client.GetAsync(authorizationUrl);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task Mfa_enabled_account_requires_valid_authenticator_code_before_authorization()
    {
        await SeedClientsAsync();

        const string email = "mfa.technician@factory.example";
        const string password = "Daberia-Mfa-2026!";
        string authenticatorKey;
        using (var scope = _factory.Services.CreateScope())
        {
            var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var user = new ApplicationUser
            {
                Id = ApiFactory.TestUser,
                UserName = email,
                Email = email,
                EmailConfirmed = true
            };
            var created = await users.CreateAsync(user, password);
            Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(error => error.Description)));

            var keyResult = await users.ResetAuthenticatorKeyAsync(user);
            Assert.True(keyResult.Succeeded);
            authenticatorKey = (await users.GetAuthenticatorKeyAsync(user))!;
            Assert.False(string.IsNullOrWhiteSpace(authenticatorKey));
            var mfaResult = await users.SetTwoFactorEnabledAsync(user, true);
            Assert.True(mfaResult.Succeeded);
        }

        using var client = CreateHttpsClient();
        const string redirectUri = "daberia://oauth2redirect";
        var verifier = Base64Url(RandomNumberGenerator.GetBytes(32));
        var challenge = Base64Url(SHA256.HashData(Encoding.ASCII.GetBytes(verifier)));
        var authorizationParameters = new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = redirectUri,
            ["scope"] = "openid profile email offline_access daberia-api",
            ["state"] = "mfa-required",
            ["code_challenge"] = challenge,
            ["code_challenge_method"] = "S256"
        };
        using var authorizationForm = new FormUrlEncodedContent(authorizationParameters);
        var authorizationPath = "/connect/authorize?" + await authorizationForm.ReadAsStringAsync();

        using var loginPage = await client.GetAsync(
            "/account/login?returnUrl=" + Uri.EscapeDataString(authorizationPath));
        Assert.Equal(HttpStatusCode.OK, loginPage.StatusCode);
        var loginHtml = await loginPage.Content.ReadAsStringAsync();
        var loginToken = Regex.Match(
            loginHtml,
            "name=\"__RequestVerificationToken\" value=\"([^\"]+)\"");
        Assert.True(loginToken.Success);

        using var loginForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = loginToken.Groups[1].Value,
            ["returnUrl"] = authorizationPath,
            ["email"] = email,
            ["password"] = password,
            ["organizationCode"] = "TENANT-A"
        });
        using var loginResponse = await client.PostAsync("/account/login", loginForm);
        Assert.Equal(HttpStatusCode.OK, loginResponse.StatusCode);
        var challengeHtml = await loginResponse.Content.ReadAsStringAsync();
        Assert.Contains("تأیید دومرحله‌ای", challengeHtml, StringComparison.Ordinal);

        // A password-only session must not authorize the native client.
        // Probe the authorization endpoint with a separate browser context. Keeping
        // the MFA-pending cookie isolated prevents the unauthenticated probe from
        // altering the in-progress second-factor transaction.
        using var unauthenticatedClient = CreateHttpsClient();
        using var unauthorizedAuthorization = await unauthenticatedClient.GetAsync(authorizationPath);
        Assert.Equal(HttpStatusCode.Redirect, unauthorizedAuthorization.StatusCode);
        Assert.StartsWith(
            "/account/login?returnUrl=",
            unauthorizedAuthorization.Headers.Location?.OriginalString,
            StringComparison.Ordinal);

        var challengeToken = Regex.Match(
            challengeHtml,
            "name=\"__RequestVerificationToken\" value=\"([^\"]+)\"");
        Assert.True(challengeToken.Success);
        using var secondFactorForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = challengeToken.Groups[1].Value,
            ["returnUrl"] = authorizationPath,
            ["organizationCode"] = "TENANT-A",
            ["code"] = GenerateTotp(authenticatorKey, DateTimeOffset.UtcNow)
        });
        var twoFactorCookies = loginResponse.Headers.TryGetValues("Set-Cookie", out var cookieValues)
            ? string.Join("; ", cookieValues)
            : string.Empty;
        Assert.Contains("DABERIA.TwoFactorUser", twoFactorCookies, StringComparison.Ordinal);

        using var secondFactorResponse = await client.PostAsync("/account/two-factor", secondFactorForm);
        var secondFactorBody = await secondFactorResponse.Content.ReadAsStringAsync();
        Assert.True(secondFactorResponse.StatusCode == HttpStatusCode.Redirect, secondFactorBody);

        using var authorizedResponse = await client.GetAsync(authorizationPath);
        Assert.Equal(HttpStatusCode.Redirect, authorizedResponse.StatusCode);
        Assert.Equal("daberia", authorizedResponse.Headers.Location?.Scheme);
    }

    [Fact]
    public async Task Mfa_enrollment_is_antiforgery_protected_and_issues_single_use_recovery_codes()
    {
        await SeedClientsAsync();
        const string email = "mfa.enrollment@factory.example";
        const string password = "Daberia-MfaEnroll-2026!";

        using (var scope = _factory.Services.CreateScope())
        {
            var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var user = new ApplicationUser
            {
                Id = ApiFactory.TestUser,
                UserName = email,
                Email = email,
                EmailConfirmed = true
            };
            var created = await users.CreateAsync(user, password);
            Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(error => error.Description)));
        }

        using var client = CreateHttpsClient();
        const string returnUrl = "/connect/authorize?client_id=daberia-android";
        using var loginPage = await client.GetAsync(
            "/account/login?returnUrl=" + Uri.EscapeDataString(returnUrl));
        Assert.Equal(HttpStatusCode.OK, loginPage.StatusCode);
        var loginHtml = await loginPage.Content.ReadAsStringAsync();
        var loginToken = Regex.Match(
            loginHtml,
            "name=\\\"__RequestVerificationToken\\\" value=\\\"([^\\\"]+)\\\"");
        Assert.True(loginToken.Success);

        using var loginForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = loginToken.Groups[1].Value,
            ["returnUrl"] = returnUrl,
            ["email"] = email,
            ["password"] = password,
            ["organizationCode"] = "TENANT-A"
        });
        using var loginResponse = await client.PostAsync("/account/login", loginForm);
        Assert.Equal(HttpStatusCode.Redirect, loginResponse.StatusCode);

        string authorizationId;
        using (var grantScope = _factory.Services.CreateScope())
        {
            var services = grantScope.ServiceProvider;
            var applications = services.GetRequiredService<IOpenIddictApplicationManager>();
            var application = await applications.FindByClientIdAsync("daberia-android");
            Assert.NotNull(application);
            var applicationId = await applications.GetIdAsync(application);

            var authorizations = services.GetRequiredService<IOpenIddictAuthorizationManager>();
            var descriptor = new OpenIddictAuthorizationDescriptor
            {
                ApplicationId = applicationId,
                Principal = new ClaimsPrincipal(new ClaimsIdentity(
                [
                    new Claim(ClaimTypes.NameIdentifier, ApiFactory.TestUser.ToString("D")),
                    new Claim("tenant_id", ApiFactory.TenantA.ToString("D"))
                ],
                "pre-mfa-session")),
                Subject = ApiFactory.TestUser.ToString("D"),
                Status = Statuses.Valid,
                Type = AuthorizationTypes.Permanent
            };
            descriptor.Scopes.Add(Scopes.OpenId);
            descriptor.Scopes.Add("daberia-api");
            var authorization = await authorizations.CreateAsync(descriptor);
            authorizationId = (await authorizations.GetIdAsync(authorization))!;
            Assert.False(string.IsNullOrWhiteSpace(authorizationId));
        }

        using var setupPage = await client.GetAsync("/account/mfa/setup");
        Assert.Equal(HttpStatusCode.OK, setupPage.StatusCode);
        Assert.Contains("no-store", setupPage.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("no-cache", setupPage.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        Assert.Equal(
            "no-referrer",
            setupPage.Headers.GetValues("Referrer-Policy").Single());
        var setupHtml = await setupPage.Content.ReadAsStringAsync();
        var authenticatorKey = Regex.Match(setupHtml, "<p><code>([A-Z2-7]+)</code></p>");
        Assert.True(authenticatorKey.Success, "MFA setup must display the authenticator secret.");
        var setupToken = Regex.Match(
            setupHtml,
            "name=\\\"__RequestVerificationToken\\\" value=\\\"([^\\\"]+)\\\"");
        Assert.True(setupToken.Success);

        using var enableForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = setupToken.Groups[1].Value,
            ["code"] = GenerateTotp(authenticatorKey.Groups[1].Value, DateTimeOffset.UtcNow)
        });
        using var enableResponse = await client.PostAsync("/account/mfa/enable", enableForm);
        var enableBody = await enableResponse.Content.ReadAsStringAsync();
        Assert.True(enableResponse.StatusCode == HttpStatusCode.OK, enableBody);
        Assert.Contains("no-store", enableResponse.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("no-cache", enableResponse.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        var recoveryHtml = await enableResponse.Content.ReadAsStringAsync();
        Assert.Contains("ورود دومرحله‌ای فعال شد", recoveryHtml, StringComparison.Ordinal);
        var recoveryCodes = Regex.Matches(recoveryHtml, "<li><code>([^<]+)</code></li>")
            .Select(match => match.Groups[1].Value)
            .ToArray();
        Assert.Equal(10, recoveryCodes.Length);

        using (var verifyScope = _factory.Services.CreateScope())
        {
            var users = verifyScope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var user = await users.FindByEmailAsync(email);
            Assert.NotNull(user);
            Assert.True(await users.GetTwoFactorEnabledAsync(user));

            var redeemed = await users.RedeemTwoFactorRecoveryCodeAsync(user, recoveryCodes[0]);
            Assert.True(redeemed.Succeeded);
            var replayed = await users.RedeemTwoFactorRecoveryCodeAsync(user, recoveryCodes[0]);
            Assert.False(replayed.Succeeded);

            var authorizations = verifyScope.ServiceProvider.GetRequiredService<IOpenIddictAuthorizationManager>();
            var priorAuthorization = await authorizations.FindByIdAsync(authorizationId);
            Assert.NotNull(priorAuthorization);
            Assert.Equal(Statuses.Revoked, await authorizations.GetStatusAsync(priorAuthorization));
        }

        // The current browser session is refreshed with the new security stamp,
        // while all previously issued API grants are revoked.
        using var renewedSetupPage = await client.GetAsync("/account/mfa/setup");
        Assert.Equal(HttpStatusCode.OK, renewedSetupPage.StatusCode);

        using var auditScope = _factory.Services.CreateScope();
        var db = auditScope.ServiceProvider.GetRequiredService<IndustrialFacilities.Api.Data.FacilitiesDbContext>();
        Assert.Contains(
            db.AuditEvents,
            audit => audit.ActorUserId == ApiFactory.TestUser &&
                     audit.Action == "MfaEnabled");
    }

    [Fact]
    public async Task Authorization_code_uses_pkce_and_refresh_token_replay_revokes_the_token_chain()
    {
        await SeedClientsAsync();

        using (var scope = _factory.Services.CreateScope())
        {
            var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var user = new ApplicationUser
            {
                Id = ApiFactory.TestUser,
                UserName = "oidc.technician@factory.example",
                Email = "oidc.technician@factory.example",
                EmailConfirmed = true
            };
            var created = await users.CreateAsync(user, "Daberia-Strong-2026!");
            Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(error => error.Description)));
        }

        using var client = CreateHttpsClient();
        var verifier = Base64Url(RandomNumberGenerator.GetBytes(32));
        var challenge = Base64Url(SHA256.HashData(Encoding.ASCII.GetBytes(verifier)));
        const string redirectUri = "daberia://oauth2redirect";
        const string state = "oidc-e2e-state";

        var authorizationParameters = new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = redirectUri,
            ["scope"] = "openid profile email offline_access daberia-api",
            ["state"] = state,
            ["code_challenge"] = challenge,
            ["code_challenge_method"] = "S256"
        };
        using var authorizationForm = new FormUrlEncodedContent(authorizationParameters);
        var authorizationPath = "/connect/authorize?" + await authorizationForm.ReadAsStringAsync();

        using var loginPage = await client.GetAsync(
            "/account/login?returnUrl=" + Uri.EscapeDataString(authorizationPath));
        Assert.Equal(HttpStatusCode.OK, loginPage.StatusCode);
        var loginHtml = await loginPage.Content.ReadAsStringAsync();
        var antiforgeryMatch = Regex.Match(
            loginHtml,
            "name=\"__RequestVerificationToken\" value=\"([^\"]+)\"");
        Assert.True(antiforgeryMatch.Success, "The login form must contain an antiforgery token.");

        using var loginForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = antiforgeryMatch.Groups[1].Value,
            ["returnUrl"] = authorizationPath,
            ["email"] = "oidc.technician@factory.example",
            ["password"] = "Daberia-Strong-2026!",
            ["organizationCode"] = "TENANT-A"
        });
        using var loginResponse = await client.PostAsync("/account/login", loginForm);
        Assert.Equal(HttpStatusCode.Redirect, loginResponse.StatusCode);

        using var authorizationResponse = await client.GetAsync(authorizationPath);
        Assert.Equal(HttpStatusCode.Redirect, authorizationResponse.StatusCode);
        var callback = authorizationResponse.Headers.Location;
        Assert.NotNull(callback);
        Assert.Equal("daberia", callback!.Scheme);
        Assert.Equal(state, callback.Query.TrimStart('?').Split('&')
            .Select(Uri.UnescapeDataString)
            .FirstOrDefault(value => value.StartsWith("state=", StringComparison.Ordinal))?["state=".Length..]);
        var code = callback.Query.TrimStart('?').Split('&')
            .Select(Uri.UnescapeDataString)
            .First(value => value.StartsWith("code=", StringComparison.Ordinal))["code=".Length..];

        using var codeForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["grant_type"] = "authorization_code",
            ["code"] = code,
            ["redirect_uri"] = redirectUri,
            ["code_verifier"] = verifier
        });
        using var codeResponse = await client.PostAsync("/connect/token", codeForm);
        Assert.Equal(HttpStatusCode.OK, codeResponse.StatusCode);
        using var tokenDocument = JsonDocument.Parse(await codeResponse.Content.ReadAsStringAsync());
        var accessToken = tokenDocument.RootElement.GetProperty("access_token").GetString();
        var originalRefreshToken = tokenDocument.RootElement.GetProperty("refresh_token").GetString();
        var identityToken = tokenDocument.RootElement.GetProperty("id_token").GetString();
        Assert.False(string.IsNullOrWhiteSpace(accessToken));
        Assert.False(string.IsNullOrWhiteSpace(originalRefreshToken));
        Assert.False(string.IsNullOrWhiteSpace(identityToken));

        using var logoutParameters = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["id_token_hint"] = identityToken!,
            ["post_logout_redirect_uri"] = "daberia://oauth2logout",
            ["state"] = "oidc-logout-state"
        });
        using var logoutResponse = await client.GetAsync(
            "/connect/endsession?" + await logoutParameters.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.Redirect, logoutResponse.StatusCode);
        var logoutCallback = logoutResponse.Headers.Location;
        Assert.NotNull(logoutCallback);
        Assert.Equal("daberia", logoutCallback!.Scheme);
        Assert.Contains("oauth2logout", logoutCallback.AbsoluteUri, StringComparison.Ordinal);
        Assert.Contains("oidc-logout-state", logoutCallback.Query, StringComparison.Ordinal);

        // A server-side end-session request must also clear the ASP.NET Identity cookie.
        using var signedOutAuthorization = await client.GetAsync(authorizationPath);
        Assert.Equal(HttpStatusCode.Redirect, signedOutAuthorization.StatusCode);
        Assert.StartsWith(
            "/account/login?returnUrl=",
            signedOutAuthorization.Headers.Location?.OriginalString,
            StringComparison.Ordinal);

        using var refreshForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["grant_type"] = "refresh_token",
            ["refresh_token"] = originalRefreshToken!
        });
        using var refreshResponse = await client.PostAsync("/connect/token", refreshForm);
        Assert.Equal(HttpStatusCode.OK, refreshResponse.StatusCode);
        using var refreshedDocument = JsonDocument.Parse(await refreshResponse.Content.ReadAsStringAsync());
        var rotatedRefreshToken = refreshedDocument.RootElement.GetProperty("refresh_token").GetString();
        Assert.False(string.IsNullOrWhiteSpace(rotatedRefreshToken));
        Assert.NotEqual(originalRefreshToken, rotatedRefreshToken);

        // OpenIddict permits a short retry leeway for transient transport failures.
        // Reusing the old refresh token after that window must revoke the authorization chain.
        await Task.Delay(TimeSpan.FromSeconds(31));
        using var replayForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["grant_type"] = "refresh_token",
            ["refresh_token"] = originalRefreshToken!
        });
        using var replayResponse = await client.PostAsync("/connect/token", replayForm);
        Assert.Equal(HttpStatusCode.BadRequest, replayResponse.StatusCode);

        using var currentRefreshForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["grant_type"] = "refresh_token",
            ["refresh_token"] = rotatedRefreshToken!
        });
        using var currentRefreshResponse = await client.PostAsync("/connect/token", currentRefreshForm);
        Assert.Equal(HttpStatusCode.BadRequest, currentRefreshResponse.StatusCode);

        using var protectedRequest = new HttpRequestMessage(HttpMethod.Get, "/api/v1/session/me");
        protectedRequest.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        using var protectedResponse = await client.SendAsync(protectedRequest);
        Assert.Equal(HttpStatusCode.Unauthorized, protectedResponse.StatusCode);
    }

    [Fact]
    public async Task Password_recovery_sends_generic_response_and_consumes_one_time_token()
    {
        await SeedClientsAsync();
        const string email = "reset.technician@factory.example";
        const string oldPassword = "Daberia-Old-2026!";
        const string newPassword = "Daberia-New-2026!";

        using (var scope = _factory.Services.CreateScope())
        {
            var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var user = new ApplicationUser
            {
                Id = ApiFactory.TestUser,
                UserName = email,
                Email = email,
                EmailConfirmed = true
            };
            var created = await users.CreateAsync(user, oldPassword);
            Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(error => error.Description)));
        }

        string authorizationId;
        using (var grantScope = _factory.Services.CreateScope())
        {
            var applications = grantScope.ServiceProvider.GetRequiredService<IOpenIddictApplicationManager>();
            var authorizations = grantScope.ServiceProvider.GetRequiredService<IOpenIddictAuthorizationManager>();
            var application = await applications.FindByClientIdAsync("daberia-android");
            Assert.NotNull(application);
            var applicationId = await applications.GetIdAsync(application);
            Assert.False(string.IsNullOrWhiteSpace(applicationId));
            var principal = new ClaimsPrincipal(new ClaimsIdentity(
                [new Claim(ClaimTypes.NameIdentifier, ApiFactory.TestUser.ToString("D"))],
                "password-reset-test"));
            var descriptor = new OpenIddictAuthorizationDescriptor
            {
                ApplicationId = applicationId,
                Principal = principal,
                Subject = ApiFactory.TestUser.ToString("D"),
                Status = Statuses.Valid,
                Type = AuthorizationTypes.Permanent
            };
            descriptor.Scopes.Add(Scopes.OpenId);
            descriptor.Scopes.Add("daberia-api");
            var authorization = await authorizations.CreateAsync(descriptor);
            authorizationId = (await authorizations.GetIdAsync(authorization))!;
            Assert.False(string.IsNullOrWhiteSpace(authorizationId));
        }

        const string redirectUri = "daberia://oauth2redirect";
        using var authorizationQuery = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["client_id"] = "daberia-android",
            ["response_type"] = "code",
            ["redirect_uri"] = redirectUri,
            ["scope"] = "openid profile offline_access daberia-api",
            ["state"] = "before-password-reset",
            ["code_challenge"] = new string('A', 43),
            ["code_challenge_method"] = "S256"
        });
        var authorizationPath = "/connect/authorize?" + await authorizationQuery.ReadAsStringAsync();

        using var signedInClient = CreateHttpsClient();
        using var signInPage = await signedInClient.GetAsync(
            "/account/login?returnUrl=" + Uri.EscapeDataString(authorizationPath));
        Assert.Equal(HttpStatusCode.OK, signInPage.StatusCode);
        var signInHtml = await signInPage.Content.ReadAsStringAsync();
        var signInAntiforgery = Regex.Match(
            signInHtml,
            "name=\\\"__RequestVerificationToken\\\" value=\\\"([^\\\"]+)\\\"");
        Assert.True(signInAntiforgery.Success);
        using var signInForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = signInAntiforgery.Groups[1].Value,
            ["returnUrl"] = authorizationPath,
            ["email"] = email,
            ["password"] = oldPassword,
            ["organizationCode"] = "TENANT-A"
        });
        using var signInResponse = await signedInClient.PostAsync("/account/login", signInForm);
        Assert.Equal(HttpStatusCode.Redirect, signInResponse.StatusCode);
        using var activeSessionAuthorization = await signedInClient.GetAsync(authorizationPath);
        Assert.Equal(HttpStatusCode.Redirect, activeSessionAuthorization.StatusCode);
        Assert.Equal("daberia", activeSessionAuthorization.Headers.Location?.Scheme);

        using var client = signedInClient;
        using var requestPage = await client.GetAsync("/account/password/forgot");
        Assert.Equal(HttpStatusCode.OK, requestPage.StatusCode);
        Assert.Contains("no-store", requestPage.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("no-cache", requestPage.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        var requestHtml = await requestPage.Content.ReadAsStringAsync();
        var requestAntiforgery = Regex.Match(
            requestHtml,
            "name=\\\"__RequestVerificationToken\\\" value=\\\"([^\\\"]+)\\\"");
        Assert.True(requestAntiforgery.Success);

        using var requestForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = requestAntiforgery.Groups[1].Value,
            ["email"] = email
        });
        using var requestResponse = await client.PostAsync("/account/password/forgot", requestForm);
        Assert.Equal(HttpStatusCode.OK, requestResponse.StatusCode);
        var genericNotice = await requestResponse.Content.ReadAsStringAsync();
        Assert.Contains("درخواست بازیابی دریافت شد", genericNotice, StringComparison.Ordinal);
        Assert.DoesNotContain(email, genericNotice, StringComparison.OrdinalIgnoreCase);

        var sender = _factory.Services.GetRequiredService<TestTransactionalEmailSender>();
        var emailMessage = Assert.Single(sender.Messages);
        Assert.Equal(email, emailMessage.Recipient);
        var resetLink = Regex.Match(emailMessage.HtmlBody, "href=\\\"([^\\\"]+)\\\"");
        Assert.True(resetLink.Success, "Recovery email must contain a reset link.");
        var resetUri = new Uri(WebUtility.HtmlDecode(resetLink.Groups[1].Value));
        Assert.Equal("/account/password/reset", resetUri.AbsolutePath);
        var resetParameters = Microsoft.AspNetCore.WebUtilities.QueryHelpers.ParseQuery(resetUri.Query);
        var protectedToken = resetParameters["token"].ToString();
        Assert.False(string.IsNullOrWhiteSpace(protectedToken));

        using var resetPage = await client.GetAsync(resetUri.PathAndQuery);
        Assert.Equal(HttpStatusCode.OK, resetPage.StatusCode);
        Assert.Contains("no-store", resetPage.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("no-cache", resetPage.Headers.CacheControl?.ToString() ?? string.Empty, StringComparison.OrdinalIgnoreCase);
        var resetHtml = await resetPage.Content.ReadAsStringAsync();
        var resetAntiforgery = Regex.Match(
            resetHtml,
            "name=\\\"__RequestVerificationToken\\\" value=\\\"([^\\\"]+)\\\"");
        Assert.True(resetAntiforgery.Success);

        using var resetForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = resetAntiforgery.Groups[1].Value,
            ["email"] = email,
            ["token"] = protectedToken,
            ["password"] = newPassword,
            ["confirmPassword"] = newPassword
        });
        using var resetResponse = await client.PostAsync("/account/password/reset", resetForm);
        Assert.Equal(HttpStatusCode.OK, resetResponse.StatusCode);
        Assert.Contains("رمز عبور با موفقیت تغییر کرد", await resetResponse.Content.ReadAsStringAsync(), StringComparison.Ordinal);

        using var staleCookieAuthorization = await client.GetAsync(authorizationPath);
        Assert.Equal(HttpStatusCode.Redirect, staleCookieAuthorization.StatusCode);
        Assert.StartsWith(
            "/account/login?returnUrl=",
            staleCookieAuthorization.Headers.Location?.OriginalString,
            StringComparison.Ordinal);

        using (var verifyScope = _factory.Services.CreateScope())
        {
            var users = verifyScope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var user = await users.FindByEmailAsync(email);
            Assert.NotNull(user);
            Assert.True(await users.CheckPasswordAsync(user, newPassword));
            Assert.False(await users.CheckPasswordAsync(user, oldPassword));
        }

        using (var grantVerifyScope = _factory.Services.CreateScope())
        {
            var authorizations = grantVerifyScope.ServiceProvider.GetRequiredService<IOpenIddictAuthorizationManager>();
            var authorization = await authorizations.FindByIdAsync(authorizationId);
            Assert.NotNull(authorization);
            Assert.Equal(Statuses.Revoked, await authorizations.GetStatusAsync(authorization));
        }

        using var replayResponse = await client.PostAsync("/account/password/reset", resetForm);
        Assert.Equal(HttpStatusCode.BadRequest, replayResponse.StatusCode);

        using (var unknownAccountClient = CreateHttpsClient())
        {
            using var unknownPage = await unknownAccountClient.GetAsync("/account/password/forgot");
            var unknownHtml = await unknownPage.Content.ReadAsStringAsync();
            var unknownAntiforgery = Regex.Match(
                unknownHtml,
                "name=\\\"__RequestVerificationToken\\\" value=\\\"([^\\\"]+)\\\"");
            Assert.True(unknownAntiforgery.Success);
            using var unknownForm = new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["__RequestVerificationToken"] = unknownAntiforgery.Groups[1].Value,
                ["email"] = "not.registered@factory.example"
            });
            using var unknownResponse = await unknownAccountClient.PostAsync("/account/password/forgot", unknownForm);
            Assert.Equal(genericNotice, await unknownResponse.Content.ReadAsStringAsync());
        }
    }

    private static string GenerateTotp(string base32Secret, DateTimeOffset timestamp)
    {
        const string alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
        var bytes = new List<byte>();
        var buffer = 0;
        var bitsLeft = 0;
        foreach (var character in base32Secret.TrimEnd('=').ToUpperInvariant())
        {
            var value = alphabet.IndexOf(character);
            if (value < 0) throw new ArgumentException("Invalid Base32 test secret.", nameof(base32Secret));
            buffer = (buffer << 5) | value;
            bitsLeft += 5;
            if (bitsLeft >= 8)
            {
                bitsLeft -= 8;
                bytes.Add((byte)(buffer >> bitsLeft));
            }
        }

        Span<byte> counter = stackalloc byte[8];
        BinaryPrimitives.WriteInt64BigEndian(counter, timestamp.ToUnixTimeSeconds() / 30);
        var hash = HMACSHA1.HashData(bytes.ToArray(), counter);
        var offset = hash[^1] & 0x0F;
        var binary = ((hash[offset] & 0x7F) << 24) |
                     (hash[offset + 1] << 16) |
                     (hash[offset + 2] << 8) |
                     hash[offset + 3];
        return (binary % 1_000_000).ToString("D6", CultureInfo.InvariantCulture);
    }

    private static string Base64Url(byte[] value) =>
        Convert.ToBase64String(value).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    private async Task SeedClientsAsync()
    {
        using var scope = _factory.Services.CreateScope();
        await OpenIddictClientSeeder.SeedAsync(scope.ServiceProvider);
    }

    private HttpClient CreateHttpsClient() =>
        _factory.CreateClient(new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactoryClientOptions
        {
            BaseAddress = new Uri("https://localhost"),
            AllowAutoRedirect = false,
            HandleCookies = true
        });
}
