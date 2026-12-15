BEGIN;

--
-- ACTION ALTER TABLE
--
CREATE INDEX "link_account_archived_at_idx" ON "link" USING btree ("accountId", "archivedAt", "id");

--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261215074340835-link-archived-at-index', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261215074340835-link-archived-at-index', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
