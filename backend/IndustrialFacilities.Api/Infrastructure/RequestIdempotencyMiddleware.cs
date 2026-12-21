using System.Security.Cryptography;
using System.Text;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Infrastructure;

/// <summary>
/// Provides tenant- and user-scoped idempotency for JSON mutation requests.
/// The business operation and its replay record share one database transaction.
/// </summary>
public sealed class RequestIdempotencyMiddleware(RequestDelegate next)
{
    private const int MaximumRequestBytes = 1024 * 1024;
    private const int MaximumResponseBytes = 1024 * 1024;
    private static readonly TimeSpan Retention = TimeSpan.FromDays(30);

    public async Task InvokeAsync(
        HttpContext context,
        FacilitiesDbContext db,
        RequestActor actor,
        ILogger<RequestIdempotencyMiddleware> logger)
    {
        if (!IsMutation(context.Request.Method) ||
            !IsSupportedPath(context.Request.Path) ||
            !context.Request.Headers.TryGetValue("Idempotency-Key", out var headerValues))
        {
            await next(context);
            return;
        }

        if (headerValues.Count != 1)
        {
            await WriteProblemAsync(context, StatusCodes.Status400BadRequest,
                "Invalid Idempotency-Key", "Exactly one Idempotency-Key header is required.");
            return;
        }

        var key = headerValues[0]?.Trim() ?? string.Empty;
        if (!IsValidKey(key))
        {
            await WriteProblemAsync(context, StatusCodes.Status400BadRequest,
                "Invalid Idempotency-Key", "The key must contain 1-128 ASCII letters, digits, dot, underscore, colon or hyphen.");
            return;
        }

        byte[] requestBody;
        try
        {
            context.Request.EnableBuffering();
            if (context.Request.ContentLength is > MaximumRequestBytes)
            {
                context.Request.Body.Position = 0;
                await WriteProblemAsync(context, StatusCodes.Status413PayloadTooLarge,
                    "Request too large", "Idempotent JSON requests are limited to 1 MiB.");
                return;
            }

            await using var body = new MemoryStream();
            var chunk = new byte[64 * 1024];
            while (true)
            {
                var bytesRead = await context.Request.Body.ReadAsync(
                    chunk.AsMemory(0, chunk.Length), context.RequestAborted);
                if (bytesRead == 0) break;
                if (body.Length + bytesRead > MaximumRequestBytes)
                {
                    context.Request.Body.Position = 0;
                    await WriteProblemAsync(context, StatusCodes.Status413PayloadTooLarge,
                        "Request too large", "Idempotent JSON requests are limited to 1 MiB.");
                    return;
                }

                await body.WriteAsync(chunk.AsMemory(0, bytesRead), context.RequestAborted);
            }

            requestBody = body.ToArray();
            context.Request.Body.Position = 0;
        }
        catch (IOException)
        {
            await WriteProblemAsync(context, StatusCodes.Status400BadRequest,
                "Invalid request body", "The request body could not be buffered.");
            return;
        }

        if (requestBody.Length > 0 && !IsJsonContentType(context.Request.ContentType))
        {
            await WriteProblemAsync(context, StatusCodes.Status415UnsupportedMediaType,
                "Unsupported content type", "Idempotent mutation requests must use JSON.");
            return;
        }

        Guid tenantId;
        Guid userId;
        try
        {
            tenantId = actor.TenantId;
            userId = actor.UserId;
        }
        catch (InvalidOperationException)
        {
            await WriteProblemAsync(context, StatusCodes.Status401Unauthorized,
                "Invalid request identity", "A valid tenant and user identity are required.");
            return;
        }

        var requestHash = ComputeRequestHash(context.Request.Method, context.Request.Path,
            context.Request.QueryString, requestBody);

        var existing = await db.IdempotencyRecords.AsNoTracking().SingleOrDefaultAsync(
            x => x.TenantId == tenantId && x.UserId == userId && x.Key == key,
            context.RequestAborted);

        if (existing is not null && existing.ExpiresAtUtc > DateTimeOffset.UtcNow)
        {
            await ReplayOrRejectAsync(context, existing, requestHash);
            return;
        }

        if (existing is not null)
        {
            var expired = await db.IdempotencyRecords.SingleAsync(
                x => x.Id == existing.Id, context.RequestAborted);
            db.IdempotencyRecords.Remove(expired);
            await db.SaveChangesAsync(context.RequestAborted);
        }

        await using var transaction = await db.Database.BeginTransactionAsync(context.RequestAborted);
        var record = new IdempotencyRecord
        {
            Id = Guid.NewGuid(),
            TenantId = tenantId,
            UserId = userId,
            Key = key,
            RequestHash = requestHash,
            ResponseStatusCode = 0,
            CreatedAtUtc = DateTimeOffset.UtcNow,
            ExpiresAtUtc = DateTimeOffset.UtcNow.Add(Retention)
        };
        db.IdempotencyRecords.Add(record);

        try
        {
            await db.SaveChangesAsync(context.RequestAborted);
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync(context.RequestAborted);
            db.ChangeTracker.Clear();

            var concurrentRecord = await db.IdempotencyRecords.AsNoTracking().SingleOrDefaultAsync(
                x => x.TenantId == tenantId && x.UserId == userId && x.Key == key,
                context.RequestAborted);
            if (concurrentRecord is null)
                throw;

            await ReplayOrRejectAsync(context, concurrentRecord, requestHash);
            return;
        }

        var originalBody = context.Response.Body;
        await using var responseBuffer = new MemoryStream();
        context.Response.Body = responseBuffer;
        try
        {
            await next(context);

            if (context.Response.StatusCode >= 500)
            {
                await transaction.RollbackAsync(context.RequestAborted);
                responseBuffer.Position = 0;
                await responseBuffer.CopyToAsync(originalBody, context.RequestAborted);
                return;
            }

            if (responseBuffer.Length > MaximumResponseBytes)
            {
                await transaction.RollbackAsync(context.RequestAborted);
                context.Response.StatusCode = StatusCodes.Status500InternalServerError;
                context.Response.Headers.Remove("Content-Length");
                context.Response.ContentType = "application/problem+json";
                responseBuffer.SetLength(0);
                await responseBuffer.WriteAsync(
                    Encoding.UTF8.GetBytes("{\"title\":\"Idempotent response exceeded the 1 MiB limit.\"}"),
                    context.RequestAborted);
                responseBuffer.Position = 0;
                await responseBuffer.CopyToAsync(originalBody, context.RequestAborted);
                return;
            }

            record.ResponseStatusCode = context.Response.StatusCode;
            record.ResponseContentType = context.Response.ContentType;
            record.ResponseLocation = context.Response.Headers.Location.ToString();
            record.ResponseBody = responseBuffer.ToArray();
            await db.SaveChangesAsync(context.RequestAborted);
            await transaction.CommitAsync(context.RequestAborted);

            responseBuffer.Position = 0;
            await responseBuffer.CopyToAsync(originalBody, context.RequestAborted);
        }
        catch
        {
            await transaction.RollbackAsync(CancellationToken.None);
            throw;
        }
        finally
        {
            context.Response.Body = originalBody;
        }
    }

