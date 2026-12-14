BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "auth_challenge" ADD COLUMN "clientId" text;

--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261214221021772-ios-passkey-client', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261214221021772-ios-passkey-client', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
