ALTER TABLE "TenantMembershipRoles"
    DROP CONSTRAINT "CK_TenantMembershipRoles_RoleCode";
ALTER TABLE "TenantMembershipRoles"
    ADD CONSTRAINT "CK_TenantMembershipRoles_RoleCode"
    CHECK ("RoleCode" IN ('TenantAdmin', 'AssetManager', 'AssetViewer', 'MaintenancePlanner', 'Technician'));

CREATE TABLE "WorkOrders" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetId" uuid,
    "WorkOrderNumber" varchar(40) NOT NULL,
    "Title" varchar(180) NOT NULL,
    "Description" varchar(2000),
    "WorkOrderType" varchar(32) NOT NULL,
    "Priority" varchar(32) NOT NULL,
    "Status" varchar(32) NOT NULL,
    "RequestedByUserId" uuid NOT NULL,
    "AssignedToUserId" uuid,
    "RequestedAtUtc" timestamp with time zone NOT NULL,
    "ScheduledStartAtUtc" timestamp with time zone,
    "DueAtUtc" timestamp with time zone,
    "StartedAtUtc" timestamp with time zone,
    "CompletedAtUtc" timestamp with time zone,
    "WorkPerformed" text,
    "ActualDurationMinutes" integer,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_WorkOrders" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_WorkOrders_Id_TenantId" UNIQUE ("Id", "TenantId"),
    CONSTRAINT "CK_WorkOrders_Type" CHECK ("WorkOrderType" IN ('Corrective', 'Preventive', 'Inspection', 'Emergency')),
    CONSTRAINT "CK_WorkOrders_Priority" CHECK ("Priority" IN ('Low', 'Medium', 'High', 'Critical')),
    CONSTRAINT "CK_WorkOrders_Status" CHECK ("Status" IN ('Open', 'Assigned', 'InProgress', 'OnHold', 'Completed', 'Cancelled')),
    CONSTRAINT "CK_WorkOrders_ActualDuration" CHECK ("ActualDurationMinutes" IS NULL OR "ActualDurationMinutes" >= 0),
    CONSTRAINT "FK_WorkOrders_Sites_SiteId_TenantId"
        FOREIGN KEY ("SiteId", "TenantId") REFERENCES "Sites" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_WorkOrders_Assets_AssetId_TenantId_SiteId"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId") REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_WorkOrders_TenantId_WorkOrderNumber"
    ON "WorkOrders" ("TenantId", "WorkOrderNumber");
CREATE INDEX "IX_WorkOrders_TenantId_SiteId_Status_CreatedAtUtc"
    ON "WorkOrders" ("TenantId", "SiteId", "Status", "CreatedAtUtc");
CREATE INDEX "IX_WorkOrders_TenantId_AssignedToUserId_Status_DueAtUtc"
    ON "WorkOrders" ("TenantId", "AssignedToUserId", "Status", "DueAtUtc");

CREATE TABLE "WorkOrderStatusHistory" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "WorkOrderId" uuid NOT NULL,
    "FromStatus" varchar(32),
    "ToStatus" varchar(32) NOT NULL,
    "ChangedAtUtc" timestamp with time zone NOT NULL,
    "ChangedByUserId" uuid NOT NULL,
    "Comment" varchar(1000),
    CONSTRAINT "PK_WorkOrderStatusHistory" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_WorkOrderStatusHistory_WorkOrders_WorkOrderId_TenantId"
        FOREIGN KEY ("WorkOrderId", "TenantId") REFERENCES "WorkOrders" ("Id", "TenantId") ON DELETE CASCADE,
    CONSTRAINT "CK_WorkOrderStatusHistory_FromStatus"
        CHECK ("FromStatus" IS NULL OR "FromStatus" IN ('Open', 'Assigned', 'InProgress', 'OnHold', 'Completed', 'Cancelled')),
    CONSTRAINT "CK_WorkOrderStatusHistory_ToStatus"
        CHECK ("ToStatus" IN ('Open', 'Assigned', 'InProgress', 'OnHold', 'Completed', 'Cancelled'))
);
CREATE INDEX "IX_WorkOrderStatusHistory_TenantId_WorkOrderId_ChangedAtUtc"
    ON "WorkOrderStatusHistory" ("TenantId", "WorkOrderId", "ChangedAtUtc");