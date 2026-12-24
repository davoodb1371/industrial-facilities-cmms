using System.Reflection;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;

namespace IndustrialFacilities.Api.Data;

public sealed class SchemaMigrator(FacilitiesDbContext db)
{
    private static readonly MigrationDefinition[] Migrations =
    [
        new(
            "001_InitialAssetRegistry",
            "IndustrialFacilities.Api.Data.Sql.001_InitialAssetRegistry.sql"),
        new(
            "002_TenantMembershipAccess",
            "IndustrialFacilities.Api.Data.Sql.002_TenantMembershipAccess.sql"),
        new(
            "003_WorkOrders",
            "IndustrialFacilities.Api.Data.Sql.003_WorkOrders.sql"),
        new(
            "004_PreventiveMaintenance",
            "IndustrialFacilities.Api.Data.Sql.004_PreventiveMaintenance.sql"),
        new(
            "005_ControlledForms",
            "IndustrialFacilities.Api.Data.Sql.005_ControlledForms.sql"),
        new(
            "006_OverhaulWorkOrderType",
            "IndustrialFacilities.Api.Data.Sql.006_OverhaulWorkOrderType.sql"),
        new(
            "007_FormSubmissionSchemaSnapshot",
            "IndustrialFacilities.Api.Data.Sql.007_FormSubmissionSchemaSnapshot.sql"),
        new(
            "008_PreventiveMaintenanceFormLinks",
            "IndustrialFacilities.Api.Data.Sql.008_PreventiveMaintenanceFormLinks.sql"),
        new(
            "009_WorkOrderPlanTraceability",
            "IndustrialFacilities.Api.Data.Sql.009_WorkOrderPlanTraceability.sql"),
        new(
            "010_SafeWorkOrderIssueAndRoleManagement",
            "IndustrialFacilities.Api.Data.Sql.010_SafeWorkOrderIssueAndRoleManagement.sql"),
        new(
            "011_TenantMemberContactDetails",
            "IndustrialFacilities.Api.Data.Sql.011_TenantMemberContactDetails.sql"),
        new(
            "012_IdempotencyRecords",
            "IndustrialFacilities.Api.Data.Sql.012_IdempotencyRecords.sql"),
        new(
            "013_AspNetIdentity",
            "IndustrialFacilities.Api.Data.Sql.013_AspNetIdentity.sql"),
        new(
            "014_OpenIddict",
            "IndustrialFacilities.Api.Data.Sql.014_OpenIddict.sql"),
        new(
            "015_AssetMeterReadings",
            "IndustrialFacilities.Api.Data.Sql.015_AssetMeterReadings.sql"),
        new(
            "016_FailureEvents",
            "IndustrialFacilities.Api.Data.Sql.016_FailureEvents.sql"),
        new(
            "017_TenantInvitations",
            "IndustrialFacilities.Api.Data.Sql.017_TenantInvitations.sql"),
        new(
            "018_OnboardingAndAssetBom",
            "IndustrialFacilities.Api.Data.Sql.018_OnboardingAndAssetBom.sql"),
        new(
            "019_TenantUserOnboardingProgress",
            "IndustrialFacilities.Api.Data.Sql.019_TenantUserOnboardingProgress.sql"),
        new(
            "020_EngineeringBomEnrichment",
            "IndustrialFacilities.Api.Data.Sql.020_EngineeringBomEnrichment.sql"),
        new(
            "021_OnboardingWorkspaceContinuation",
            "IndustrialFacilities.Api.Data.Sql.021_OnboardingWorkspaceContinuation.sql")
    ];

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

        foreach (var migration in Migrations)
        {
            await using var checkCommand = connection.CreateCommand();
            checkCommand.Transaction = transaction.GetDbTransaction();
            checkCommand.CommandText = """
                SELECT EXISTS (
                    SELECT 1 FROM "__SchemaMigrations" WHERE "MigrationId" = @migrationId
                );
                """;

            var migrationParameter = checkCommand.CreateParameter();
            migrationParameter.ParameterName = "migrationId";
            migrationParameter.Value = migration.Id;
            checkCommand.Parameters.Add(migrationParameter);

            var alreadyApplied = (bool)(await checkCommand.ExecuteScalarAsync(cancellationToken)
                ?? throw new InvalidOperationException("Could not read schema migration history."));

            if (alreadyApplied)
            {
                continue;
            }

            var sql = await ReadMigrationSqlAsync(migration.ResourceName, cancellationToken);
            await using var migrationCommand = connection.CreateCommand();
            migrationCommand.Transaction = transaction.GetDbTransaction();
            migrationCommand.CommandText = sql;
            await migrationCommand.ExecuteNonQueryAsync(cancellationToken);

            await db.Database.ExecuteSqlInterpolatedAsync(
                $"""INSERT INTO "__SchemaMigrations" ("MigrationId", "AppliedAtUtc") VALUES ({migration.Id}, {DateTimeOffset.UtcNow});""",
                cancellationToken);
        }

        await transaction.CommitAsync(cancellationToken);
    }

    private static async Task<string> ReadMigrationSqlAsync(
        string resourceName,
        CancellationToken cancellationToken)
    {
        await using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName)
            ?? throw new InvalidOperationException($"Embedded migration resource '{resourceName}' was not found.");
        using var reader = new StreamReader(stream);
        return await reader.ReadToEndAsync(cancellationToken);
    }

    private sealed record MigrationDefinition(string Id, string ResourceName);
}
