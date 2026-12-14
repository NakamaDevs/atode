BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "link" ADD COLUMN "attributesChangedAt" timestamp without time zone;

--
-- ACTION ALTER TABLE (edited by hand, GH-41 spec Decision 5)
-- Serverpod stores a Map<String, dynamic> field with class names, so the
-- jsonb column is not in the model. A constant default adds no table rewrite.
--
ALTER TABLE "link" ADD COLUMN "customAttributes" jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE INDEX "link_custom_attributes_idx" ON "link" USING gin ("customAttributes" jsonb_path_ops);

--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261214205842728-custom-attributes', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261214205842728-custom-attributes', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
