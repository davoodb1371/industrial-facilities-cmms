using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;

namespace IndustrialFacilities.Api.Tests;

// Account-management routes are registered with the authorization server in production.
// Keep the membership test authentication handler, but configure OIDC at host level.
public sealed class IdentityFlowApiFactory : ApiFactory
{
    protected override bool OpenIddictServerEnabledForTests => true;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("OpenIddict:ServerEnabled", "true");
        builder.UseSetting("Authentication:Authority", "https://localhost/");
        builder.UseSetting("Authentication:Audience", "daberia-api");
        base.ConfigureWebHost(builder);
        builder.ConfigureAppConfiguration((_, configuration) =>
        {
            configuration.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["OpenIddict:ServerEnabled"] = "true",
                ["Authentication:Authority"] = "https://localhost/",
                ["Authentication:Audience"] = "daberia-api"
            });
        });
    }
}
