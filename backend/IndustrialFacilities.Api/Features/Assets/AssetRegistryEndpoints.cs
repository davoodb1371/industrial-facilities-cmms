using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Assets;

public static class AssetRegistryEndpoints
{
    private static readonly JsonSerializerOptions AuditJsonOptions = new(JsonSerializerDefaults.Web);

    public static IEndpointRouteBuilder MapAssetRegistryEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapGet("/api/v1/sites", ListSites).RequireAuthorization("AssetRead");
        endpoints.MapPost("/api/v1/sites", CreateSite).RequireAuthorization("AssetWrite");

        endpoints.MapGet("/api/v1/asset-families", ListAssetFamilies).RequireAuthorization("AssetRead");
        endpoints.MapPost("/api/v1/asset-families", CreateAssetFamily).RequireAuthorization("AssetWrite");

        endpoints.MapGet("/api/v1/asset-types", ListAllAssetTypes)
            .RequireAuthorization("AssetRead");
        endpoints.MapGet("/api/v1/asset-families/{familyId:guid}/types", ListAssetTypes)
            .RequireAuthorization("AssetRead");
        endpoints.MapPost("/api/v1/asset-families/{familyId:guid}/types", CreateAssetType)
            .RequireAuthorization("AssetWrite");

        endpoints.MapGet("/api/v1/sites/{siteId:guid}/locations", ListFunctionalLocations)
            .RequireAuthorization("AssetRead");
        endpoints.MapPost("/api/v1/sites/{siteId:guid}/locations", CreateFunctionalLocation)
            .RequireAuthorization("AssetWrite");

        endpoints.MapGet("/api/v1/assets", ListAssets).RequireAuthorization("AssetRead");
        endpoints.MapPost("/api/v1/assets", CreateAsset).RequireAuthorization("AssetWrite");
        endpoints.MapPost("/api/v1/assets/{assetId:guid}/retire", RetireAsset)
            .RequireAuthorization("AssetWrite");
        endpoints.MapGet("/api/v1/assets/{assetId:guid}", GetAsset).RequireAuthorization("AssetRead");
        endpoints.MapPut("/api/v1/assets/{assetId:guid}", UpdateAsset).RequireAuthorization("AssetWrite");

