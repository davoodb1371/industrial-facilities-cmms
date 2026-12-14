CREATE TABLE "PreventiveMaintenancePlans" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetId" uuid NOT NULL,
    "Code" varchar(40) NOT NULL,
    "Title" varchar(160) NOT NULL,
    "Description" varchar(2000),
    "Frequency" varchar(16) NOT NULL,
    "IntervalValue" integer NOT NULL,
    "AnchorDayOfMonth" integer NOT NULL,
    "AnchorIsMonthEnd" boolean NOT NULL DEFAULT FALSE,
    "NextDueOn" date NOT NULL,
    "LeadTimeDays" integer NOT NULL DEFAULT 0,
    "AutoGenerateWorkOrder" boolean NOT NULL DEFAULT TRUE,
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "LastGeneratedAtUtc" timestamp with time zone,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedByUserId" uuid NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_PreventiveMaintenancePlans" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_PreventiveMaintenancePlans_Id_TenantId" UNIQUE ("Id", "TenantId"),
    CONSTRAINT "CK_PreventiveMaintenancePlans_Frequency" CHECK ("Frequency" IN ('Days', 'Weeks', 'Months', 'Years')),
    CONSTRAINT "CK_PreventiveMaintenancePlans_Interval" CHECK ("IntervalValue" BETWEEN 1 AND 365),
    CONSTRAINT "CK_PreventiveMaintenancePlans_AnchorDay" CHECK ("AnchorDayOfMonth" BETWEEN 1 AND 31),
    CONSTRAINT "CK_PreventiveMaintenancePlans_LeadTime" CHECK ("LeadTimeDays" BETWEEN 0 AND 365),
    CONSTRAINT "FK_PreventiveMaintenancePlans_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT,
    CONSTRAINT "FK_PreventiveMaintenancePlans_Assets_AssetId_TenantId_SiteId"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_PreventiveMaintenancePlans_TenantId_Code"
    ON "PreventiveMaintenancePlans" ("TenantId", "Code");
CREATE INDEX "IX_PreventiveMaintenancePlans_TenantId_NextDueOn_IsActive"
    ON "PreventiveMaintenancePlans" ("TenantId", "NextDueOn", "IsActive");

CREATE TABLE "PreventiveMaintenanceOccurrences" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "PlanId" uuid NOT NULL,
    "AssetId" uuid NOT NULL,
    "WorkOrderId" uuid NOT NULL,
    "DueOn" date NOT NULL,
    "GeneratedAtUtc" timestamp with time zone NOT NULL,
    "GeneratedByUserId" uuid NOT NULL,
    CONSTRAINT "PK_PreventiveMaintenanceOccurrences" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_PreventiveMaintenanceOccurrences_Plans_PlanId_TenantId"
        FOREIGN KEY ("PlanId", "TenantId")
        REFERENCES "PreventiveMaintenancePlans" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_PreventiveMaintenanceOccurrences_WorkOrders_WorkOrderId_TenantId"
        FOREIGN KEY ("WorkOrderId", "TenantId")
        REFERENCES "WorkOrders" ("Id", "TenantId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_PreventiveMaintenanceOccurrences_PlanId_DueOn"
    ON "PreventiveMaintenanceOccurrences" ("PlanId", "DueOn");
CREATE UNIQUE INDEX "IX_PreventiveMaintenanceOccurrences_WorkOrderId"
    ON "PreventiveMaintenanceOccurrences" ("WorkOrderId");
CREATE INDEX "IX_PreventiveMaintenanceOccurrences_TenantId_DueOn"
    ON "PreventiveMaintenanceOccurrences" ("TenantId", "DueOn");