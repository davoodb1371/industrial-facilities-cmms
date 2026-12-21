CREATE TABLE IF NOT EXISTS "AssetMeterReadings"
(
    "Id" UUID NOT NULL PRIMARY KEY,
    "TenantId" UUID NOT NULL,
    "SiteId" UUID NOT NULL,
    "AssetId" UUID NOT NULL,
    "MeterCode" VARCHAR(40) NOT NULL,
    "UnitCode" VARCHAR(24) NOT NULL,
    "Value" NUMERIC(24, 6) NOT NULL CHECK ("Value" >= 0),
    "ReadingAtUtc" TIMESTAMPTZ NOT NULL,
    "RecordedAtUtc" TIMESTAMPTZ NOT NULL,
    "RecordedByUserId" UUID NOT NULL,
    "SourceCode" VARCHAR(40) NULL,
    "CounterResetReason" VARCHAR(500) NULL,
    "Version" INTEGER NOT NULL DEFAULT 1,
    CONSTRAINT "FK_AssetMeterReadings_Assets"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId")
        ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS "IX_AssetMeterReadings_Tenant_Asset_Meter_ReadingAt"
    ON "AssetMeterReadings" ("TenantId", "AssetId", "MeterCode", "ReadingAtUtc" DESC);
