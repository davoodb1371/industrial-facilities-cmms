CREATE TABLE "Tenants" (
    "Id" uuid NOT NULL,
    "Code" varchar(40) NOT NULL,
    "Name" varchar(160) NOT NULL,
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_Tenants" PRIMARY KEY ("Id")
);

CREATE UNIQUE INDEX "IX_Tenants_Code" ON "Tenants" ("Code");

CREATE TABLE "Sites" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "Code" varchar(40) NOT NULL,
    "Name" varchar(160) NOT NULL,
    "Description" varchar(1000),
    "TimeZoneId" varchar(80) NOT NULL,
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_Sites" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_Sites_Id_TenantId" UNIQUE ("Id", "TenantId"),
    CONSTRAINT "FK_Sites_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_Sites_TenantId_Code" ON "Sites" ("TenantId", "Code");

CREATE TABLE "AssetFamilies" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "Code" varchar(40) NOT NULL,
    "Name" varchar(160) NOT NULL,
    "Description" varchar(1000),
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_AssetFamilies" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_AssetFamilies_Id_TenantId" UNIQUE ("Id", "TenantId"),
    CONSTRAINT "FK_AssetFamilies_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_AssetFamilies_TenantId_Code"
    ON "AssetFamilies" ("TenantId", "Code");

CREATE TABLE "AssetTypes" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "AssetFamilyId" uuid NOT NULL,
    "Code" varchar(40) NOT NULL,
    "Name" varchar(160) NOT NULL,
    "Description" varchar(1000),
    "SpecificationSchemaJson" jsonb NOT NULL DEFAULT '{"fields":[]}'::jsonb,
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_AssetTypes" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_AssetTypes_Id_TenantId" UNIQUE ("Id", "TenantId"),
    CONSTRAINT "FK_AssetTypes_AssetFamilies_AssetFamilyId_TenantId"
        FOREIGN KEY ("AssetFamilyId", "TenantId")
        REFERENCES "AssetFamilies" ("Id", "TenantId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_AssetTypes_TenantId_AssetFamilyId_Code"
    ON "AssetTypes" ("TenantId", "AssetFamilyId", "Code");

CREATE TABLE "FunctionalLocations" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "ParentLocationId" uuid,
    "Code" varchar(40) NOT NULL,
    "Name" varchar(160) NOT NULL,
    "Description" varchar(1000),
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_FunctionalLocations" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_FunctionalLocations_Id_TenantId_SiteId"
        UNIQUE ("Id", "TenantId", "SiteId"),
    CONSTRAINT "FK_FunctionalLocations_Sites_SiteId_TenantId"
        FOREIGN KEY ("SiteId", "TenantId")
        REFERENCES "Sites" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_FunctionalLocations_FunctionalLocations_ParentLocationId_TenantId_SiteId"
        FOREIGN KEY ("ParentLocationId", "TenantId", "SiteId")
        REFERENCES "FunctionalLocations" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_FunctionalLocations_SiteId_Code"
    ON "FunctionalLocations" ("SiteId", "Code");

CREATE TABLE "Assets" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetTypeId" uuid NOT NULL,
    "FunctionalLocationId" uuid,
    "ParentAssetId" uuid,
    "Code" varchar(40) NOT NULL,
    "TagNumber" varchar(80),
    "Name" varchar(180) NOT NULL,
    "Description" varchar(2000),
    "Manufacturer" varchar(160),
    "Model" varchar(160),
    "SerialNumber" varchar(120),
    "Status" varchar(32) NOT NULL,
    "Criticality" varchar(32) NOT NULL,
    "CommissionedOn" date,
    "InstalledOn" date,
    "SpecificationsJson" jsonb NOT NULL DEFAULT '{}'::jsonb,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_Assets" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_Assets_Id_TenantId_SiteId" UNIQUE ("Id", "TenantId", "SiteId"),
    CONSTRAINT "CK_Assets_Status"
        CHECK ("Status" IN ('InService', 'Standby', 'UnderMaintenance', 'OutOfService', 'Retired')),
    CONSTRAINT "CK_Assets_Criticality"
        CHECK ("Criticality" IN ('Low', 'Medium', 'High', 'Critical')),
    CONSTRAINT "FK_Assets_Sites_SiteId_TenantId"
        FOREIGN KEY ("SiteId", "TenantId")
        REFERENCES "Sites" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_Assets_AssetTypes_AssetTypeId_TenantId"
        FOREIGN KEY ("AssetTypeId", "TenantId")
        REFERENCES "AssetTypes" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_Assets_FunctionalLocations_FunctionalLocationId_TenantId_SiteId"
        FOREIGN KEY ("FunctionalLocationId", "TenantId", "SiteId")
        REFERENCES "FunctionalLocations" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT,
    CONSTRAINT "FK_Assets_Assets_ParentAssetId_TenantId_SiteId"
        FOREIGN KEY ("ParentAssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_Assets_TenantId_Code" ON "Assets" ("TenantId", "Code");
CREATE UNIQUE INDEX "IX_Assets_SiteId_TagNumber"
    ON "Assets" ("SiteId", "TagNumber")
    WHERE "TagNumber" IS NOT NULL;
CREATE INDEX "IX_Assets_TenantId_SiteId_Status"
    ON "Assets" ("TenantId", "SiteId", "Status");

CREATE TABLE "AuditEvents" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "ActorUserId" uuid NOT NULL,
    "EntityType" varchar(80) NOT NULL,
    "EntityId" uuid NOT NULL,
    "Action" varchar(40) NOT NULL,
    "OccurredAtUtc" timestamp with time zone NOT NULL,
    "CorrelationId" varchar(100),
    "DetailsJson" jsonb NOT NULL DEFAULT '{}'::jsonb,
    CONSTRAINT "PK_AuditEvents" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_AuditEvents_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE INDEX "IX_AuditEvents_TenantId_EntityType_EntityId_OccurredAtUtc"
    ON "AuditEvents" ("TenantId", "EntityType", "EntityId", "OccurredAtUtc");
