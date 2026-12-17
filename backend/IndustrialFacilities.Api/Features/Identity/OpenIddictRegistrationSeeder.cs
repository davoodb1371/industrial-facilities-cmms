using IndustrialFacilities.Api.Security;
using OpenIddict.Abstractions;
using Microsoft.Extensions.Configuration;
using static OpenIddict.Abstractions.OpenIddictConstants;

namespace IndustrialFacilities.Api.Features.Identity;

/// <summary>
/// Registers only the two first-party public clients. No shared client secret is embedded
/// in Android or Windows packages.
/// </summary>
public sealed class OpenIddictRegistrationSeeder(
    IOpenIddictApplicationManager applications,
    IOpenIddictScopeManager scopes,
    IConfiguration configuration)
{
    public async Task SeedAsync(CancellationToken cancellationToken = default)
    {
        if (!configuration.GetValue<bool>("Identity:Oidc:Enabled"))
            return;

        var audience = configuration["Authentication:Audience"];
        if (string.IsNullOrWhiteSpace(audience))
            throw new InvalidOperationException("Authentication:Audience is required to seed the DABERIA API scope.");

        var scope = await scopes.FindByNameAsync("daberia_api", cancellationToken);
        if (scope is null)
        {
            var descriptor = new OpenIddictScopeDescriptor
            {
                Name = "daberia_api",
                DisplayName = "DABERIA API"
            };
            descriptor.Resources.Add(audience);
            await scopes.CreateAsync(descriptor, cancellationToken);
        }

        await RegisterPublicClientAsync(
            clientId: "daberia-android",
            displayName: "DABERIA Android",
            redirectUri: configuration["Identity:Oidc:AndroidRedirectUri"]
                ?? "com.ifcmms.industrial_facilities_cmms:/oauth2redirect",
            postLogoutRedirectUri: configuration["Identity:Oidc:AndroidPostLogoutRedirectUri"]
                ?? "com.ifcmms.industrial_facilities_cmms:/logout",
            cancellationToken);

        await RegisterPublicClientAsync(
            clientId: "daberia-windows",
            displayName: "DABERIA Windows",
            redirectUri: configuration["Identity:Oidc:WindowsRedirectUri"]
                ?? "http://localhost/callback/oauth2",
            postLogoutRedirectUri: configuration["Identity:Oidc:WindowsPostLogoutRedirectUri"]
                ?? "http://localhost/callback/logout",
            cancellationToken);
    }

    private async Task RegisterPublicClientAsync(
        string clientId,
        string displayName,
        string redirectUri,
        string postLogoutRedirectUri,
        CancellationToken cancellationToken)
    {
        if (!Uri.TryCreate(redirectUri, UriKind.Absolute, out var redirect) ||
            !Uri.TryCreate(postLogoutRedirectUri, UriKind.Absolute, out var postLogout))
        {
            throw new InvalidOperationException($"OIDC redirect URIs for '{clientId}' must be absolute URIs.");
        }

        if (await applications.FindByClientIdAsync(clientId, cancellationToken) is not null)
            return;

        var descriptor = new OpenIddictApplicationDescriptor
        {
            ApplicationType = ApplicationTypes.Native,
            ClientId = clientId,
            ClientType = ClientTypes.Public,
            ConsentType = ConsentTypes.Implicit,
            DisplayName = displayName
        };

        descriptor.RedirectUris.Add(redirect);
        descriptor.PostLogoutRedirectUris.Add(postLogout);
        descriptor.Permissions.Add(Permissions.Endpoints.Authorization);
        descriptor.Permissions.Add(Permissions.Endpoints.Token);
        descriptor.Permissions.Add(Permissions.Endpoints.Revocation);
        descriptor.Permissions.Add(Permissions.Endpoints.EndSession);
        descriptor.Permissions.Add(Permissions.GrantTypes.AuthorizationCode);
        descriptor.Permissions.Add(Permissions.GrantTypes.RefreshToken);
        descriptor.Permissions.Add(Permissions.ResponseTypes.Code);
        descriptor.Permissions.Add(Permissions.Scopes.Email);
        descriptor.Permissions.Add(Permissions.Scopes.Profile);
        descriptor.Permissions.Add(Permissions.Scopes.Roles);
        descriptor.AddScopePermissions(
            Scopes.OfflineAccess,
            "daberia_api");
        descriptor.Requirements.Add(Requirements.Features.ProofKeyForCodeExchange);

        await applications.CreateAsync(descriptor, cancellationToken);
    }
}
