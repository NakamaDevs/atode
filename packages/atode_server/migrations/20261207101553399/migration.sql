BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "link" (
    "id" bigserial PRIMARY KEY,
    "url" text NOT NULL,
    "normalizedUrl" text NOT NULL,
    "title" text NOT NULL,
    "savedAt" timestamp without time zone NOT NULL,
    "tags" json NOT NULL,
    "favorite" boolean NOT NULL,
    "readAt" timestamp without time zone,
    "archivedAt" timestamp without time zone,
    "source" text NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "link_normalized_url_idx" ON "link" USING btree ("normalizedUrl");


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261207101553399', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261207101553399', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20260129180959368', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20260129180959368', "timestamp" = now();


COMMIT;
