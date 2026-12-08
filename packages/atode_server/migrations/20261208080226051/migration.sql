BEGIN;

--
-- M11 (#7): the generator drops and recreates "link" here, because the new
-- columns are NOT NULL. That would delete every link. Instead, the columns
-- are added, filled from the existing rows, and then made NOT NULL:
-- each clock starts at "savedAt", and "changeSeq" starts at "id", so every
-- M8 cursor (an id) lists the same links after the migration.
--
ALTER TABLE "link"
    ADD COLUMN "readChangedAt" timestamp without time zone,
    ADD COLUMN "archivedChangedAt" timestamp without time zone,
    ADD COLUMN "tagsChangedAt" timestamp without time zone,
    ADD COLUMN "favoriteChangedAt" timestamp without time zone,
    ADD COLUMN "deletedAt" timestamp without time zone,
    ADD COLUMN "changeSeq" bigint;
UPDATE "link" SET
    "readChangedAt" = "savedAt",
    "archivedChangedAt" = "savedAt",
    "tagsChangedAt" = "savedAt",
    "favoriteChangedAt" = "savedAt",
    "changeSeq" = "id";
ALTER TABLE "link"
    ALTER COLUMN "readChangedAt" SET NOT NULL,
    ALTER COLUMN "archivedChangedAt" SET NOT NULL,
    ALTER COLUMN "tagsChangedAt" SET NOT NULL,
    ALTER COLUMN "favoriteChangedAt" SET NOT NULL,
    ALTER COLUMN "changeSeq" SET NOT NULL;
CREATE INDEX "link_account_change_seq_idx" ON "link" USING btree ("accountId", "changeSeq");

--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261208080226051', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261208080226051', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
