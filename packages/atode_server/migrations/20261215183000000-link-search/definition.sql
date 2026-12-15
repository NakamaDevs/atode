BEGIN;

--
-- Class AccountRow as table account
--
CREATE TABLE "account" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "githubUserId" bigint,
    "githubLogin" text,
    "createdAt" timestamp without time zone NOT NULL,
    "maxLinks" bigint,
    "userHandle" text,
    "displayName" text,
    "email" text,
    "emailVerifiedAt" timestamp without time zone
);

-- Indexes
CREATE UNIQUE INDEX "account_github_user_id_idx" ON "account" USING btree ("githubUserId");
CREATE UNIQUE INDEX "account_user_handle_idx" ON "account" USING btree ("userHandle");
CREATE UNIQUE INDEX "account_email_idx" ON "account" USING btree ("email");

--
-- Class ApiTokenRow as table api_token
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
-- Class ArticleRow as table article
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
-- Class AuthChallengeRow as table auth_challenge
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
    "clientId" text,
    "createdAt" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "auth_challenge_hash_idx" ON "auth_challenge" USING btree ("challengeHash");

--
-- Class AuthorizationRequestRow as table authorization_request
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
-- Class BackupReportRow as table backup_report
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
-- Class ClientRow as table client
--
CREATE TABLE "client" (
    "id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    "accountId" uuid NOT NULL,
    "label" text NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "revokedAt" timestamp without time zone,
    "seedHash" text,
    "kind" text,
    "installationId" text,
    "method" text,
    "oauthClientId" text
);

-- Indexes
CREATE INDEX "client_account_idx" ON "client" USING btree ("accountId");

--
-- Class DeviceSessionRow as table device_session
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
-- Class EmailSendRow as table email_send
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
-- Class EmailVerificationRow as table email_verification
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
-- Class InviteRow as table invite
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
-- Class LinkRow as table link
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
    "source" text NOT NULL,
    "readChangedAt" timestamp without time zone NOT NULL,
    "archivedChangedAt" timestamp without time zone NOT NULL,
    "tagsChangedAt" timestamp without time zone NOT NULL,
    "favoriteChangedAt" timestamp without time zone NOT NULL,
    "attributesChangedAt" timestamp without time zone,
    "deletedAt" timestamp without time zone,
    "changeSeq" bigint NOT NULL,
    "accountId" uuid NOT NULL,
    "clientId" uuid NOT NULL,
    "customAttributes" jsonb NOT NULL DEFAULT '{}'::jsonb
);

-- Indexes
CREATE UNIQUE INDEX "link_account_normalized_url_idx" ON "link" USING btree ("accountId", "normalizedUrl");
CREATE INDEX "link_account_change_seq_idx" ON "link" USING btree ("accountId", "changeSeq");
CREATE INDEX "link_account_saved_at_idx" ON "link" USING btree ("accountId", "savedAt");
CREATE INDEX "link_account_archived_at_idx" ON "link" USING btree ("accountId", "archivedAt", "id");
-- Edited by hand, GH-41 spec Decision 5.
CREATE INDEX "link_custom_attributes_idx" ON "link" USING gin ("customAttributes" jsonb_path_ops);

--
-- Class OauthClientRow as table oauth_client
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
-- Class PasskeyRow as table passkey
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
-- Class RecoveryCodeRow as table recovery_code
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
-- Class WebSessionRow as table web_session
--
CREATE TABLE "web_session" (
    "id" bigserial PRIMARY KEY,
    "sessionHash" text NOT NULL,
    "accountId" uuid NOT NULL,
    "createdAt" timestamp without time zone NOT NULL,
    "lastUsedAt" timestamp without time zone
);

-- Indexes
CREATE UNIQUE INDEX "web_session_hash_idx" ON "web_session" USING btree ("sessionHash");

