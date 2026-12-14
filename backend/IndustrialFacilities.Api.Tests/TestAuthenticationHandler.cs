using System.Security.Claims;
using System.Text.Encodings.Web;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Authentication;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace IndustrialFacilities.Api.Tests;

public sealed class TestAuthenticationHandler : AuthenticationHandler<AuthenticationSchemeOptions>
{
    public const string SchemeName = "IntegrationTest";

    public TestAuthenticationHandler(
        IOptionsMonitor<AuthenticationSchemeOptions> options,
        ILoggerFactory logger,
        UrlEncoder encoder)
        : base(options, logger, encoder)
    {
    }

    protected override Task<AuthenticateResult> HandleAuthenticateAsync()
    {
        if (!Request.Headers.TryGetValue("X-Test-Authenticated", out var authenticated) ||
            !string.Equals(authenticated.ToString(), "true", StringComparison.OrdinalIgnoreCase))
        {
            return Task.FromResult(AuthenticateResult.NoResult());
        }

        var tenantId = Request.Headers.TryGetValue("X-Test-Tenant", out var tenantHeader)
            ? tenantHeader.ToString()
            : ApiFactory.TenantA.ToString();

        var userId = Request.Headers.TryGetValue("X-Test-User", out var userHeader) &&
                     Guid.TryParse(userHeader.ToString(), out var parsedUserId)
            ? parsedUserId
            : ApiFactory.TestUser;

        var claims = new[]
        {
            new Claim("sub", userId.ToString()),
            new Claim("tenant_id", tenantId),
            // Deliberately over-privileged legacy claim: API authorization must ignore it.
            new Claim("role", TenantRoleCodes.TenantAdmin)
        };

        var identity = new ClaimsIdentity(claims, SchemeName, "sub", "role");
        var principal = new ClaimsPrincipal(identity);
        var ticket = new AuthenticationTicket(principal, SchemeName);

        return Task.FromResult(AuthenticateResult.Success(ticket));
    }
}