    private static async Task ReplayOrRejectAsync(
        HttpContext context,
        IdempotencyRecord record,
        string requestHash)
    {
        if (!CryptographicOperations.FixedTimeEquals(
            Convert.FromHexString(record.RequestHash),
            Convert.FromHexString(requestHash)))
        {
            await WriteProblemAsync(context, StatusCodes.Status409Conflict,
                "Idempotency key reused", "This Idempotency-Key was already used with a different request.");
            return;
        }

        context.Response.StatusCode = record.ResponseStatusCode;
        if (!string.IsNullOrWhiteSpace(record.ResponseContentType))
            context.Response.ContentType = record.ResponseContentType;
        if (!string.IsNullOrWhiteSpace(record.ResponseLocation))
            context.Response.Headers.Location = record.ResponseLocation;
        context.Response.Headers["Idempotency-Replayed"] = "true";

        if (record.ResponseBody is { Length: > 0 } responseBody)
            await context.Response.Body.WriteAsync(responseBody, context.RequestAborted);
    }

    private static bool IsMutation(string method) =>
        HttpMethods.IsPost(method) || HttpMethods.IsPut(method) ||
        HttpMethods.IsPatch(method) || HttpMethods.IsDelete(method);

    private static bool IsSupportedPath(PathString path) =>
        path.StartsWithSegments("/api/v1/work-orders") ||
        path.Equals(new PathString("/api/v1/forms/submissions"));

    private static bool IsValidKey(string key) =>
        key.Length is > 0 and <= 128 &&
        key.All(character =>
            char.IsAsciiLetterOrDigit(character) ||
            character is '.' or '_' or ':' or '-');

    private static bool IsJsonContentType(string? contentType) =>
        contentType is not null &&
        (contentType.StartsWith("application/json", StringComparison.OrdinalIgnoreCase) ||
         contentType.Contains("+json", StringComparison.OrdinalIgnoreCase));

    private static string ComputeRequestHash(
        string method,
        PathString path,
        QueryString query,
        byte[] body)
    {
        using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        hash.AppendData(Encoding.UTF8.GetBytes(
            method.ToUpperInvariant() + "\n" + path + query + "\n"));
        hash.AppendData(body);
        return Convert.ToHexString(hash.GetHashAndReset());
    }

    private static async Task WriteProblemAsync(
        HttpContext context,
        int statusCode,
        string title,
        string detail)
    {
        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/problem+json";
        await context.Response.WriteAsJsonAsync(new
        {
            type = "about:blank",
            title,
            status = statusCode,
            detail
        }, context.RequestAborted);
    }
}
