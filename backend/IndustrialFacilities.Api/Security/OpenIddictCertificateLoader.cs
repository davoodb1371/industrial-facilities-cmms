using System.Security.Cryptography.X509Certificates;

namespace IndustrialFacilities.Api.Security;

public static class OpenIddictCertificateLoader
{
    public static X509Certificate2 Load(IConfiguration configuration, string section)
    {
        var path = configuration[$"{section}:Path"];
        var password = configuration[$"{section}:Password"];
        if (string.IsNullOrWhiteSpace(path) || string.IsNullOrWhiteSpace(password))
            throw new InvalidOperationException($"OIDC certificate configuration '{section}' is incomplete.");

        if (!File.Exists(path))
            throw new FileNotFoundException($"The configured OIDC certificate for '{section}' was not found.", path);

        var certificate = X509CertificateLoader.LoadPkcs12FromFile(
            path,
            password,
            X509KeyStorageFlags.EphemeralKeySet);

        var now = DateTimeOffset.UtcNow;
        if (!certificate.HasPrivateKey ||
            certificate.NotBefore.ToUniversalTime() > now.UtcDateTime ||
            certificate.NotAfter.ToUniversalTime() <= now.UtcDateTime)
        {
            certificate.Dispose();
            throw new InvalidOperationException(
                $"The OIDC certificate configured at '{section}:Path' must be current and contain a private key.");
        }

        return certificate;
    }
}
