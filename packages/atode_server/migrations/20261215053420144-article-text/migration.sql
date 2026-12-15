BEGIN;

--
-- ACTION CREATE TABLE
--
CREATE TABLE "article" (
    "id" bigserial PRIMARY KEY,
    "linkId" bigint NOT NULL,
    "markdown" text NOT NULL,
    "source" text NOT NULL,
    "sha256" text NOT NULL,
    "bytes" bigint NOT NULL,
    "updatedAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "article_link_idx" ON "article" USING btree ("linkId");

--
-- ACTION CREATE FOREIGN KEY
--
ALTER TABLE ONLY "article"
    ADD CONSTRAINT "article_fk_0"
    FOREIGN KEY("linkId")
    REFERENCES "link"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261215053420144-article-text', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261215053420144-article-text', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