--
-- Class CloudStorageEntry as table serverpod_cloud_storage
--
CREATE TABLE "serverpod_cloud_storage" (
    "id" bigserial PRIMARY KEY,
    "storageId" text NOT NULL,
    "path" text NOT NULL,
    "addedTime" timestamp without time zone NOT NULL,
    "expiration" timestamp without time zone,
    "byteData" bytea NOT NULL,
    "verified" boolean NOT NULL,
    "contentType" text,
    "cacheControl" text,
    "contentDisposition" text,
    "contentEncoding" text,
    "customMetadata" text
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_cloud_storage_path_idx" ON "serverpod_cloud_storage" USING btree ("storageId", "path");
CREATE INDEX "serverpod_cloud_storage_expiration" ON "serverpod_cloud_storage" USING btree ("expiration");

--
-- Class CloudStorageDirectDownloadEntry as table serverpod_cloud_storage_direct_download
--
CREATE TABLE "serverpod_cloud_storage_direct_download" (
    "id" bigserial PRIMARY KEY,
    "storageId" text NOT NULL,
    "path" text NOT NULL,
    "expiration" timestamp without time zone NOT NULL,
    "authKey" text NOT NULL,
    "downloadFileName" text,
    "contentType" text
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_cloud_storage_direct_download_auth_key" ON "serverpod_cloud_storage_direct_download" USING btree ("authKey");
CREATE INDEX "serverpod_cloud_storage_direct_download_expiration" ON "serverpod_cloud_storage_direct_download" USING btree ("expiration");

--
-- Class CloudStorageDirectUploadEntry as table serverpod_cloud_storage_direct_upload
--
CREATE TABLE "serverpod_cloud_storage_direct_upload" (
    "id" bigserial PRIMARY KEY,
    "storageId" text NOT NULL,
    "path" text NOT NULL,
    "expiration" timestamp without time zone NOT NULL,
    "authKey" text NOT NULL,
    "maxFileSize" bigint NOT NULL DEFAULT 10485760,
    "contentLength" bigint,
    "preventOverwrite" boolean NOT NULL DEFAULT false,
    "contentType" text,
    "cacheControl" text,
    "contentDisposition" text,
    "contentEncoding" text,
    "customMetadata" text
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_cloud_storage_direct_upload_storage_path" ON "serverpod_cloud_storage_direct_upload" USING btree ("storageId", "path");

--
-- Class FutureCallEntry as table serverpod_future_call
--
CREATE TABLE "serverpod_future_call" (
    "id" bigserial PRIMARY KEY,
    "name" text NOT NULL,
    "time" timestamp without time zone NOT NULL,
    "serializedObject" text,
    "serverId" text NOT NULL,
    "identifier" text,
    "scheduling" json,
    "serializedRetryPolicy" text,
    "failedAttempts" bigint NOT NULL DEFAULT 0
);

-- Indexes
CREATE INDEX "serverpod_future_call_time_idx" ON "serverpod_future_call" USING btree ("time");
CREATE INDEX "serverpod_future_call_serverId_idx" ON "serverpod_future_call" USING btree ("serverId");
CREATE INDEX "serverpod_future_call_identifier_idx" ON "serverpod_future_call" USING btree ("identifier");

--
-- Class FutureCallClaimEntry as table serverpod_future_call_claim
--
CREATE TABLE "serverpod_future_call_claim" (
    "id" bigserial PRIMARY KEY,
    "futureCallId" bigint,
    "lastHeartbeatTime" timestamp without time zone NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "future_call_unique_idx" ON "serverpod_future_call_claim" USING btree ("futureCallId");

--
-- Class ServerHealthConnectionInfo as table serverpod_health_connection_info
--
CREATE TABLE "serverpod_health_connection_info" (
    "id" bigserial PRIMARY KEY,
    "serverId" text NOT NULL,
    "timestamp" timestamp without time zone NOT NULL,
    "active" bigint NOT NULL,
    "closing" bigint NOT NULL,
    "idle" bigint NOT NULL,
    "granularity" bigint NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_health_connection_info_timestamp_idx" ON "serverpod_health_connection_info" USING btree ("timestamp", "serverId", "granularity");

--
-- Class ServerHealthMetric as table serverpod_health_metric
--
CREATE TABLE "serverpod_health_metric" (
    "id" bigserial PRIMARY KEY,
    "name" text NOT NULL,
    "serverId" text NOT NULL,
    "timestamp" timestamp without time zone NOT NULL,
    "isHealthy" boolean NOT NULL,
    "value" double precision NOT NULL,
    "granularity" bigint NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_health_metric_timestamp_idx" ON "serverpod_health_metric" USING btree ("timestamp", "serverId", "name", "granularity");

--
-- Class LogEntry as table serverpod_log
--
CREATE TABLE "serverpod_log" (
    "id" bigserial PRIMARY KEY,
    "sessionLogId" bigint NOT NULL,
    "messageId" bigint,
    "reference" text,
    "serverId" text NOT NULL,
    "time" timestamp without time zone NOT NULL,
    "logLevel" bigint NOT NULL,
    "message" text NOT NULL,
    "error" text,
    "stackTrace" text,
    "order" bigint NOT NULL
);

-- Indexes
CREATE INDEX "serverpod_log_sessionLogId_idx" ON "serverpod_log" USING btree ("sessionLogId", "order");

--
-- Class MessageLogEntry as table serverpod_message_log
--
CREATE TABLE "serverpod_message_log" (
    "id" bigserial PRIMARY KEY,
    "sessionLogId" bigint NOT NULL,
    "serverId" text NOT NULL,
    "messageId" bigint NOT NULL,
    "endpoint" text NOT NULL,
    "messageName" text NOT NULL,
    "duration" double precision NOT NULL,
    "error" text,
    "stackTrace" text,
    "slow" boolean NOT NULL,
    "order" bigint NOT NULL
);

-- Indexes
CREATE INDEX "serverpod_message_log_sessionLogId_idx" ON "serverpod_message_log" USING btree ("sessionLogId", "order");

--
-- Class MethodInfo as table serverpod_method
--
CREATE TABLE "serverpod_method" (
    "id" bigserial PRIMARY KEY,
    "endpoint" text NOT NULL,
    "method" text NOT NULL
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_method_endpoint_method_idx" ON "serverpod_method" USING btree ("endpoint", "method");

--
-- Class DatabaseMigrationVersion as table serverpod_migrations
--
CREATE TABLE "serverpod_migrations" (
    "id" bigserial PRIMARY KEY,
    "module" text NOT NULL,
    "version" text NOT NULL,
    "timestamp" timestamp without time zone
);

-- Indexes
CREATE UNIQUE INDEX "serverpod_migrations_ids" ON "serverpod_migrations" USING btree ("module");

--
-- Class QueryLogEntry as table serverpod_query_log
--
CREATE TABLE "serverpod_query_log" (
    "id" bigserial PRIMARY KEY,
    "serverId" text NOT NULL,
    "sessionLogId" bigint NOT NULL,
    "messageId" bigint,
    "query" text NOT NULL,
    "duration" double precision NOT NULL,
    "numRows" bigint,
    "error" text,
    "stackTrace" text,
    "slow" boolean NOT NULL,
    "order" bigint NOT NULL
);

-- Indexes
CREATE INDEX "serverpod_query_log_sessionLogId_idx" ON "serverpod_query_log" USING btree ("sessionLogId", "order");

--
-- Class ReadWriteTestEntry as table serverpod_readwrite_test
--
CREATE TABLE "serverpod_readwrite_test" (
    "id" bigserial PRIMARY KEY,
    "number" bigint NOT NULL
);

--
-- Class RuntimeSettings as table serverpod_runtime_settings
--
CREATE TABLE "serverpod_runtime_settings" (
    "id" bigserial PRIMARY KEY,
    "logSettings" json NOT NULL,
    "logSettingsOverrides" json NOT NULL,
    "logServiceCalls" boolean NOT NULL,
    "logMalformedCalls" boolean NOT NULL
);

--
-- Class SessionLogEntry as table serverpod_session_log
--
CREATE TABLE "serverpod_session_log" (
    "id" bigserial PRIMARY KEY,
    "serverId" text NOT NULL,
    "time" timestamp without time zone NOT NULL,
    "module" text,
    "endpoint" text,
    "method" text,
    "duration" double precision,
    "numQueries" bigint,
    "slow" boolean,
    "error" text,
    "stackTrace" text,
    "authenticatedUserId" bigint,
    "userId" text,
    "isOpen" boolean,
    "touched" timestamp without time zone NOT NULL
);

-- Indexes
CREATE INDEX "serverpod_session_log_serverid_idx" ON "serverpod_session_log" USING btree ("serverId");
CREATE INDEX "serverpod_session_log_time_idx" ON "serverpod_session_log" USING btree ("time");
CREATE INDEX "serverpod_session_log_touched_idx" ON "serverpod_session_log" USING btree ("touched");
CREATE INDEX "serverpod_session_log_isopen_idx" ON "serverpod_session_log" USING btree ("isOpen");

--
-- Foreign relations for "api_token" table
--
ALTER TABLE ONLY "api_token"
    ADD CONSTRAINT "api_token_fk_0"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "article" table
--
ALTER TABLE ONLY "article"
    ADD CONSTRAINT "article_fk_0"
    FOREIGN KEY("linkId")
    REFERENCES "link"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "backup_report" table
--
ALTER TABLE ONLY "backup_report"
    ADD CONSTRAINT "backup_report_fk_0"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "client" table
--
ALTER TABLE ONLY "client"
    ADD CONSTRAINT "client_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "device_session" table
--
ALTER TABLE ONLY "device_session"
    ADD CONSTRAINT "device_session_fk_0"
    FOREIGN KEY("clientId")
    REFERENCES "client"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "email_send" table
--
ALTER TABLE ONLY "email_send"
    ADD CONSTRAINT "email_send_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "email_verification" table
--
ALTER TABLE ONLY "email_verification"
    ADD CONSTRAINT "email_verification_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "link" table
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
-- Foreign relations for "passkey" table
--
ALTER TABLE ONLY "passkey"
    ADD CONSTRAINT "passkey_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "recovery_code" table
--
ALTER TABLE ONLY "recovery_code"
    ADD CONSTRAINT "recovery_code_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "web_session" table
--
ALTER TABLE ONLY "web_session"
    ADD CONSTRAINT "web_session_fk_0"
    FOREIGN KEY("accountId")
    REFERENCES "account"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "serverpod_future_call_claim" table
--
ALTER TABLE ONLY "serverpod_future_call_claim"
    ADD CONSTRAINT "serverpod_future_call_claim_fk_0"
    FOREIGN KEY("futureCallId")
    REFERENCES "serverpod_future_call"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "serverpod_log" table
--
ALTER TABLE ONLY "serverpod_log"
    ADD CONSTRAINT "serverpod_log_fk_0"
    FOREIGN KEY("sessionLogId")
    REFERENCES "serverpod_session_log"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "serverpod_message_log" table
--
ALTER TABLE ONLY "serverpod_message_log"
    ADD CONSTRAINT "serverpod_message_log_fk_0"
    FOREIGN KEY("sessionLogId")
    REFERENCES "serverpod_session_log"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;

--
-- Foreign relations for "serverpod_query_log" table
--
ALTER TABLE ONLY "serverpod_query_log"
    ADD CONSTRAINT "serverpod_query_log_fk_0"
    FOREIGN KEY("sessionLogId")
    REFERENCES "serverpod_session_log"("id")
    ON DELETE CASCADE
    ON UPDATE NO ACTION;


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
