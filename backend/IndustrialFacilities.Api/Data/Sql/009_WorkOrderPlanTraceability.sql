ALTER TABLE "WorkOrders"
    ADD COLUMN "PreventiveMaintenancePlanId" uuid NULL;

ALTER TABLE "WorkOrders"
    ADD CONSTRAINT "FK_WorkOrders_PreventiveMaintenancePlans_PlanId_TenantId"
    FOREIGN KEY ("PreventiveMaintenancePlanId", "TenantId")
    REFERENCES "PreventiveMaintenancePlans" ("Id", "TenantId") ON DELETE RESTRICT;

CREATE INDEX "IX_WorkOrders_TenantId_PreventiveMaintenancePlanId"
    ON "WorkOrders" ("TenantId", "PreventiveMaintenancePlanId")
    WHERE "PreventiveMaintenancePlanId" IS NOT NULL;
