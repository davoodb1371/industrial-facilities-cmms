-- Unknown installed quantity remains NULL; it is not zero and not minimum stock.
ALTER TABLE "AssetBomItems" ALTER COLUMN "Quantity" DROP NOT NULL;
ALTER TABLE "AssetBomItems" DROP CONSTRAINT "CK_AssetBomItems_Quantity";
ALTER TABLE "AssetBomItems" ADD CONSTRAINT "CK_AssetBomItems_Quantity"
    CHECK ("Quantity" IS NULL OR "Quantity" > 0);
ALTER TABLE "AssetBomItems"
    ADD COLUMN "UsageLocation" varchar(180),
    ADD COLUMN "Importance" varchar(24) NOT NULL DEFAULT 'ReviewRequired',
    ADD COLUMN "ReplacementIntervalValue" integer,
    ADD COLUMN "ReplacementIntervalUnit" varchar(16),
    ADD COLUMN "ReplacementCondition" varchar(600),
    ADD COLUMN "InventoryItemCode" varchar(80),
    ADD COLUMN "VerificationStatus" varchar(24) NOT NULL DEFAULT 'NeedsReview',
    ADD COLUMN "EvidenceSource" varchar(160);
ALTER TABLE "AssetBomItems" ADD CONSTRAINT "CK_AssetBomItems_ReplacementInterval"
    CHECK ("ReplacementIntervalValue" IS NULL OR "ReplacementIntervalValue" > 0);
