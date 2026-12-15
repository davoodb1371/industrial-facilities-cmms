namespace IndustrialFacilities.Api.Security;

public static class TenantRoleCodes
{
    public const string TenantAdmin = "TenantAdmin";
    public const string AssetManager = "AssetManager";
    public const string AssetViewer = "AssetViewer";
    public const string MaintenancePlanner = "MaintenancePlanner";
    public const string Technician = "Technician";

    public static readonly IReadOnlySet<string> All = new HashSet<string>(
        [TenantAdmin, AssetManager, AssetViewer, MaintenancePlanner, Technician],
        StringComparer.Ordinal);
}
