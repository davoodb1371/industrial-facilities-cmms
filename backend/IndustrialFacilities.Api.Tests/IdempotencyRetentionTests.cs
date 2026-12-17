using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Infrastructure;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class IdempotencyRetentionTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private readonly ApiFactory _factory;

    public IdempotencyRetentionTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Cleanup_deletes_only_expired_idempotency_receipts()
    {
        var now = DateTimeOffset.UtcNow;
        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        db.IdempotencyRecords.AddRange(
            new IdempotencyRecord
            {
                Id = Guid.NewGuid(),
                TenantId = ApiFactory.TenantA,
                UserId = ApiFactory.TestUser,
                Key = "expired-test-" + Guid.NewGuid().ToString("N"),
                RequestHash = new string('A', 64),
                ResponseStatusCode = 201,
                CreatedAtUtc = now.AddDays(-31),
                ExpiresAtUtc = now.AddSeconds(-1)
            },
            new IdempotencyRecord
            {
                Id = Guid.NewGuid(),
                TenantId = ApiFactory.TenantA,
                UserId = ApiFactory.TestUser,
                Key = "valid-test-" + Guid.NewGuid().ToString("N"),
                RequestHash = new string('B', 64),
                ResponseStatusCode = 201,
                CreatedAtUtc = now,
                ExpiresAtUtc = now.AddDays(29)
            });
        await db.SaveChangesAsync();

        var deleted = await IdempotencyRecordCleanupService.CleanupExpiredRecordsAsync(db, now);

        Assert.Equal(1, deleted);
        var remaining = await db.IdempotencyRecords.ToListAsync();
        var receipt = Assert.Single(remaining);
        Assert.StartsWith("valid-test-", receipt.Key, StringComparison.Ordinal);
    }
}
