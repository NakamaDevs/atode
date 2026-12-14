BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "client" ADD COLUMN "oauthClientId" text;
--
-- ACTION CREATE TABLE
--
CREATE TABLE "oauth_client" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "clientId" text NOT NULL,
    "source" text NOT NULL,
    "name" text NOT NULL,
    "redirectUris" json NOT NULL,
    "fetchedAt" timestamp without time zone,
    "addressHash" text,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "oauth_client_client_id_idx" ON "oauth_client" USING btree ("clientId");


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261215003620486-mcp-clients', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261215003620486-mcp-clients', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
