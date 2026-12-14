# Backend API — .NET 10

This directory contains the independent ASP.NET Core API proof of concept.

## Current endpoints

- `GET /health/live` — confirms the API process is responding. It does not claim that a database or external dependency is ready.
- `GET /api/v1/info` — identifies the product and current proof-of-concept version.

## Build and test

From the repository root:

```powershell
dotnet restore backend/IndustrialFacilities.Api.Tests/IndustrialFacilities.Api.Tests.csproj
dotnet build backend/IndustrialFacilities.Api/IndustrialFacilities.Api.csproj --no-restore
dotnet test backend/IndustrialFacilities.Api.Tests/IndustrialFacilities.Api.Tests.csproj
```

The current API has no database, identity provider, business modules, or production hosting configuration. These will be introduced through the roadmap with migrations, authorization, security tests, and documented acceptance criteria.
