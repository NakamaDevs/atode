BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "client" ADD COLUMN "seedHash" text;
--
-- ACTION CREATE TABLE
--
CREATE TABLE "device_session" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "clientId" uuid NOT NULL,
    "refreshHash" text NOT NULL,
    "previousRefreshHash" text,
    "rotatedAt" timestamp without time zone,
    "accessHash" text NOT NULL,
    "accessIssuedAt" timestamp without time zone NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "lastUsedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "device_session_client_idx" ON "device_session" USING btree ("clientId");
CREATE UNIQUE INDEX "device_session_access_idx" ON "device_session" USING btree ("accessHash");

--
-- ACTION ALTER TABLE
--
ALTER TABLE "web_session" DROP COLUMN "expiresAt";
ALTER TABLE "web_session" ADD COLUMN "lastUsedAt" timestamp without time zone;
--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "device_session"
    ADD CONSTRAINT "device_session_fk_0"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261210072226948', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261210072226948', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
