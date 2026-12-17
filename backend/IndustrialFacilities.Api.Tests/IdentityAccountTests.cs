using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class IdentityAccountTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public IdentityAccountTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Identity_persists_global_accounts_and_hashes_passwords()
    {
        using var scope = _factory.Services.CreateScope();
        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        const string password = "Daberia-Strong-2026!";

        var user = new ApplicationUser
        {
            UserName = "technician.one@factory.example",
            Email = "technician.one@factory.example"
        };

        var created = await userManager.CreateAsync(user, password);

        Assert.True(created.Succeeded, string.Join("; ", created.Errors.Select(error => error.Description)));
        Assert.NotEqual(password, user.PasswordHash);

        var stored = await userManager.FindByIdAsync(user.Id.ToString());
        Assert.NotNull(stored);
        Assert.True(await userManager.CheckPasswordAsync(stored, password));
        Assert.False(await userManager.CheckPasswordAsync(stored, "Wrong-Password-2026!"));
    }

    [Fact]
    public async Task Identity_rejects_weak_passwords_before_persisting_the_account()
    {
        using var scope = _factory.Services.CreateScope();
        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var user = new ApplicationUser
        {
            UserName = "weak.password@factory.example",
            Email = "weak.password@factory.example"
        };

        var created = await userManager.CreateAsync(user, "weak");

        Assert.False(created.Succeeded);
        Assert.Contains(created.Errors, error => error.Code == "PasswordTooShort");
        Assert.Null(await userManager.FindByNameAsync(user.UserName));
    }

    [Fact]
    public async Task Identity_enforces_case_insensitive_unique_email_addresses()
    {
        using var scope = _factory.Services.CreateScope();
        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var first = new ApplicationUser
        {
            UserName = "account.one@factory.example",
            Email = "same.address@factory.example"
        };
        var second = new ApplicationUser
        {
            UserName = "account.two@factory.example",
            Email = "SAME.ADDRESS@FACTORY.EXAMPLE"
        };

        var firstResult = await userManager.CreateAsync(first, "Daberia-Strong-2026!");
        Assert.True(firstResult.Succeeded, string.Join("; ", firstResult.Errors.Select(error => error.Description)));

        var secondResult = await userManager.CreateAsync(second, "Daberia-Strong-2026!");

        Assert.False(secondResult.Succeeded);
        Assert.Contains(secondResult.Errors, error => error.Code == "DuplicateEmail");
        Assert.Null(await userManager.FindByNameAsync(second.UserName));
    }
}
