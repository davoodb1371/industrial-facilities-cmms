using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;

namespace IndustrialFacilities.Api.Tests;

public sealed class OpenIddictServerApiFactory : ApiFactory
{
    protected override bool OpenIddictServerEnabledForTests => true;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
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
