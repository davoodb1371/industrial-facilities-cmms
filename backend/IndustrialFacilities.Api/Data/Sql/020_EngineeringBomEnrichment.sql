ALTER TABLE "AssetBillOfMaterialItems"
    ALTER COLUMN "Quantity" DROP NOT NULL;

ALTER TABLE "AssetBillOfMaterialItems"
    DROP CONSTRAINT "CK_AssetBillOfMaterialItems_Quantity";

ALTER TABLE "AssetBillOfMaterialItems"
    ADD CONSTRAINT "CK_AssetBillOfMaterialItems_Quantity"
    CHECK ("Quantity" IS NULL OR "Quantity" > 0);

ALTER TABLE "AssetBillOfMaterialItems"
    ADD COLUMN "ManufacturerPartNumber" character varying(100),
    ADD COLUMN "UsageLocation" character varying(240),
    ADD COLUMN "Importance" character varying(40) NOT NULL DEFAULT 'ReviewRequired',
    ADD COLUMN "ReplacementIntervalValue" integer,
    ADD COLUMN "ReplacementIntervalUnit" character varying(24),
    ADD COLUMN "ReplacementCondition" character varying(1000),
    ADD COLUMN "InventoryItemCode" character varying(80),
    ADD COLUMN "VerificationStatus" character varying(40) NOT NULL DEFAULT 'NeedsReview',
    ADD COLUMN "EvidenceSource" character varying(160);
