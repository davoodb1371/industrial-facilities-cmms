using Microsoft.Extensions.Configuration;

namespace IndustrialFacilities.Api.Security;

/// <summary>
/// Fails fast when a non-development deployment has no trustworthy OIDC issuer
/// configured. Development-only local demo authentication is never a production fallback.
/// </summary>
public static class ProductionAuthenticationConfiguration
{
    public static void Validate(IConfiguration configuration)
    {
        var authority = configuration["Authentication:Authority"];
        if (!Uri.TryCreate(authority, UriKind.Absolute, out var authorityUri) ||
            !string.Equals(authorityUri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) ||
            string.IsNullOrWhiteSpace(authorityUri.Host) ||
            !string.IsNullOrEmpty(authorityUri.UserInfo) ||
            !string.IsNullOrEmpty(authorityUri.Query) ||
            !string.IsNullOrEmpty(authorityUri.Fragment))
        {
            throw new InvalidOperationException(
                "Production authentication requires Authentication:Authority to be an absolute HTTPS OIDC issuer URL without credentials, query, or fragment.");
        }

        if (string.IsNullOrWhiteSpace(configuration["Authentication:Audience"]))
        {
            throw new InvalidOperationException(
                "Production authentication requires a non-empty Authentication:Audience.");
        }
    }
}
