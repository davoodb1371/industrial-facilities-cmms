using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class IdentitySchemaTests : IClassFixture<ApiFactory>
{
    private readonly ApiFactory _factory;

    public IdentitySchemaTests(ApiFactory factory) => _factory = factory;

    [Fact]
    public async Task Identity_user_can_be_created_and_loaded_from_the_shared_postgres_database()
    {
        await _factory.ResetDatabaseAsync();

        using var scope = _factory.Services.CreateScope();
        var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var user = new ApplicationUser
        {
            Id = Guid.NewGuid(),
            UserName = "identity-schema-test",
            Email = "identity-schema-test@example.invalid",
            EmailConfirmed = true
        };

        var created = await users.CreateAsync(user, "Daberia-Test-2026!");
        Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(x => x.Description)));

        var loaded = await users.FindByIdAsync(user.Id.ToString("D"));
        Assert.NotNull(loaded);
        Assert.Equal(user.Email, loaded.Email);
        Assert.False(loaded.IsDisabled);
    }
}
