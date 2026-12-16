ALTER TABLE "TenantMemberships"
    ADD COLUMN "DisplayName" varchar(160),
    ADD COLUMN "Email" varchar(254);

CREATE UNIQUE INDEX "IX_TenantMemberships_TenantId_Email_Active"
    ON "TenantMemberships" ("TenantId", LOWER("Email"))
    WHERE "Email" IS NOT NULL AND "IsActive" = TRUE;
