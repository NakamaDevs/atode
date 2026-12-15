BEGIN;

--
-- GH-97: the search indexes of link.find, made by hand as GH-41 made
-- link_custom_attributes_idx. Each run of ASCII characters that are not
-- letters or digits separates words, as searchWords does in Dart. A JSON
-- escape such as \n is a separator too.
--
CREATE FUNCTION "atode_link_search"(title text, url text, tags json, attributes jsonb)
    RETURNS tsvector LANGUAGE sql IMMUTABLE PARALLEL SAFE
    RETURN to_tsvector('simple'::regconfig, regexp_replace(regexp_replace(
        concat_ws(' ', title, url, tags::text,
            jsonb_path_query_array(attributes, '$.*.fields.summary')::text,
            jsonb_path_query_array(attributes, '$.*.note')::text,
            jsonb_path_query_array(attributes, '$.*.highlights[*].content')::text,
            jsonb_path_query_array(attributes, '$.*.highlights[*].note')::text),
        '\\[bfnrt"\\/]', ' ', 'g'),
        '[\x01-\x2F\x3A-\x40\x5B-\x60\x7B-\x7F[:space:]]+', ' ', 'g'));
CREATE INDEX "link_search_idx" ON "link" USING gin ("atode_link_search"("title", "url", "tags", "customAttributes"));
CREATE INDEX "article_search_idx" ON "article" USING gin (to_tsvector('simple'::regconfig, left("markdown", 100000)));

--
-- MIGRATION VERSION FOR atode
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('atode', '20261215183000000-link-search', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261215183000000-link-search', "timestamp" = now();

--
-- MIGRATION VERSION FOR serverpod
--
INSERT INTO "serverpod_migrations" ("module", "version", "timestamp")
    VALUES ('serverpod', '20261016112037532', now())
    ON CONFLICT ("module")
    DO UPDATE SET "version" = '20261016112037532', "timestamp" = now();


COMMIT;
