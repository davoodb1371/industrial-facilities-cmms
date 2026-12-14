namespace IndustrialFacilities.Api.Security;

public static class TenantRoleCodes
{
    public const string TenantAdmin = "TenantAdmin";
    public const string AssetManager = "AssetManager";
    public const string AssetViewer = "AssetViewer";

    public static readonly IReadOnlySet<string> All = new HashSet<string>(
        [TenantAdmin, AssetManager, AssetViewer],
        StringComparer.Ordinal);
}
