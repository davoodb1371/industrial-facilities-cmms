CREATE TABLE IF NOT EXISTS "FailureEvents"
(
    "Id" UUID NOT NULL PRIMARY KEY,
    "TenantId" UUID NOT NULL,
    "SiteId" UUID NOT NULL,
    "AssetId" UUID NOT NULL,
    "WorkOrderId" UUID NULL,
    "FailureModeCode" VARCHAR(40) NOT NULL,
    "CauseCode" VARCHAR(40) NOT NULL,
    "ConsequenceCode" VARCHAR(40) NOT NULL,
    "ActionTaken" VARCHAR(2000) NOT NULL,
    "DowntimeCategory" VARCHAR(32) NOT NULL,
    "StartedAtUtc" TIMESTAMPTZ NOT NULL,
    "EndedAtUtc" TIMESTAMPTZ NULL,
    "DowntimeMinutes" INTEGER NOT NULL CHECK ("DowntimeMinutes" >= 0),
    "OperatingHoursAtFailure" NUMERIC(18, 3) NULL
        CHECK ("OperatingHoursAtFailure" IS NULL OR "OperatingHoursAtFailure" >= 0),
    "ReportedByUserId" UUID NOT NULL,
    "RecordedAtUtc" TIMESTAMPTZ NOT NULL,
    "Version" INTEGER NOT NULL DEFAULT 1,
    CONSTRAINT "FK_FailureEvents_Assets"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId")
        ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS "IX_FailureEvents_Tenant_Asset_StartedAt"
    ON "FailureEvents" ("TenantId", "AssetId", "StartedAtUtc" DESC);

CREATE INDEX IF NOT EXISTS "IX_FailureEvents_Tenant_WorkOrder"
    ON "FailureEvents" ("TenantId", "WorkOrderId")
    WHERE "WorkOrderId" IS NOT NULL;
