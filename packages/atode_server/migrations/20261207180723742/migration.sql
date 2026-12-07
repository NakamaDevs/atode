BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "account" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "githubUserId" bigint,
    "githubLogin" text,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "account_github_user_id_idx" ON "account" USING btree ("githubUserId");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "api_token" (
    "id" bigserial PRIMARY KEY,
    "tokenHash" text NOT NULL,
    "clientId" uuid NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "lastUsedAt" timestamp without time zone,
    "revokedAt" timestamp without time zone
);

-- Indexes
CREATE UNIQUE INDEX "api_token_hash_idx" ON "api_token" USING btree ("tokenHash");
CREATE INDEX "api_token_client_idx" ON "api_token" USING btree ("clientId");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "client" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "accountId" uuid NOT NULL,
    "label" text NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "revokedAt" timestamp without time zone
);

-- Indexes
CREATE INDEX "client_account_idx" ON "client" USING btree ("accountId");

--
-- ACTION ALTER TABLE (edited by hand, M8-AC16)
--
-- The generator drops and recreates "link", which would lose the M7 links.
-- Instead, the columns are added, every M7 link goes to a placeholder
-- account and its "Migrated client" (fixed UUIDs, see
-- lib/src/accounts/bootstrap.dart), and then the columns become NOT NULL.
-- The server claims the placeholder for the owner at start.
ALTER TABLE "link" ADD COLUMN "accountId" uuid;
ALTER TABLE "link" ADD COLUMN "clientId" uuid;
INSERT INTO "account" ("id", "createdAt")
    SELECT '00000000-0000-4000-8000-000000000001', now()
    WHERE EXISTS (SELECT 1 FROM "link");
INSERT INTO "client" ("id", "accountId", "label", "createdAt")
    SELECT '00000000-0000-4000-8000-000000000002',
        '00000000-0000-4000-8000-000000000001', 'Migrated client', now()
    WHERE EXISTS (SELECT 1 FROM "link");
UPDATE "link" SET
    "accountId" = '00000000-0000-4000-8000-000000000001',
    "clientId" = '00000000-0000-4000-8000-000000000002';
ALTER TABLE "link" ALTER COLUMN "accountId" SET NOT NULL;
ALTER TABLE "link" ALTER COLUMN "clientId" SET NOT NULL;

-- Indexes
DROP INDEX "link_normalized_url_idx";
CREATE UNIQUE INDEX "link_account_normalized_url_idx" ON "link" USING btree ("accountId", "normalizedUrl");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "web_session" (
    "id" bigserial PRIMARY KEY,
    "sessionHash" text NOT NULL,
    "accountId" uuid NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "expiresAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "web_session_hash_idx" ON "web_session" USING btree ("sessionHash");

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "api_token"
    ADD CONSTRAINT "api_token_fk_0"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "client"
    ADD CONSTRAINT "client_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "link"
    ADD CONSTRAINT "link_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE RESTRICT
    ON UPDATE NO ACTION;
ALTER TABLE ONLY "link"
    ADD CONSTRAINT "link_fk_1"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE RESTRICT
    ON UPDATE NO ACTION;

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "web_session"
    ADD CONSTRAINT "web_session_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261207180723742', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261207180723742', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
