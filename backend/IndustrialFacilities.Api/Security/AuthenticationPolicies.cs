namespace IndustrialFacilities.Api.Security;

public static class AuthenticationPolicies
{
    public const string AssetRead = "AssetRead";
    public const string AssetWrite = "AssetWrite";
    public const string WorkOrderRead = "WorkOrderRead";
    public const string WorkOrderWrite = "WorkOrderWrite";
    public const string WorkOrderExecute = "WorkOrderExecute";
    public const string FormRead = "FormRead";
    public const string FormManage = "FormManage";
    public const string FormSubmit = "FormSubmit";
    public const string TenantAdminOnly = "TenantAdminOnly";
}
