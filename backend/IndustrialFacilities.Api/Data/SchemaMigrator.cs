using System.Reflection;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;

namespace IndustrialFacilities.Api.Data;

public sealed class SchemaMigrator(FacilitiesDbContext db)
{
    private const string MigrationId = "001_InitialAssetRegistry";

    public async Task ApplyAsync(CancellationToken cancellationToken = default)
    {
        await db.Database.OpenConnectionAsync(cancellationToken);
        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);

        await db.Database.ExecuteSqlRawAsync(
            """
            CREATE TABLE IF NOT EXISTS "__SchemaMigrations" (
                "MigrationId" varchar(150) NOT NULL PRIMARY KEY,
                "AppliedAtUtc" timestamp with time zone NOT NULL
            );
            """,
            cancellationToken);

        var connection = db.Database.GetDbConnection();
        await using var command = connection.CreateCommand();
        command.Transaction = transaction.GetDbTransaction();
        command.CommandText = """
            SELECT EXISTS (
                SELECT 1 FROM "__SchemaMigrations" WHERE "MigrationId" = @migrationId
            );
            """;

        var migrationParameter = command.CreateParameter();
        migrationParameter.ParameterName = "migrationId";
        migrationParameter.Value = MigrationId;
        command.Parameters.Add(migrationParameter);

        var alreadyApplied = (bool)(await command.ExecuteScalarAsync(cancellationToken)
            ?? throw new InvalidOperationException("Could not read schema migration history."));

        if (alreadyApplied)
        {
            await transaction.CommitAsync(cancellationToken);
            return;
        }

        var sql = await ReadMigrationSqlAsync(cancellationToken);
        await using var migrationCommand = connection.CreateCommand();
        migrationCommand.Transaction = transaction.GetDbTransaction();
        migrationCommand.CommandText = sql;
        await migrationCommand.ExecuteNonQueryAsync(cancellationToken);

        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "__SchemaMigrations" ("MigrationId", "AppliedAtUtc") VALUES ({MigrationId}, {DateTimeOffset.UtcNow});""",
            cancellationToken);

        await transaction.CommitAsync(cancellationToken);
    }

    private static async Task<string> ReadMigrationSqlAsync(CancellationToken cancellationToken)
    {
        const string resourceName =
            "IndustrialFacilities.Api.Data.Sql.001_InitialAssetRegistry.sql";

        await using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName)
            ?? throw new InvalidOperationException($"Embedded migration resource '{resourceName}' was not found.");
        using var reader = new StreamReader(stream);
        return await reader.ReadToEndAsync(cancellationToken);
    }
}
