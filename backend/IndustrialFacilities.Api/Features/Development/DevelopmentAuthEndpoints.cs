using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Security.Claims;
using Microsoft.IdentityModel.Tokens;

namespace IndustrialFacilities.Api.Features.Development;

public static class DevelopmentAuthEndpoints
{
    private const string DefaultUserId = "99999999-9999-4999-8999-999999999999";
    private const string DefaultTenantId = "7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001";

    public static IEndpointRouteBuilder MapDevelopmentAuthEndpoints(
        this IEndpointRouteBuilder endpoints,
        IConfiguration configuration,
        IWebHostEnvironment environment)
    {
        if (environment.IsDevelopment() &&
            configuration.GetValue<bool>("Demo:EnableLocalLogin"))
        {
            endpoints.MapPost("/api/v1/dev-auth/login", Login)
                .WithName("DevelopmentDemoLogin");
        }

        return endpoints;
    }

    private static IResult Login(
        DevelopmentLoginRequest request,
        HttpContext httpContext,
        IConfiguration configuration)
    {
        if (httpContext.Connection.RemoteIpAddress is { } remoteAddress &&
            !IPAddress.IsLoopback(remoteAddress))
        {
            return Results.NotFound();
        }

        var expectedUsername = configuration["DevelopmentAuth:Username"];
        var expectedPassword = configuration["DevelopmentAuth:Password"];
        var signingKeyValue = configuration["Authentication:DevelopmentSigningKey"];

        if (string.IsNullOrWhiteSpace(expectedUsername) ||
            string.IsNullOrWhiteSpace(expectedPassword) ||
            string.IsNullOrWhiteSpace(signingKeyValue))
        {
            return Results.Problem(
                title: "Local demo authentication is not configured.",
                statusCode: StatusCodes.Status503ServiceUnavailable);
        }

        if (!FixedTimeEquals(request.Username ?? string.Empty, expectedUsername) ||
            !FixedTimeEquals(request.Password ?? string.Empty, expectedPassword))
        {
            return Results.Unauthorized();
        }

        byte[] keyBytes;
        try
        {
            keyBytes = Convert.FromBase64String(signingKeyValue);
        }
        catch (FormatException)
        {
            return Results.Problem(
                title: "The local demo signing key is invalid.",
                statusCode: StatusCodes.Status503ServiceUnavailable);
        }

        if (keyBytes.Length < 32)
        {
            return Results.Problem(
                title: "The local demo signing key must contain at least 256 bits.",
                statusCode: StatusCodes.Status503ServiceUnavailable);
        }

        var userIdValue = configuration["DevelopmentAuth:UserId"] ?? DefaultUserId;
        var tenantIdValue = configuration["DevelopmentAuth:TenantId"] ?? DefaultTenantId;
        if (!Guid.TryParse(userIdValue, out var userId) ||
            !Guid.TryParse(tenantIdValue, out var tenantId))
        {
            return Results.Problem(
                title: "The local demo identity configuration is invalid.",
                statusCode: StatusCodes.Status503ServiceUnavailable);
        }

        var issuer = configuration["Authentication:DevelopmentIssuer"] ?? "ifcmms-local-demo";
        var audience = configuration["Authentication:DevelopmentAudience"] ?? "ifcmms-local-client";
        var now = DateTime.UtcNow;
        // The local loopback-only demo is used for a full maintenance shift.
        // Keep its access token bounded to one shift; production authentication
        // must use OIDC and rotating refresh tokens instead.
        var expiresAt = now.AddHours(8);
        var signingKey = new SymmetricSecurityKey(keyBytes);
        var credentials = new SigningCredentials(signingKey, SecurityAlgorithms.HmacSha256);
        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, userId.ToString("D")),
            new Claim("tenant_id", tenantId.ToString("D")),
            new Claim(JwtRegisteredClaimNames.Name, expectedUsername),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N"))
        };
        var token = new JwtSecurityToken(
            issuer,
            audience,
            claims,
            now.AddSeconds(-5),
            expiresAt,
            credentials);

        return Results.Ok(new DevelopmentLoginResponse(
            new JwtSecurityTokenHandler().WriteToken(token),
            "Bearer",
            new DateTimeOffset(expiresAt, TimeSpan.Zero),
            expectedUsername));
    }

    private static bool FixedTimeEquals(string actual, string expected)
    {
        var actualBytes = Encoding.UTF8.GetBytes(actual);
        var expectedBytes = Encoding.UTF8.GetBytes(expected);
        return actualBytes.Length == expectedBytes.Length &&
            CryptographicOperations.FixedTimeEquals(actualBytes, expectedBytes);
    }
}

public sealed record DevelopmentLoginRequest(string? Username, string? Password);

public sealed record DevelopmentLoginResponse(
    string AccessToken,
    string TokenType,
    DateTimeOffset ExpiresAtUtc,
    string Username);
