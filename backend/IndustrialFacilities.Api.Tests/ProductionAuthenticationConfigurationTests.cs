using IndustrialFacilities.Api.Security;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

public sealed class ProductionAuthenticationConfigurationTests
{
    [Fact]
    public void Production_authentication_requires_an_https_authority()
    {
        var configuration = CreateConfiguration("http://identity.example.com", "daberia-api");

        var exception = Assert.Throws<InvalidOperationException>(
            () => ProductionAuthenticationConfiguration.Validate(configuration));

        Assert.Contains("absolute HTTPS", exception.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void Production_authentication_requires_a_valid_authority()
    {
        var configuration = CreateConfiguration("not-a-url", "daberia-api");

        Assert.Throws<InvalidOperationException>(
            () => ProductionAuthenticationConfiguration.Validate(configuration));
    }

    [Fact]
    public void Production_authentication_requires_an_audience()
    {
        var configuration = CreateConfiguration("https://identity.example.com", null);

        var exception = Assert.Throws<InvalidOperationException>(
            () => ProductionAuthenticationConfiguration.Validate(configuration));

        Assert.Contains("Audience", exception.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void Production_authentication_accepts_an_https_issuer_and_audience()
    {
        var configuration = CreateConfiguration("https://identity.example.com/tenant", "daberia-api");

        ProductionAuthenticationConfiguration.Validate(configuration);
    }

    [Fact]
    public void Production_authentication_rejects_authority_urls_with_user_information()
    {
        var configuration = CreateConfiguration("https://user:password@identity.example.com", "daberia-api");

        Assert.Throws<InvalidOperationException>(
            () => ProductionAuthenticationConfiguration.Validate(configuration));
    }


    [Fact]
    public void Production_authentication_rejects_disabled_internal_oidc()
    {
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:Authority"] = "https://identity.example.com",
                ["Authentication:Audience"] = "daberia-api",
                ["Identity:Oidc:Enabled"] = "false",
                ["Identity:Oidc:SigningCertificate:Path"] = "/etc/daberia/signing.pfx",
                ["Identity:Oidc:SigningCertificate:Password"] = "configured",
                ["Identity:Oidc:EncryptionCertificate:Path"] = "/etc/daberia/encryption.pfx",
                ["Identity:Oidc:EncryptionCertificate:Password"] = "configured"
            })
            .Build();

        Assert.Throws<InvalidOperationException>(
            () => ProductionAuthenticationConfiguration.Validate(configuration));
    }

    private static IConfiguration CreateConfiguration(string? authority, string? audience)
    {
        return new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Authentication:Authority"] = authority,
                ["Authentication:Audience"] = audience,
                ["Identity:Oidc:Enabled"] = "true",
                ["Identity:Oidc:SigningCertificate:Path"] = "/etc/daberia/oidc-signing.pfx",
                ["Identity:Oidc:SigningCertificate:Password"] = "from-secret-store",
                ["Identity:Oidc:EncryptionCertificate:Path"] = "/etc/daberia/oidc-encryption.pfx",
                ["Identity:Oidc:EncryptionCertificate:Password"] = "from-secret-store"
            })
            .Build();
    }
}
