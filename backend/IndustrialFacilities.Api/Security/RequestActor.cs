using System.Security.Claims;

namespace IndustrialFacilities.Api.Security;

public sealed class RequestActor(IHttpContextAccessor httpContextAccessor)
{
    private ClaimsPrincipal User =>
        httpContextAccessor.HttpContext?.User
        ?? throw new InvalidOperationException("The current request identity is unavailable.");

    public Guid TenantId => ReadGuidClaim("tenant_id");

    public Guid UserId =>
        Guid.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id)
            ? id
            : ReadGuidClaim("sub");

    private Guid ReadGuidClaim(string claimType)
    {
        var value = User.FindFirstValue(claimType);
        if (!Guid.TryParse(value, out var id))
        {
            throw new InvalidOperationException($"The authenticated identity has no valid {claimType} claim.");
        }

        return id;
    }
}
