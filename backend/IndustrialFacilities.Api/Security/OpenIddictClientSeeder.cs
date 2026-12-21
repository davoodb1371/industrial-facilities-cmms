using Microsoft.Extensions.DependencyInjection;
using OpenIddict.Abstractions;
using static OpenIddict.Abstractions.OpenIddictConstants;

namespace IndustrialFacilities.Api.Security;

/// <summary>
/// Registers first-party public native clients. Run explicitly after the schema migration.
/// No client secret is generated or shipped to Android/Windows.
/// </summary>
public static class OpenIddictClientSeeder
{
    public static async Task SeedAsync(
        IServiceProvider services,
        CancellationToken cancellationToken = default)
    {
        var applications = services.GetRequiredService<IOpenIddictApplicationManager>();
        var scopes = services.GetRequiredService<IOpenIddictScopeManager>();

        if (await scopes.FindByNameAsync("daberia-api", cancellationToken) is null)
        {
            await scopes.CreateAsync(new OpenIddictScopeDescriptor
            {
                Name = "daberia-api",
                DisplayName = "DABERIA API",
                Resources = { "daberia-api" }
            }, cancellationToken);
        }

        await SeedNativeClientAsync(
            applications,
            "daberia-android",
            "DABERIA Android",
            cancellationToken);
        await SeedNativeClientAsync(
            applications,
            "daberia-windows",
            "DABERIA Windows",
            cancellationToken);
    }

    private static async Task SeedNativeClientAsync(
        IOpenIddictApplicationManager manager,
        string clientId,
        string displayName,
        CancellationToken cancellationToken)
    {
        var existing = await manager.FindByClientIdAsync(clientId, cancellationToken);

        var descriptor = new OpenIddictApplicationDescriptor
        {
            ApplicationType = ApplicationTypes.Native,
            ClientId = clientId,
            ClientType = ClientTypes.Public,
            ConsentType = ConsentTypes.Implicit,
            DisplayName = displayName
        };
        descriptor.RedirectUris.Add(clientId == "daberia-android"
            ? new Uri("daberia://oauth2redirect")
            : new Uri("http://127.0.0.1/oauth2redirect"));
        descriptor.PostLogoutRedirectUris.Add(clientId == "daberia-android"
            ? new Uri("daberia://oauth2logout")
            : new Uri("http://127.0.0.1/oauth2logout"));
        descriptor.Permissions.Add(Permissions.Endpoints.Authorization);
        descriptor.Permissions.Add(Permissions.Endpoints.EndSession);
        descriptor.Permissions.Add(Permissions.Endpoints.Token);
        descriptor.Permissions.Add(Permissions.Endpoints.Revocation);
        descriptor.Permissions.Add(Permissions.GrantTypes.AuthorizationCode);
        descriptor.Permissions.Add(Permissions.GrantTypes.RefreshToken);
        descriptor.Permissions.Add(Permissions.ResponseTypes.Code);
        descriptor.Permissions.Add(Permissions.Scopes.Email);
        descriptor.Permissions.Add(Permissions.Scopes.Profile);
        descriptor.Permissions.Add(Permissions.Prefixes.Scope + "daberia-api");
        descriptor.Permissions.Add(Permissions.Prefixes.Scope + Scopes.OfflineAccess);
        descriptor.Requirements.Add(Requirements.Features.ProofKeyForCodeExchange);

        if (existing is null)
            await manager.CreateAsync(descriptor, cancellationToken);
        else
            await manager.UpdateAsync(existing, descriptor, cancellationToken);
    }
}
