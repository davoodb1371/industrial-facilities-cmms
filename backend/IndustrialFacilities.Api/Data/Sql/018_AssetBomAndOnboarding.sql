CREATE TABLE "AssetBomItems" (
    "Id" uuid NOT NULL PRIMARY KEY,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetId" uuid NOT NULL,
    "ItemCode" varchar(60) NOT NULL,
    "Name" varchar(180) NOT NULL,
    "Manufacturer" varchar(160),
    "ManufacturerPartNumber" varchar(100),
    "Quantity" numeric(18, 6) NOT NULL,
    "Unit" varchar(24) NOT NULL,
    "IsCriticalSpare" boolean NOT NULL DEFAULT FALSE,
    "Notes" varchar(1000),
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "CK_AssetBomItems_Quantity" CHECK ("Quantity" > 0),
    CONSTRAINT "FK_AssetBomItems_Assets_AssetId_TenantId_SiteId"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_AssetBomItems_TenantId_AssetId_ItemCode"
    ON "AssetBomItems" ("TenantId", "AssetId", "ItemCode");

CREATE INDEX "IX_AssetBomItems_TenantId_SiteId_AssetId"
    ON "AssetBomItems" ("TenantId", "SiteId", "AssetId");

CREATE TABLE "TenantOnboardingPolicies" (
    "TenantId" uuid NOT NULL PRIMARY KEY,
    "RequiredStepsJson" jsonb NOT NULL DEFAULT '["welcome"]'::jsonb,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "FK_TenantOnboardingPolicies_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE TABLE "UserOnboardingProgress" (
    "Id" uuid NOT NULL PRIMARY KEY,
    "TenantId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "CompletedStepsJson" jsonb NOT NULL DEFAULT '[]'::jsonb,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "FK_UserOnboardingProgress_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_UserOnboardingProgress_TenantId_UserId"
    ON "UserOnboardingProgress" ("TenantId", "UserId");

CREATE TABLE "AssetFormTemplateLinks" (
    "Id" uuid NOT NULL PRIMARY KEY,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetId" uuid NOT NULL,
    "FormTemplateId" uuid NOT NULL,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "FK_AssetFormTemplateLinks_Assets_AssetId_TenantId_SiteId"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT,
    CONSTRAINT "FK_AssetFormTemplateLinks_ControlledFormTemplates_FormTemplateId_TenantId"
        FOREIGN KEY ("FormTemplateId", "TenantId")
        REFERENCES "ControlledFormTemplates" ("Id", "TenantId") ON DELETE RESTRICT
);
CREATE UNIQUE INDEX "IX_AssetFormTemplateLinks_TenantId_AssetId_FormTemplateId"
    ON "AssetFormTemplateLinks" ("TenantId", "AssetId", "FormTemplateId");
