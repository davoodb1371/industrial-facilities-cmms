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

        if (!configuration.GetValue<bool>("Identity:Oidc:Enabled"))
        {
            throw new InvalidOperationException(
                "Production authentication requires Identity:Oidc:Enabled=true; local demo authentication is not a production identity provider.");
        }

        RequireCertificateSetting(configuration, "Identity:Oidc:SigningCertificate:Path");
        RequireCertificateSetting(configuration, "Identity:Oidc:SigningCertificate:Password");
        RequireCertificateSetting(configuration, "Identity:Oidc:EncryptionCertificate:Path");
        RequireCertificateSetting(configuration, "Identity:Oidc:EncryptionCertificate:Password");
    }

    private static void RequireCertificateSetting(IConfiguration configuration, string key)
    {
        if (string.IsNullOrWhiteSpace(configuration[key]))
        {
            throw new InvalidOperationException(
                $"Production OIDC requires the external secret configuration value '{key}'.");
        }
    }
}