        return endpoints;
    }

    private static async Task<IResult> ListSites(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var sites = await db.Sites.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.IsActive)
            .OrderBy(x => x.Name)
            .Select(x => new SiteResponse(
                x.Id, x.Code, x.Name, x.Description, x.TimeZoneId, x.IsActive, x.Version))
            .ToListAsync(cancellationToken);

        return Results.Ok(sites);
    }

    private static async Task<IResult> CreateSite(
        CreateSiteRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (!AssetRegistryRules.IsValidCode(request.Code))
        {
            return AssetRegistryRules.Invalid("code", "Code must contain 1 to 40 letters, numbers, underscores or hyphens.");
        }

        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 160)
        {
            return AssetRegistryRules.Invalid("name", "Name is required and must not exceed 160 characters.");
        }

        var code = AssetRegistryRules.NormalizeCode(request.Code);
        if (await db.Sites.AnyAsync(
                x => x.TenantId == actor.TenantId && x.Code == code,
                cancellationToken))
        {
            return AssetRegistryRules.Conflict("duplicate_site_code", "A site with this code already exists.");
        }

        var now = DateTimeOffset.UtcNow;
        var site = new Site
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            Code = code,
            Name = request.Name.Trim(),
            Description = AssetRegistryRules.NormalizeOptional(request.Description),
            TimeZoneId = string.IsNullOrWhiteSpace(request.TimeZoneId)
                ? "Asia/Tehran"
                : request.TimeZoneId.Trim(),
            CreatedAtUtc = now,
            UpdatedAtUtc = now
        };

        db.Sites.Add(site);
        AddAudit(db, actor, httpContext, "Site", site.Id, "Created", new { site.Code, site.Name });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("site_conflict", "The site could not be saved because a conflicting record exists.");
        }

        return Results.Created($"/api/v1/sites/{site.Id}", ToResponse(site));
    }

    private static async Task<IResult> ListAssetFamilies(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var families = await db.AssetFamilies.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.IsActive)
            .OrderBy(x => x.Name)
            .Select(x => new AssetFamilyResponse(
                x.Id, x.Code, x.Name, x.Description, x.IsActive, x.Version))
            .ToListAsync(cancellationToken);

        return Results.Ok(families);
    }

    private static async Task<IResult> CreateAssetFamily(
        CreateAssetFamilyRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (!AssetRegistryRules.IsValidCode(request.Code))
        {
            return AssetRegistryRules.Invalid("code", "Code must contain 1 to 40 letters, numbers, underscores or hyphens.");
        }

        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 160)
        {
            return AssetRegistryRules.Invalid("name", "Name is required and must not exceed 160 characters.");
        }

        if (request.Description?.Length > 1000)
        {
            return AssetRegistryRules.Invalid("description", "Description must not exceed 1000 characters.");
        }

        var code = AssetRegistryRules.NormalizeCode(request.Code);
        if (await db.AssetFamilies.AnyAsync(
                x => x.TenantId == actor.TenantId && x.Code == code,
                cancellationToken))
        {
            return AssetRegistryRules.Conflict("duplicate_family_code", "An asset family with this code already exists.");
        }

        var now = DateTimeOffset.UtcNow;
        var family = new AssetFamily
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            Code = code,
            Name = request.Name.Trim(),
            Description = AssetRegistryRules.NormalizeOptional(request.Description),
            CreatedAtUtc = now,
            UpdatedAtUtc = now,
            CreatedByUserId = actor.UserId,
            UpdatedByUserId = actor.UserId
        };

        db.AssetFamilies.Add(family);
        AddAudit(db, actor, httpContext, "AssetFamily", family.Id, "Created",
            new { family.Code, family.Name, family.Description });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("family_conflict", "The asset family could not be saved because a conflicting record exists.");
        }

        return Results.Created(
            $"/api/v1/asset-families/{family.Id}",
            ToResponse(family));
    }

    private static async Task<IResult> ListAllAssetTypes(
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var types = await (
            from assetType in db.AssetTypes.AsNoTracking()
            join family in db.AssetFamilies.AsNoTracking()
                on new { assetType.AssetFamilyId, assetType.TenantId }
                equals new { AssetFamilyId = family.Id, family.TenantId }
            where assetType.TenantId == actor.TenantId && assetType.IsActive
            orderby assetType.Name
            select new { AssetType = assetType, FamilyCode = family.Code }
        ).ToListAsync(cancellationToken);

        return Results.Ok(types.Select(item =>
            ToResponse(item.AssetType, item.FamilyCode)));
    }

    private static async Task<IResult> ListAssetTypes(
        Guid familyId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var familyExists = await db.AssetFamilies.AnyAsync(
            x => x.Id == familyId && x.TenantId == actor.TenantId,
            cancellationToken);

        if (!familyExists)
        {
            return Results.NotFound();
        }

        var types = await db.AssetTypes.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId &&
                        x.AssetFamilyId == familyId &&
                        x.IsActive)
            .OrderBy(x => x.Name)
            .ToListAsync(cancellationToken);

        return Results.Ok(types.Select(ToResponse));
    }

    private static async Task<IResult> CreateAssetType(
        Guid familyId,
        CreateAssetTypeRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var family = await db.AssetFamilies.SingleOrDefaultAsync(
            x => x.Id == familyId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);

        if (family is null)
        {
            return Results.NotFound();
        }

        if (!AssetRegistryRules.IsValidCode(request.Code))
        {
            return AssetRegistryRules.Invalid("code", "Code must contain 1 to 40 letters, numbers, underscores or hyphens.");
        }

        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 160)
        {
            return AssetRegistryRules.Invalid("name", "Name is required and must not exceed 160 characters.");
        }

        if (request.Description?.Length > 1000)
        {
            return AssetRegistryRules.Invalid("description", "Description must not exceed 1000 characters.");
        }

        var schema = request.SpecificationSchema ??
                     JsonSerializer.SerializeToElement(new { fields = Array.Empty<object>() });

        if (!SpecificationSchemaValidator.TryValidateSchema(schema, out var schemaError))
        {
            return AssetRegistryRules.Invalid("specificationSchema", schemaError!);
        }

        var code = AssetRegistryRules.NormalizeCode(request.Code);
        if (await db.AssetTypes.AnyAsync(
                x => x.TenantId == actor.TenantId &&
                     x.AssetFamilyId == familyId &&
                     x.Code == code,
                cancellationToken))
        {
            return AssetRegistryRules.Conflict("duplicate_asset_type_code", "An equipment type with this code already exists in this family.");
        }

        var assetType = new AssetType
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            AssetFamilyId = familyId,
            Code = code,
            Name = request.Name.Trim(),
            Description = AssetRegistryRules.NormalizeOptional(request.Description),
            SpecificationSchemaJson = schema.GetRawText(),
            CreatedAtUtc = DateTimeOffset.UtcNow,
            CreatedByUserId = actor.UserId
        };

        db.AssetTypes.Add(assetType);
        AddAudit(db, actor, httpContext, "AssetType", assetType.Id, "Created",
            new { assetType.Code, assetType.Name, assetType.AssetFamilyId });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("asset_type_conflict", "The equipment type could not be saved because a conflicting record exists.");
        }

        return Results.Created(
            $"/api/v1/asset-families/{familyId}/types/{assetType.Id}",
            ToResponse(assetType));
    }

    private static async Task<IResult> ListFunctionalLocations(
        Guid siteId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var siteExists = await db.Sites.AnyAsync(
            x => x.Id == siteId && x.TenantId == actor.TenantId,
            cancellationToken);

        if (!siteExists)
        {
            return Results.NotFound();
        }

        var locations = await db.FunctionalLocations.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.SiteId == siteId && x.IsActive)
            .OrderBy(x => x.Code)
            .Select(x => new FunctionalLocationResponse(
                x.Id, x.SiteId, x.ParentLocationId, x.Code, x.Name,
                x.Description, x.IsActive, x.Version))
            .ToListAsync(cancellationToken);

        return Results.Ok(locations);
    }

    private static async Task<IResult> CreateFunctionalLocation(
        Guid siteId,
        CreateFunctionalLocationRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        var siteExists = await db.Sites.AnyAsync(
            x => x.Id == siteId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);

        if (!siteExists)
        {
            return Results.NotFound();
        }

        if (!AssetRegistryRules.IsValidCode(request.Code))
        {
            return AssetRegistryRules.Invalid("code", "Code must contain 1 to 40 letters, numbers, underscores or hyphens.");
        }

        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 160)
        {
            return AssetRegistryRules.Invalid("name", "Name is required and must not exceed 160 characters.");
        }

        if (request.ParentLocationId.HasValue)
        {
            var parentExists = await db.FunctionalLocations.AnyAsync(
                x => x.Id == request.ParentLocationId.Value &&
                     x.TenantId == actor.TenantId &&
                     x.SiteId == siteId &&
                     x.IsActive,
                cancellationToken);

            if (!parentExists)
            {
                return AssetRegistryRules.Invalid("parentLocationId", "Parent location must belong to the same site.");
            }
        }

        var code = AssetRegistryRules.NormalizeCode(request.Code);
        if (await db.FunctionalLocations.AnyAsync(
                x => x.SiteId == siteId && x.Code == code,
                cancellationToken))
        {
            return AssetRegistryRules.Conflict("duplicate_location_code", "A functional location with this code already exists in the site.");
        }

        var location = new FunctionalLocation
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = siteId,
            ParentLocationId = request.ParentLocationId,
            Code = code,
            Name = request.Name.Trim(),
            Description = AssetRegistryRules.NormalizeOptional(request.Description),
            CreatedAtUtc = DateTimeOffset.UtcNow,
            CreatedByUserId = actor.UserId
        };

        db.FunctionalLocations.Add(location);
        AddAudit(db, actor, httpContext, "FunctionalLocation", location.Id, "Created",
            new { location.Code, location.Name, location.SiteId, location.ParentLocationId });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("location_conflict", "The functional location could not be saved because a conflicting record exists.");
        }

        return Results.Created(
            $"/api/v1/sites/{siteId}/locations/{location.Id}",
            ToResponse(location));
    }

    private static async Task<IResult> RetireAsset(
        Guid assetId,
        RetireAssetRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.Reason) || request.Reason.Trim().Length > 1000)
            return AssetRegistryRules.Invalid("reason", "A retirement reason is required and must not exceed 1000 characters.");

        var asset = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);
        if (asset is null) return Results.NotFound();
        if (asset.Status == AssetStatus.Retired) return Results.Ok(ToResponse(asset));
        if (asset.Version != request.ExpectedVersion)
            return AssetRegistryRules.Conflict("version_conflict", "The asset was modified by another user. Reload it before retiring.");

        var now = DateTimeOffset.UtcNow;
        asset.Status = AssetStatus.Retired;
        asset.UpdatedAtUtc = now;
        asset.UpdatedByUserId = actor.UserId;
        asset.Version++;

        var activePlans = await db.PreventiveMaintenancePlans
            .Where(x => x.TenantId == actor.TenantId && x.AssetId == asset.Id && x.IsActive)
            .ToListAsync(cancellationToken);
        foreach (var plan in activePlans)
        {
            plan.IsActive = false;
            plan.UpdatedAtUtc = now;
            plan.UpdatedByUserId = actor.UserId;
            plan.Version++;
        }

        AddAudit(db, actor, httpContext, "Asset", asset.Id, "Retired", new
        {
            asset.Code,
            reason = request.Reason.Trim(),
            disabledMaintenancePlans = activePlans.Count
        });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException)
        {
            return AssetRegistryRules.Conflict("version_conflict", "The asset or one of its plans changed concurrently. Reload and retry.");
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("asset_retirement_conflict", "The asset could not be retired because related data changed.");
        }

        return Results.Ok(ToResponse(asset));
    }

    private static async Task<IResult> ListAssets(
        Guid? siteId,
        Guid? assetTypeId,
        AssetStatus? status,
        string? search,
        int? limit,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var query = db.Assets.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId);

        if (siteId.HasValue)
        {
            query = query.Where(x => x.SiteId == siteId.Value);
        }

        if (assetTypeId.HasValue)
        {
            query = query.Where(x => x.AssetTypeId == assetTypeId.Value);
        }

        if (status.HasValue)
        {
            query = query.Where(x => x.Status == status.Value);
        }

        if (!string.IsNullOrWhiteSpace(search))
        {
            var term = search.Trim();
            query = query.Where(x =>
                x.Code.Contains(term) ||
                x.Name.Contains(term) ||
                (x.TagNumber != null && x.TagNumber.Contains(term)) ||
                (x.SerialNumber != null && x.SerialNumber.Contains(term)));
        }

        var take = Math.Clamp(limit ?? 100, 1, 200);
        var assets = await query
            .OrderBy(x => x.Code)
            .Take(take)
            .ToListAsync(cancellationToken);

        return Results.Ok(assets.Select(ToResponse));
    }

    private static async Task<IResult> GetAsset(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.AsNoTracking().SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);

        return asset is null ? Results.NotFound() : Results.Ok(ToResponse(asset));
    }

    private static async Task<IResult> CreateAsset(
        CreateAssetRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (!AssetRegistryRules.IsValidCode(request.Code))
        {
            return AssetRegistryRules.Invalid("code", "Code must contain 1 to 40 letters, numbers, underscores or hyphens.");
        }

        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 180)
        {
            return AssetRegistryRules.Invalid("name", "Name is required and must not exceed 180 characters.");
        }

        var site = await db.Sites.SingleOrDefaultAsync(
            x => x.Id == request.SiteId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);
        var assetType = await db.AssetTypes.SingleOrDefaultAsync(
            x => x.Id == request.AssetTypeId && x.TenantId == actor.TenantId && x.IsActive,
            cancellationToken);

        if (site is null || assetType is null)
        {
            return Results.NotFound();
        }

        if (request.FunctionalLocationId.HasValue)
        {
            var locationExists = await db.FunctionalLocations.AnyAsync(
                x => x.Id == request.FunctionalLocationId.Value &&
                     x.TenantId == actor.TenantId &&
                     x.SiteId == request.SiteId &&
                     x.IsActive,
                cancellationToken);

            if (!locationExists)
            {
                return AssetRegistryRules.Invalid("functionalLocationId", "Functional location must belong to the selected site.");
            }
        }

        if (request.ParentAssetId.HasValue)
        {
            var parentExists = await db.Assets.AnyAsync(
                x => x.Id == request.ParentAssetId.Value &&
                     x.TenantId == actor.TenantId &&
                     x.SiteId == request.SiteId &&
                     x.Status != AssetStatus.Retired,
                cancellationToken);

            if (!parentExists)
            {
                return AssetRegistryRules.Invalid("parentAssetId", "Parent asset must belong to the selected site.");
            }
        }

        var specifications = request.Specifications ??
                             JsonSerializer.SerializeToElement(new Dictionary<string, object>());
        using var schemaDocument = JsonDocument.Parse(assetType.SpecificationSchemaJson);

        if (!SpecificationSchemaValidator.TryValidateValues(
                schemaDocument.RootElement,
                specifications,
                out var specificationError))
        {
            return AssetRegistryRules.Invalid("specifications", specificationError!);
        }

        var code = AssetRegistryRules.NormalizeCode(request.Code);
        if (await db.Assets.AnyAsync(
                x => x.TenantId == actor.TenantId && x.Code == code,
                cancellationToken))
        {
            return AssetRegistryRules.Conflict("duplicate_asset_code", "An asset with this code already exists in the tenant.");
        }

        var tagNumber = AssetRegistryRules.NormalizeOptional(request.TagNumber);
        if (tagNumber is not null &&
            await db.Assets.AnyAsync(
                x => x.SiteId == request.SiteId && x.TagNumber == tagNumber,
                cancellationToken))
        {
            return AssetRegistryRules.Conflict("duplicate_tag_number", "This tag number is already used at the selected site.");
        }

        var now = DateTimeOffset.UtcNow;
        var asset = new Asset
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            SiteId = request.SiteId,
            AssetTypeId = request.AssetTypeId,
            FunctionalLocationId = request.FunctionalLocationId,
            ParentAssetId = request.ParentAssetId,
            Code = code,
            TagNumber = tagNumber,
            Name = request.Name.Trim(),
            Description = AssetRegistryRules.NormalizeOptional(request.Description),
            Manufacturer = AssetRegistryRules.NormalizeOptional(request.Manufacturer),
            Model = AssetRegistryRules.NormalizeOptional(request.Model),
            SerialNumber = AssetRegistryRules.NormalizeOptional(request.SerialNumber),
            Status = request.Status ?? AssetStatus.InService,
            Criticality = request.Criticality ?? AssetCriticality.Medium,
            CommissionedOn = request.CommissionedOn,
            InstalledOn = request.InstalledOn,
            SpecificationsJson = specifications.GetRawText(),
            CreatedAtUtc = now,
            UpdatedAtUtc = now,
            CreatedByUserId = actor.UserId,
            UpdatedByUserId = actor.UserId
        };

        db.Assets.Add(asset);
        AddAudit(db, actor, httpContext, "Asset", asset.Id, "Created",
            new { asset.Code, asset.TagNumber, asset.Name, asset.SiteId, asset.AssetTypeId });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("asset_conflict", "The asset could not be saved because a conflicting record exists.");
        }

        return Results.Created($"/api/v1/assets/{asset.Id}", ToResponse(asset));
    }

    private static async Task<IResult> UpdateAsset(
        Guid assetId,
        UpdateAssetRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (request.ExpectedVersion < 1)
        {
            return AssetRegistryRules.Invalid("expectedVersion", "Expected version must be a positive integer.");
        }

        if (string.IsNullOrWhiteSpace(request.Name) || request.Name.Trim().Length > 180)
        {
            return AssetRegistryRules.Invalid("name", "Name is required and must not exceed 180 characters.");
        }

        var asset = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId,
            cancellationToken);

        if (asset is null)
        {
            return Results.NotFound();
        }

        if (asset.Version != request.ExpectedVersion)
        {
            return AssetRegistryRules.Conflict("version_conflict", "The asset changed after it was loaded. Reload it before applying this update.");
        }

        if (request.FunctionalLocationId.HasValue)
        {
            var locationExists = await db.FunctionalLocations.AnyAsync(
                x => x.Id == request.FunctionalLocationId.Value &&
                     x.TenantId == actor.TenantId &&
                     x.SiteId == asset.SiteId &&
                     x.IsActive,
                cancellationToken);

            if (!locationExists)
            {
                return AssetRegistryRules.Invalid("functionalLocationId", "Functional location must belong to the asset site.");
            }
        }

        var assetType = await db.AssetTypes.SingleAsync(
            x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId,
            cancellationToken);

        using var schemaDocument = JsonDocument.Parse(assetType.SpecificationSchemaJson);
        if (!SpecificationSchemaValidator.TryValidateValues(
                schemaDocument.RootElement,
                request.Specifications,
                out var specificationError))
        {
            return AssetRegistryRules.Invalid("specifications", specificationError!);
        }

        var previousVersion = asset.Version;
        asset.Name = request.Name.Trim();
        asset.FunctionalLocationId = request.FunctionalLocationId;
        asset.TagNumber = AssetRegistryRules.NormalizeOptional(request.TagNumber);
        asset.Description = AssetRegistryRules.NormalizeOptional(request.Description);
        asset.Manufacturer = AssetRegistryRules.NormalizeOptional(request.Manufacturer);
        asset.Model = AssetRegistryRules.NormalizeOptional(request.Model);
        asset.SerialNumber = AssetRegistryRules.NormalizeOptional(request.SerialNumber);
        asset.Status = request.Status;
        asset.Criticality = request.Criticality;
        asset.SpecificationsJson = request.Specifications.GetRawText();
        asset.UpdatedAtUtc = DateTimeOffset.UtcNow;
        asset.UpdatedByUserId = actor.UserId;
        asset.Version++;

        AddAudit(db, actor, httpContext, "Asset", asset.Id, "Updated",
            new { previousVersion, newVersion = asset.Version, asset.Status, asset.Criticality });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException)
        {
            return AssetRegistryRules.Conflict("version_conflict", "The asset was modified by another user. Reload it before applying this update.");
        }
        catch (DbUpdateException)
        {
            return AssetRegistryRules.Conflict("asset_conflict", "The asset update conflicts with an existing record.");
        }

        return Results.Ok(ToResponse(asset));
    }

    private static void AddAudit(
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        string entityType,
        Guid entityId,
        string action,
        object details)
    {
        db.AuditEvents.Add(new AuditEvent
        {
            Id = Guid.NewGuid(),
            TenantId = actor.TenantId,
            ActorUserId = actor.UserId,
            EntityType = entityType,
            EntityId = entityId,
            Action = action,
            OccurredAtUtc = DateTimeOffset.UtcNow,
            CorrelationId = httpContext.TraceIdentifier,
            DetailsJson = JsonSerializer.Serialize(details, AuditJsonOptions)
        });
    }

    private static SiteResponse ToResponse(Site site) =>
        new(site.Id, site.Code, site.Name, site.Description, site.TimeZoneId, site.IsActive, site.Version);

    private static AssetFamilyResponse ToResponse(AssetFamily family) =>
        new(family.Id, family.Code, family.Name, family.Description, family.IsActive, family.Version);

    private static AssetTypeResponse ToResponse(AssetType assetType) =>
        ToResponse(assetType, null);

    private static AssetTypeResponse ToResponse(AssetType assetType, string? familyCode) =>
        new(assetType.Id, assetType.AssetFamilyId, assetType.Code, assetType.Name,
            assetType.Description, ParseJson(assetType.SpecificationSchemaJson), assetType.IsActive,
            assetType.Version, familyCode);

    private static FunctionalLocationResponse ToResponse(FunctionalLocation location) =>
        new(location.Id, location.SiteId, location.ParentLocationId, location.Code,
            location.Name, location.Description, location.IsActive, location.Version);

    private static AssetResponse ToResponse(Asset asset) =>
        new(asset.Id, asset.SiteId, asset.AssetTypeId, asset.FunctionalLocationId,
            asset.ParentAssetId, asset.Code, asset.TagNumber, asset.Name, asset.Description,
            asset.Manufacturer, asset.Model, asset.SerialNumber, asset.Status, asset.Criticality,
            asset.CommissionedOn, asset.InstalledOn, ParseJson(asset.SpecificationsJson), asset.Version);

    private static JsonElement ParseJson(string value)
    {
        using var document = JsonDocument.Parse(value);
        return document.RootElement.Clone();
    }
}

public sealed record RetireAssetRequest(int ExpectedVersion, string Reason);
