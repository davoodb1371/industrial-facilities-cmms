using Microsoft.Extensions.DependencyInjection;
using OpenIddict.Abstractions;
using Xunit;
using static OpenIddict.Abstractions.OpenIddictConstants;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class OpenIddictPersistenceTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public OpenIddictPersistenceTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task OpenIddict_persists_public_native_clients_with_pkce_requirement()
    {
        using var scope = _factory.Services.CreateScope();
        var manager = scope.ServiceProvider.GetRequiredService<IOpenIddictApplicationManager>();

        foreach (var clientId in new[] { "daberia-android", "daberia-windows" })
        {
            var descriptor = new OpenIddictApplicationDescriptor
            {
                ApplicationType = ApplicationTypes.Native,
                ClientId = clientId,
                ClientType = ClientTypes.Public,
                ConsentType = ConsentTypes.Explicit,
                DisplayName = clientId == "daberia-android"
                    ? "DABERIA Android"
                    : "DABERIA Windows"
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
            descriptor.Permissions.Add(Permissions.Prefixes.Scope + "daberia-api");
            descriptor.Requirements.Add(Requirements.Features.ProofKeyForCodeExchange);

            await manager.CreateAsync(descriptor);
        }

        foreach (var clientId in new[] { "daberia-android", "daberia-windows" })
        {
            var application = await manager.FindByClientIdAsync(clientId);
            Assert.NotNull(application);
            Assert.Equal(clientId, await manager.GetClientIdAsync(application));
            Assert.Equal(ClientTypes.Public, await manager.GetClientTypeAsync(application));
            Assert.Contains(
                Requirements.Features.ProofKeyForCodeExchange,
                await manager.GetRequirementsAsync(application));
            Assert.Contains(
                Permissions.Endpoints.EndSession,
                await manager.GetPermissionsAsync(application));
            if (clientId == "daberia-windows")
            {
                Assert.True(await manager.ValidateRedirectUriAsync(
                    application,
                    "http://127.0.0.1:43127/oauth2redirect"));
            }
        }
    }

    [Fact]
    public async Task OpenIddict_rejects_duplicate_client_identifiers()
    {
        using var scope = _factory.Services.CreateScope();
        var manager = scope.ServiceProvider.GetRequiredService<IOpenIddictApplicationManager>();
        var descriptor = new OpenIddictApplicationDescriptor
        {
            ClientId = "daberia-duplicate-client",
            ClientType = ClientTypes.Public,
            ConsentType = ConsentTypes.Explicit
        };
        descriptor.RedirectUris.Add(new Uri("daberia://oauth2redirect"));

        await manager.CreateAsync(descriptor);
        await Assert.ThrowsAnyAsync<Exception>(
            async () => await manager.CreateAsync(descriptor));
    }
}
