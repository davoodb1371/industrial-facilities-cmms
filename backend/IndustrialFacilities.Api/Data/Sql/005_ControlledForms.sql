CREATE TABLE "ControlledFormTemplates" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "Code" varchar(40) NOT NULL,
    "Title" varchar(160) NOT NULL,
    "Category" varchar(60) NOT NULL,
    "Description" varchar(1000),
    "Version" integer NOT NULL,
    "SchemaJson" jsonb NOT NULL,
    "IsActive" boolean NOT NULL DEFAULT TRUE,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    "CreatedByUserId" uuid NOT NULL,
    CONSTRAINT "PK_ControlledFormTemplates" PRIMARY KEY ("Id"),
    CONSTRAINT "AK_ControlledFormTemplates_Id_TenantId" UNIQUE ("Id", "TenantId"),
    CONSTRAINT "CK_ControlledFormTemplates_Version" CHECK ("Version" >= 1),
    CONSTRAINT "FK_ControlledFormTemplates_Tenants_TenantId"
        FOREIGN KEY ("TenantId") REFERENCES "Tenants" ("Id") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_ControlledFormTemplates_TenantId_Code_Version"
    ON "ControlledFormTemplates" ("TenantId", "Code", "Version");
CREATE INDEX "IX_ControlledFormTemplates_TenantId_IsActive_Code"
    ON "ControlledFormTemplates" ("TenantId", "IsActive", "Code");

CREATE TABLE "FormSubmissions" (
    "Id" uuid NOT NULL,
    "TenantId" uuid NOT NULL,
    "TemplateId" uuid NOT NULL,
    "TemplateVersion" integer NOT NULL,
    "TemplateCode" varchar(40) NOT NULL,
    "TemplateTitle" varchar(160) NOT NULL,
    "SiteId" uuid NOT NULL,
    "AssetId" uuid,
    "WorkOrderId" uuid,
    "ValuesJson" jsonb NOT NULL,
    "SubmittedAtUtc" timestamp with time zone NOT NULL,
    "SubmittedByUserId" uuid NOT NULL,
    CONSTRAINT "PK_FormSubmissions" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_FormSubmissions_Templates_TemplateId_TenantId"
        FOREIGN KEY ("TemplateId", "TenantId")
        REFERENCES "ControlledFormTemplates" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_FormSubmissions_Sites_SiteId_TenantId"
        FOREIGN KEY ("SiteId", "TenantId")
        REFERENCES "Sites" ("Id", "TenantId") ON DELETE RESTRICT,
    CONSTRAINT "FK_FormSubmissions_Assets_AssetId_TenantId_SiteId"
        FOREIGN KEY ("AssetId", "TenantId", "SiteId")
        REFERENCES "Assets" ("Id", "TenantId", "SiteId") ON DELETE RESTRICT,
    CONSTRAINT "FK_FormSubmissions_WorkOrders_WorkOrderId_TenantId"
        FOREIGN KEY ("WorkOrderId", "TenantId")
        REFERENCES "WorkOrders" ("Id", "TenantId") ON DELETE RESTRICT
);

CREATE INDEX "IX_FormSubmissions_TenantId_SubmittedAtUtc"
    ON "FormSubmissions" ("TenantId", "SubmittedAtUtc");
CREATE INDEX "IX_FormSubmissions_TenantId_SiteId_SubmittedAtUtc"
    ON "FormSubmissions" ("TenantId", "SiteId", "SubmittedAtUtc");
CREATE INDEX "IX_FormSubmissions_TenantId_AssetId_SubmittedAtUtc"
    ON "FormSubmissions" ("TenantId", "AssetId", "SubmittedAtUtc");
CREATE INDEX "IX_FormSubmissions_TemplateId_TenantId"
    ON "FormSubmissions" ("TemplateId", "TenantId");
