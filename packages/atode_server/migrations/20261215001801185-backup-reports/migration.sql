BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "backup_report" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "clientId" uuid NOT NULL,
    "accountId" uuid NOT NULL,
    "device" text NOT NULL,
    "at" timestamp without time zone NOT NULL,
    "ok" boolean NOT NULL,
    "linkCount" bigint NOT NULL,
    "error" text,
    "appVersion" text NOT NULL,
    "formatVersion" bigint NOT NULL,
    "name" text,
    "linksSha256" text,
    "receivedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "backup_report_client_idx" ON "backup_report" USING btree ("clientId");
CREATE INDEX "backup_report_account_idx" ON "backup_report" USING btree ("accountId");

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "backup_report"
    ADD CONSTRAINT "backup_report_fk_0"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261215001801185-backup-reports', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261215001801185-backup-reports', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
