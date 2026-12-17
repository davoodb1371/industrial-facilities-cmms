CREATE TABLE "TenantInvitations" (
    "Id" uuid NOT NULL PRIMARY KEY,
    "TenantId" uuid NOT NULL,
    "Email" character varying(254) NOT NULL,
    "NormalizedEmail" character varying(254) NOT NULL,
    "DisplayName" character varying(160) NOT NULL,
    "TokenHash" character varying(64) NOT NULL,
    "RoleCodesJson" jsonb NOT NULL,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    "ExpiresAtUtc" timestamp with time zone NOT NULL,
    "AcceptedAtUtc" timestamp with time zone,
    "RevokedAtUtc" timestamp with time zone,
    CONSTRAINT "FK_TenantInvitations_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_TenantInvitations_TokenHash"
    ON "TenantInvitations" ("TokenHash");

CREATE UNIQUE INDEX "IX_TenantInvitations_TenantId_NormalizedEmail_Pending"
    ON "TenantInvitations" ("TenantId", "NormalizedEmail")
    WHERE "AcceptedAtUtc" IS NULL AND "RevokedAtUtc" IS NULL;

CREATE INDEX "IX_TenantInvitations_TenantId_ExpiresAtUtc_AcceptedAtUtc"
    ON "TenantInvitations" ("TenantId", "ExpiresAtUtc", "AcceptedAtUtc");
