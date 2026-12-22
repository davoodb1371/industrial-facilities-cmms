# Backend API — .NET 10

The backend is an ASP.NET Core API using PostgreSQL and EF Core. The first operational module is the tenant-scoped asset registry.

## Local development

Start the local PostgreSQL 18 service from the repository root:

    docker compose -f infrastructure/docker-compose.dev.yml up -d

The development-only connection string is:

    Host=127.0.0.1;Port=5432;Database=ifcmms_dev;Username=ifcmms;Password=local_dev_only

Apply the checked-in SQL migration:

    $env:ConnectionStrings__DefaultConnection = "Host=127.0.0.1;Port=5432;Database=ifcmms_dev;Username=ifcmms;Password=local_dev_only"
    dotnet run --project backend/IndustrialFacilities.Api/IndustrialFacilities.Api.csproj -- --migrate

Start the API:

    dotnet run --project backend/IndustrialFacilities.Api/IndustrialFacilities.Api.csproj

The local API exposes GET /health/live for process liveness, GET /health/ready for database connectivity, GET /api/v1/info, and the asset registry routes documented in docs/ASSET_REGISTRY_SPEC_FA.md.

## Authentication

All asset-registry routes require a JWT Bearer token from a trusted issuer. Configure Authentication:Authority and Authentication:Audience. The validated token must contain a GUID sub, a GUID tenant_id, and one or more role claims: TenantAdmin, AssetManager, AssetViewer.

The test authentication handler exists only in the integration-test project and is not registered by the production API. Do not disable authorization or use caller-supplied tenant IDs as a production workaround.

## Build and test

From the repository root:

    dotnet restore backend/IndustrialFacilities.Api.Tests/IndustrialFacilities.Api.Tests.csproj
    dotnet build backend/IndustrialFacilities.Api/IndustrialFacilities.Api.csproj --configuration Release --no-restore
    dotnet test backend/IndustrialFacilities.Api.Tests/IndustrialFacilities.Api.Tests.csproj --configuration Release

Integration tests use a real PostgreSQL service. The first migration is embedded in the API assembly and recorded in __SchemaMigrations. Future schema changes must add a new numbered migration; never rewrite an applied migration.
