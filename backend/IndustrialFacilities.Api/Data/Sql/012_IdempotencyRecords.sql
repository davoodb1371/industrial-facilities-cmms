CREATE TABLE "IdempotencyRecords" (
    "Id" uuid NOT NULL PRIMARY KEY,
    "TenantId" uuid NOT NULL REFERENCES "Tenants" ("Id") ON DELETE RESTRICT,
    "UserId" uuid NOT NULL,
    "Key" varchar(128) NOT NULL,
    "RequestHash" char(64) NOT NULL,
    "ResponseStatusCode" integer NOT NULL,
    "ResponseContentType" varchar(256),
    "ResponseLocation" varchar(2048),
    "ResponseBody" bytea,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "ExpiresAtUtc" timestamp with time zone NOT NULL
);

CREATE UNIQUE INDEX "IX_IdempotencyRecords_TenantId_UserId_Key"
    ON "IdempotencyRecords" ("TenantId", "UserId", "Key");

CREATE INDEX "IX_IdempotencyRecords_ExpiresAtUtc"
    ON "IdempotencyRecords" ("ExpiresAtUtc");
