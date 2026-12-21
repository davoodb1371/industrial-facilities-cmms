CREATE TABLE "TenantUserOnboardingProgress" (
    "TenantId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "CompletedStepsJson" jsonb NOT NULL,
    "UpdatedAtUtc" timestamp with time zone NOT NULL,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_TenantUserOnboardingProgress" PRIMARY KEY ("TenantId", "UserId"),
    CONSTRAINT "FK_TenantUserOnboardingProgress_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);
