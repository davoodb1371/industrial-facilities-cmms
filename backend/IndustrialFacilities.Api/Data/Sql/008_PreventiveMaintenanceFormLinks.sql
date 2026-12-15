ALTER TABLE "PreventiveMaintenancePlans"
    ADD COLUMN "FormTemplateId" uuid NULL;
ALTER TABLE "PreventiveMaintenancePlans"
    ADD CONSTRAINT "FK_PreventiveMaintenancePlans_Forms_FormTemplateId_TenantId"
    FOREIGN KEY ("FormTemplateId", "TenantId")
    REFERENCES "ControlledFormTemplates" ("Id", "TenantId") ON DELETE RESTRICT;
CREATE INDEX "IX_PreventiveMaintenancePlans_TenantId_FormTemplateId"
    ON "PreventiveMaintenancePlans" ("TenantId", "FormTemplateId")
    WHERE "FormTemplateId" IS NOT NULL;

ALTER TABLE "WorkOrders"
    ADD COLUMN "FormTemplateId" uuid NULL;
ALTER TABLE "WorkOrders"
    ADD CONSTRAINT "FK_WorkOrders_Forms_FormTemplateId_TenantId"
    FOREIGN KEY ("FormTemplateId", "TenantId")
    REFERENCES "ControlledFormTemplates" ("Id", "TenantId") ON DELETE RESTRICT;
CREATE INDEX "IX_WorkOrders_TenantId_FormTemplateId"
    ON "WorkOrders" ("TenantId", "FormTemplateId")
    WHERE "FormTemplateId" IS NOT NULL;
