BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "account" ADD COLUMN "maxLinks" bigint;

--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261209154305139', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261209154305139', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
