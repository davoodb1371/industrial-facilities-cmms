-- Keep generated work orders opt-in until a planner explicitly enables a plan.
UPDATE "PreventiveMaintenancePlans"
SET "AutoGenerateWorkOrder" = FALSE,
    "Version" = "Version" + 1,
    "UpdatedAtUtc" = NOW()
WHERE "AutoGenerateWorkOrder" = TRUE;

-- Add the planner and technician roles to the membership role constraint.
ALTER TABLE "TenantMembershipRoles"
    DROP CONSTRAINT IF EXISTS "CK_TenantMembershipRoles_RoleCode";

ALTER TABLE "TenantMembershipRoles"
    ADD CONSTRAINT "CK_TenantMembershipRoles_RoleCode"
    CHECK ("RoleCode" IN ('TenantAdmin', 'AssetManager', 'AssetViewer', 'MaintenancePlanner', 'Technician'));
