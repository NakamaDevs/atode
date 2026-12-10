BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "account" ADD COLUMN "userHandle" text;
ALTER TABLE "account" ADD COLUMN "displayName" text;
CREATE UNIQUE INDEX "account_user_handle_idx" ON "account" USING btree ("userHandle");
--
-- ACTION CREATE TABLE
--
CREATE TABLE "auth_challenge" (
    "id" bigserial PRIMARY KEY,
    "challengeHash" text NOT NULL,
    "purpose" text NOT NULL,
    "grant" text,
    "grantHash" text,
    "accountId" uuid,
    "userHandle" text,
    "displayName" text,
    "requestId" uuid,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "auth_challenge_hash_idx" ON "auth_challenge" USING btree ("challengeHash");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "authorization_request" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "cookieHash" text NOT NULL,
    "clientKind" text NOT NULL,
    "redirectUri" text NOT NULL,
    "state" text NOT NULL,
    "codeChallenge" text NOT NULL,
    "label" text NOT NULL,
    "installationId" text,
    "accountId" uuid,
    "method" text,
    "formHash" text,
    "codeHash" text,
    "codeIssuedAt" timestamp without time zone,
    "closedAt" timestamp without time zone,
    "issuedClientId" uuid,
    "addressHash" text,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "authorization_request_cookie_idx" ON "authorization_request" USING btree ("cookieHash");
CREATE INDEX "authorization_request_code_idx" ON "authorization_request" USING btree ("codeHash");

--
-- ACTION ALTER TABLE
--
ALTER TABLE "client" ADD COLUMN "kind" text;
ALTER TABLE "client" ADD COLUMN "installationId" text;
ALTER TABLE "client" ADD COLUMN "method" text;
--
-- ACTION CREATE TABLE
--
CREATE TABLE "invite" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "codeHash" text NOT NULL,
    "note" text NOT NULL,
    "accountId" uuid,
    "createdBy" uuid,
    "createdAt" timestamp without time zone NOT NULL,
    "expiresAt" timestamp without time zone NOT NULL,
    "usedAt" timestamp without time zone,
    "canceledAt" timestamp without time zone
);

-- Indexes
CREATE UNIQUE INDEX "invite_code_idx" ON "invite" USING btree ("codeHash");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "passkey" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "accountId" uuid NOT NULL,
    "credentialId" text NOT NULL,
    "publicKey" text NOT NULL,
    "algorithm" bigint NOT NULL,
    "signCount" bigint NOT NULL,
    "backupEligible" boolean NOT NULL,
    "backupState" boolean NOT NULL,
    "label" text NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "lastUsedAt" timestamp without time zone
);

-- Indexes
CREATE UNIQUE INDEX "passkey_credential_idx" ON "passkey" USING btree ("credentialId");
CREATE INDEX "passkey_account_idx" ON "passkey" USING btree ("accountId");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "recovery_code" (
    "id" bigserial PRIMARY KEY,
    "accountId" uuid NOT NULL,
    "codeHash" text NOT NULL,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "recovery_code_account_idx" ON "recovery_code" USING btree ("accountId");
CREATE UNIQUE INDEX "recovery_code_hash_idx" ON "recovery_code" USING btree ("codeHash");

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "passkey"
    ADD CONSTRAINT "passkey_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "recovery_code"
    ADD CONSTRAINT "recovery_code_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261210202508733', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261210202508733', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
