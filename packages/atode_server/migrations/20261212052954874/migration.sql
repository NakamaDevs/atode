BEGIN;

--
-- ACTION ALTER TABLE
--
ALTER TABLE "account" ADD COLUMN "email" text;
ALTER TABLE "account" ADD COLUMN "emailVerifiedAt" timestamp without time zone;
CREATE UNIQUE INDEX "account_email_idx" ON "account" USING btree ("email");
--
-- ACTION CREATE TABLE
--
CREATE TABLE "email_send" (
    "id" bigserial PRIMARY KEY,
    "accountId" uuid NOT NULL,
    "kind" text NOT NULL,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE INDEX "email_send_account_idx" ON "email_send" USING btree ("accountId", "createdAt");
CREATE INDEX "email_send_created_idx" ON "email_send" USING btree ("createdAt");

--
-- ACTION CREATE TABLE
--
CREATE TABLE "email_verification" (
    "id" bigserial PRIMARY KEY,
    "accountId" uuid NOT NULL,
    "email" text NOT NULL,
    "codeHash" text NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "expiresAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "email_verification_account_idx" ON "email_verification" USING btree ("accountId");
CREATE UNIQUE INDEX "email_verification_hash_idx" ON "email_verification" USING btree ("codeHash");

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "email_send"
    ADD CONSTRAINT "email_send_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "email_verification"
    ADD CONSTRAINT "email_verification_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261212052954874', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261212052954874', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
