CREATE TABLE "TenantMemberships" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "UserId" uuid NOT NULL,
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid,
    "RevokedAtUtc" timestamp with time zone,
    "Version" integer NOT NULL DEFAULT 1,
    CONSTRAINT "PK_TenantMemberships" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_TenantMemberships_TenantId_UserId" UNIQUE ("TenantId", "UserId"),
    CONSTRAINT "FK_TenantMemberships_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE INDEX "IX_TenantMemberships_UserId_IsActive"
    ON "TenantMemberships" ("UserId", "IsActive");

CREATE TABLE "TenantMembershipRoles" (
    "MembershipId" uuid NOT NULL,
    "RoleCode" varchar(40) NOT NULL,
    "AssignedAtUtc" timestamp with time zone NOT NULL,
    "AssignedByUserId" uuid,
    CONSTRAINT "PK_TenantMembershipRoles" PRIMARY KEY ("MembershipId", "RoleCode"),
    CONSTRAINT "FK_TenantMembershipRoles_TenantMemberships_MembershipId"
        FOREIGN KEY ("MembershipId") REFERENCES "TenantMemberships" ("Id") ON DELETE CASCADE,
    CONSTRAINT "CK_TenantMembershipRoles_RoleCode"
        CHECK ("RoleCode" IN ('TenantAdmin', 'AssetManager', 'AssetViewer'))
);

CREATE INDEX "IX_TenantMembershipRoles_RoleCode"
    ON "TenantMembershipRoles" ("RoleCode");
