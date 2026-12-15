ALTER TABLE "FormSubmissions"
    ADD COLUMN "SchemaSnapshotJson" jsonb NOT NULL
    DEFAULT '{"fields":[]}'::jsonb;
