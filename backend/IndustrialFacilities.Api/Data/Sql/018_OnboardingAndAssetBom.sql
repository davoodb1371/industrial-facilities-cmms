CREATE TABLE "TenantOnboardingSettings" (
    "TenantId" uuid NOT NULL PRIMARY KEY,
    "RequiredStepsJson" jsonb NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "FK_TenantOnboardingSettings_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE TABLE "AssetBillOfMaterialItems" (
    "Id" uuid NOT NULL PRIMARY KEY,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetId" uuid NOT NULL,
    "ParentItemId" uuid,
    "LinkedAssetId" uuid,
    "ReferenceSourceCode" character varying(100),
    "PartNumber" character varying(80) NOT NULL,
    "Name" character varying(180) NOT NULL,
    "Description" character varying(1000),
    "Quantity" numeric(18,6) NOT NULL,
    "Unit" character varying(24) NOT NULL,
    "Manufacturer" character varying(160),
    "Model" character varying(120),
    "Revision" character varying(80),
    "ReferenceDocument" character varying(200),
    "IsCritical" boolean NOT NULL DEFAULT FALSE,
    "IsConsumable" boolean NOT NULL DEFAULT FALSE,
    "SortOrder" integer NOT NULL DEFAULT 0,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "FK_AssetBillOfMaterialItems_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT,
    CONSTRAINT "FK_AssetBillOfMaterialItems_Assets_AssetId_TenantId_SiteId"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT,
    CONSTRAINT "FK_AssetBillOfMaterialItems_Assets_LinkedAssetId_TenantId_SiteId"
        FOREIGN KEY ("LinkedAssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT,
    CONSTRAINT "FK_AssetBillOfMaterialItems_AssetBillOfMaterialItems_ParentItemId_TenantId_AssetId"
        FOREIGN KEY ("ParentItemId", "TenantId", "AssetId")
        REFERENCES "AssetBillOfMaterialItems" ("Id", "TenantId", "AssetId") ON DELETE RESTRICT,
    CONSTRAINT "CK_AssetBillOfMaterialItems_Quantity" CHECK ("Quantity" > 0),
    CONSTRAINT "CK_AssetBillOfMaterialItems_SortOrder" CHECK ("SortOrder" >= 0),
    CONSTRAINT "CK_AssetBillOfMaterialItems_PartNumber" CHECK (length(trim("PartNumber")) > 0),
    CONSTRAINT "CK_AssetBillOfMaterialItems_Name" CHECK (length(trim("Name")) > 0)
);

CREATE UNIQUE INDEX "IX_AssetBillOfMaterialItems_Id_TenantId_AssetId"
    ON "AssetBillOfMaterialItems" ("Id", "TenantId", "AssetId");
CREATE UNIQUE INDEX "IX_AssetBillOfMaterialItems_TenantId_AssetId_ReferenceSourceCode"
    ON "AssetBillOfMaterialItems" ("TenantId", "AssetId", "ReferenceSourceCode")
    WHERE "ReferenceSourceCode" IS NOT NULL;
CREATE INDEX "IX_AssetBillOfMaterialItems_TenantId_AssetId_SortOrder"
    ON "AssetBillOfMaterialItems" ("TenantId", "AssetId", "SortOrder");
CREATE INDEX "IX_AssetBillOfMaterialItems_TenantId_PartNumber"
    ON "AssetBillOfMaterialItems" ("TenantId", "PartNumber");
CREATE INDEX "IX_AssetBillOfMaterialItems_LinkedAssetId_TenantId_SiteId"
    ON "AssetBillOfMaterialItems" ("LinkedAssetId", "TenantId", "SiteId")
    WHERE "LinkedAssetId" IS NOT NULL;
