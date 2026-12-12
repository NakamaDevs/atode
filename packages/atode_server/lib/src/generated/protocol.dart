/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:serverpod/serverpod.dart' as _i1;
import 'package:serverpod/protocol.dart' as _i2;

import 'accounts/account_info.dart' as _i3;
import 'accounts/account_row.dart' as _i4;
import 'accounts/api_token_row.dart' as _i5;
import 'accounts/client_info.dart' as _i6;
import 'accounts/client_row.dart' as _i7;
import 'accounts/device_session_row.dart' as _i8;
import 'accounts/device_tokens.dart' as _i9;
import 'accounts/invalid_client_request.dart' as _i10;
import 'accounts/new_client_token.dart' as _i11;
import 'accounts/token_not_traded.dart' as _i12;
import 'accounts/web_session_row.dart' as _i13;
import 'email/email_send_row.dart' as _i14;
import 'email/email_verification_row.dart' as _i15;
import 'handoff/authorization_request_row.dart' as _i16;
import 'links/change_page.dart' as _i17;
import 'links/invalid_list_request.dart' as _i18;
import 'links/invalid_save_request.dart' as _i19;
import 'links/invalid_update_request.dart' as _i20;
import 'links/link_data.dart' as _i21;
import 'links/link_page.dart' as _i22;
import 'links/link_quota_exceeded.dart' as _i23;
import 'links/link_row.dart' as _i24;
import 'links/link_state_data.dart' as _i25;
import 'links/save_outcome.dart' as _i26;
import 'passkeys/auth_challenge_row.dart' as _i27;
import 'passkeys/invalid_passkey_request.dart' as _i28;
import 'passkeys/invite_row.dart' as _i29;
import 'passkeys/passkey_info.dart' as _i30;
import 'passkeys/passkey_row.dart' as _i31;
import 'passkeys/recovery_code_row.dart' as _i32;

import 'package:atode_server/src/generated/passkeys/passkey_info.dart' as _i33;
import 'package:atode_server/src/generated/links/link_data.dart' as _i34;
import 'package:atode_server/src/generated/accounts/client_info.dart' as _i35;
import 'package:atode_server/src/generated/links/save_outcome.dart' as _i36;
import 'package:atode_server/src/generated/links/link_state_data.dart' as _i37;

export 'accounts/account_info.dart';
export 'accounts/account_row.dart';
export 'accounts/api_token_row.dart';
export 'accounts/client_info.dart';
export 'accounts/client_row.dart';
export 'accounts/device_session_row.dart';
export 'accounts/device_tokens.dart';
export 'accounts/invalid_client_request.dart';
export 'accounts/new_client_token.dart';
export 'accounts/token_not_traded.dart';
export 'accounts/web_session_row.dart';
export 'email/email_send_row.dart';
export 'email/email_verification_row.dart';
export 'handoff/authorization_request_row.dart';
export 'links/change_page.dart';
export 'links/invalid_list_request.dart';
export 'links/invalid_save_request.dart';
export 'links/invalid_update_request.dart';
export 'links/link_data.dart';
export 'links/link_page.dart';
export 'links/link_quota_exceeded.dart';
export 'links/link_row.dart';
export 'links/link_state_data.dart';
export 'links/save_outcome.dart';
export 'passkeys/auth_challenge_row.dart';
export 'passkeys/invalid_passkey_request.dart';
export 'passkeys/invite_row.dart';
export 'passkeys/passkey_info.dart';
export 'passkeys/passkey_row.dart';
export 'passkeys/recovery_code_row.dart';

class Protocol extends _i1.SerializationManagerServer {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

  static final List<_i2.TableDefinition> targetTableDefinitions = [
    _i2.TableDefinition(
      name: 'account',
      dartName: 'AccountRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'gen_random_uuid()',
        ),
        _i2.ColumnDefinition(
          name: 'githubUserId',
          columnType: _i2.ColumnType.bigint,
          isNullable: true,
          dartType: 'int?',
        ),
        _i2.ColumnDefinition(
          name: 'githubLogin',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'maxLinks',
          columnType: _i2.ColumnType.bigint,
          isNullable: true,
          dartType: 'int?',
        ),
        _i2.ColumnDefinition(
          name: 'userHandle',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'displayName',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'email',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'emailVerifiedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'account_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'account_github_user_id_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'githubUserId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'account_user_handle_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'userHandle',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'account_email_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'email',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'api_token',
      dartName: 'ApiTokenRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'api_token_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'tokenHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'clientId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'revokedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'api_token_fk_0',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'api_token_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'api_token_hash_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'tokenHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'api_token_client_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'clientId',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'auth_challenge',
      dartName: 'AuthChallengeRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'auth_challenge_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'challengeHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'purpose',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'grant',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'grantHash',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _i2.ColumnDefinition(
          name: 'userHandle',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'displayName',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'requestId',
          columnType: _i2.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'auth_challenge_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'auth_challenge_hash_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'challengeHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'authorization_request',
      dartName: 'AuthorizationRequestRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'gen_random_uuid()',
        ),
        _i2.ColumnDefinition(
          name: 'cookieHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'clientKind',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'redirectUri',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'state',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'codeChallenge',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'label',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'installationId',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _i2.ColumnDefinition(
          name: 'method',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'formHash',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'codeHash',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'codeIssuedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'closedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'issuedClientId',
          columnType: _i2.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _i2.ColumnDefinition(
          name: 'addressHash',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'authorization_request_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'authorization_request_cookie_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'cookieHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'authorization_request_code_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'codeHash',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'client',
      dartName: 'ClientRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'gen_random_uuid()',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'label',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'revokedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'seedHash',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'kind',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'installationId',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'method',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'client_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'client_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'client_account_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'device_session',
      dartName: 'DeviceSessionRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'gen_random_uuid()',
        ),
        _i2.ColumnDefinition(
          name: 'clientId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'refreshHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'previousRefreshHash',
          columnType: _i2.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _i2.ColumnDefinition(
          name: 'rotatedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'accessHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'accessIssuedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'device_session_fk_0',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'device_session_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'device_session_client_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'clientId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'device_session_access_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accessHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'email_send',
      dartName: 'EmailSendRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'email_send_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'kind',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'email_send_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'email_send_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'email_send_account_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'createdAt',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'email_send_created_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'createdAt',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'email_verification',
      dartName: 'EmailVerificationRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'email_verification_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'email',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'codeHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'expiresAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'email_verification_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'email_verification_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'email_verification_account_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'email_verification_hash_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'codeHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'invite',
      dartName: 'InviteRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'gen_random_uuid()',
        ),
        _i2.ColumnDefinition(
          name: 'codeHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'note',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _i2.ColumnDefinition(
          name: 'createdBy',
          columnType: _i2.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'expiresAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'usedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'canceledAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'invite_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'invite_code_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'codeHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'link',
      dartName: 'LinkRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'link_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'url',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'normalizedUrl',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'title',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'savedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'tags',
          columnType: _i2.ColumnType.json,
          isNullable: false,
          dartType: 'List<String>',
        ),
        _i2.ColumnDefinition(
          name: 'favorite',
          columnType: _i2.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _i2.ColumnDefinition(
          name: 'readAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'archivedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'source',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'readChangedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'archivedChangedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'tagsChangedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'favoriteChangedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'deletedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'changeSeq',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'clientId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'link_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.restrict,
          matchType: null,
        ),
        _i2.ForeignKeyDefinition(
          constraintName: 'link_fk_1',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.restrict,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'link_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'link_account_normalized_url_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'normalizedUrl',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'link_account_change_seq_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'changeSeq',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'passkey',
      dartName: 'PasskeyRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'gen_random_uuid()',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'credentialId',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'publicKey',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'algorithm',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _i2.ColumnDefinition(
          name: 'signCount',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _i2.ColumnDefinition(
          name: 'backupEligible',
          columnType: _i2.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _i2.ColumnDefinition(
          name: 'backupState',
          columnType: _i2.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _i2.ColumnDefinition(
          name: 'label',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'passkey_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'passkey_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'passkey_credential_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'credentialId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'passkey_account_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'recovery_code',
      dartName: 'RecoveryCodeRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'recovery_code_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'codeHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'recovery_code_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'recovery_code_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'recovery_code_account_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _i2.IndexDefinition(
          indexName: 'recovery_code_hash_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'codeHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _i2.TableDefinition(
      name: 'web_session',
      dartName: 'WebSessionRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'web_session_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'sessionHash',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'accountId',
          columnType: _i2.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _i2.ColumnDefinition(
          name: 'createdAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [
        _i2.ForeignKeyDefinition(
          constraintName: 'web_session_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _i2.ForeignKeyAction.noAction,
          onDelete: _i2.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'web_session_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'web_session_hash_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'sessionHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    ..._i2.Protocol.targetTableDefinitions,
  ];

  static String? getClassNameFromObjectJson(dynamic data) {
    if (data is! Map) return null;
    final className = data['__className__'] as String?;
    return className;
  }

  @override
  T deserialize<T>(dynamic data, [Type? t]) {
    t ??= T;

    final dataClassName = getClassNameFromObjectJson(data);
    if (dataClassName != null && dataClassName != getClassNameForType(t)) {
      try {
        return deserializeByClassName({
          'className': dataClassName,
          'data': data,
        });
      } on FormatException catch (_) {
        // If the className is not recognized (e.g., older client receiving
        // data with a new subtype), fall back to deserializing without the
        // className, using the expected type T.
      }
    }

    if (t == _i3.AccountInfo) {
      return _i3.AccountInfo.fromJson(data) as T;
    }
    if (t == _i4.AccountRow) {
      return _i4.AccountRow.fromJson(data) as T;
    }
    if (t == _i5.ApiTokenRow) {
      return _i5.ApiTokenRow.fromJson(data) as T;
    }
    if (t == _i6.ClientInfo) {
      return _i6.ClientInfo.fromJson(data) as T;
    }
    if (t == _i7.ClientRow) {
      return _i7.ClientRow.fromJson(data) as T;
    }
    if (t == _i8.DeviceSessionRow) {
      return _i8.DeviceSessionRow.fromJson(data) as T;
    }
    if (t == _i9.DeviceTokens) {
      return _i9.DeviceTokens.fromJson(data) as T;
    }
    if (t == _i10.InvalidClientRequest) {
      return _i10.InvalidClientRequest.fromJson(data) as T;
    }
    if (t == _i11.NewClientToken) {
      return _i11.NewClientToken.fromJson(data) as T;
    }
    if (t == _i12.TokenNotTraded) {
      return _i12.TokenNotTraded.fromJson(data) as T;
    }
    if (t == _i13.WebSessionRow) {
      return _i13.WebSessionRow.fromJson(data) as T;
    }
    if (t == _i14.EmailSendRow) {
      return _i14.EmailSendRow.fromJson(data) as T;
    }
    if (t == _i15.EmailVerificationRow) {
      return _i15.EmailVerificationRow.fromJson(data) as T;
    }
    if (t == _i16.AuthorizationRequestRow) {
      return _i16.AuthorizationRequestRow.fromJson(data) as T;
    }
    if (t == _i17.ChangePage) {
      return _i17.ChangePage.fromJson(data) as T;
    }
    if (t == _i18.InvalidListRequest) {
      return _i18.InvalidListRequest.fromJson(data) as T;
    }
    if (t == _i19.InvalidSaveRequest) {
      return _i19.InvalidSaveRequest.fromJson(data) as T;
    }
    if (t == _i20.InvalidUpdateRequest) {
      return _i20.InvalidUpdateRequest.fromJson(data) as T;
    }
    if (t == _i21.LinkData) {
      return _i21.LinkData.fromJson(data) as T;
    }
    if (t == _i22.LinkPage) {
      return _i22.LinkPage.fromJson(data) as T;
    }
    if (t == _i23.LinkQuotaExceeded) {
      return _i23.LinkQuotaExceeded.fromJson(data) as T;
    }
    if (t == _i24.LinkRow) {
      return _i24.LinkRow.fromJson(data) as T;
    }
    if (t == _i25.LinkStateData) {
      return _i25.LinkStateData.fromJson(data) as T;
    }
    if (t == _i26.SaveOutcome) {
      return _i26.SaveOutcome.fromJson(data) as T;
    }
    if (t == _i27.AuthChallengeRow) {
      return _i27.AuthChallengeRow.fromJson(data) as T;
    }
    if (t == _i28.InvalidPasskeyRequest) {
      return _i28.InvalidPasskeyRequest.fromJson(data) as T;
    }
    if (t == _i29.InviteRow) {
      return _i29.InviteRow.fromJson(data) as T;
    }
    if (t == _i30.PasskeyInfo) {
      return _i30.PasskeyInfo.fromJson(data) as T;
    }
    if (t == _i31.PasskeyRow) {
      return _i31.PasskeyRow.fromJson(data) as T;
    }
    if (t == _i32.RecoveryCodeRow) {
      return _i32.RecoveryCodeRow.fromJson(data) as T;
    }
    if (t == _i1.getType<_i3.AccountInfo?>()) {
      return (data != null ? _i3.AccountInfo.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i4.AccountRow?>()) {
      return (data != null ? _i4.AccountRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i5.ApiTokenRow?>()) {
      return (data != null ? _i5.ApiTokenRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i6.ClientInfo?>()) {
      return (data != null ? _i6.ClientInfo.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i7.ClientRow?>()) {
      return (data != null ? _i7.ClientRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i8.DeviceSessionRow?>()) {
      return (data != null ? _i8.DeviceSessionRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i9.DeviceTokens?>()) {
      return (data != null ? _i9.DeviceTokens.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i10.InvalidClientRequest?>()) {
      return (data != null ? _i10.InvalidClientRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i11.NewClientToken?>()) {
      return (data != null ? _i11.NewClientToken.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i12.TokenNotTraded?>()) {
      return (data != null ? _i12.TokenNotTraded.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i13.WebSessionRow?>()) {
      return (data != null ? _i13.WebSessionRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i14.EmailSendRow?>()) {
      return (data != null ? _i14.EmailSendRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i15.EmailVerificationRow?>()) {
      return (data != null ? _i15.EmailVerificationRow.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i16.AuthorizationRequestRow?>()) {
      return (data != null ? _i16.AuthorizationRequestRow.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i17.ChangePage?>()) {
      return (data != null ? _i17.ChangePage.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i18.InvalidListRequest?>()) {
      return (data != null ? _i18.InvalidListRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i19.InvalidSaveRequest?>()) {
      return (data != null ? _i19.InvalidSaveRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i20.InvalidUpdateRequest?>()) {
      return (data != null ? _i20.InvalidUpdateRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i21.LinkData?>()) {
      return (data != null ? _i21.LinkData.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i22.LinkPage?>()) {
      return (data != null ? _i22.LinkPage.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i23.LinkQuotaExceeded?>()) {
      return (data != null ? _i23.LinkQuotaExceeded.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i24.LinkRow?>()) {
      return (data != null ? _i24.LinkRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i25.LinkStateData?>()) {
      return (data != null ? _i25.LinkStateData.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i26.SaveOutcome?>()) {
      return (data != null ? _i26.SaveOutcome.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i27.AuthChallengeRow?>()) {
      return (data != null ? _i27.AuthChallengeRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i28.InvalidPasskeyRequest?>()) {
      return (data != null ? _i28.InvalidPasskeyRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i29.InviteRow?>()) {
      return (data != null ? _i29.InviteRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i30.PasskeyInfo?>()) {
      return (data != null ? _i30.PasskeyInfo.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i31.PasskeyRow?>()) {
      return (data != null ? _i31.PasskeyRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i32.RecoveryCodeRow?>()) {
      return (data != null ? _i32.RecoveryCodeRow.fromJson(data) : null) as T;
    }
    if (t == List<_i25.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_i25.LinkStateData>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_i21.LinkData>) {
      return (data as List).map((e) => deserialize<_i21.LinkData>(e)).toList()
          as T;
    }
    if (t == List<_i33.PasskeyInfo>) {
      return (data as List)
              .map((e) => deserialize<_i33.PasskeyInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_i34.LinkData>) {
      return (data as List).map((e) => deserialize<_i34.LinkData>(e)).toList()
          as T;
    }
    if (t == List<_i35.ClientInfo>) {
      return (data as List).map((e) => deserialize<_i35.ClientInfo>(e)).toList()
          as T;
    }
    if (t == List<_i36.SaveOutcome>) {
      return (data as List)
              .map((e) => deserialize<_i36.SaveOutcome>(e))
              .toList()
          as T;
    }
    if (t == List<_i37.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_i37.LinkStateData>(e))
              .toList()
          as T;
    }
    try {
      return _i2.Protocol().deserialize<T>(data, t);
    } on _i1.DeserializationTypeNotFoundException catch (_) {}
    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _i3.AccountInfo => 'AccountInfo',
      _i4.AccountRow => 'AccountRow',
      _i5.ApiTokenRow => 'ApiTokenRow',
      _i6.ClientInfo => 'ClientInfo',
      _i7.ClientRow => 'ClientRow',
      _i8.DeviceSessionRow => 'DeviceSessionRow',
      _i9.DeviceTokens => 'DeviceTokens',
      _i10.InvalidClientRequest => 'InvalidClientRequest',
      _i11.NewClientToken => 'NewClientToken',
      _i12.TokenNotTraded => 'TokenNotTraded',
      _i13.WebSessionRow => 'WebSessionRow',
      _i14.EmailSendRow => 'EmailSendRow',
      _i15.EmailVerificationRow => 'EmailVerificationRow',
      _i16.AuthorizationRequestRow => 'AuthorizationRequestRow',
      _i17.ChangePage => 'ChangePage',
      _i18.InvalidListRequest => 'InvalidListRequest',
      _i19.InvalidSaveRequest => 'InvalidSaveRequest',
      _i20.InvalidUpdateRequest => 'InvalidUpdateRequest',
      _i21.LinkData => 'LinkData',
      _i22.LinkPage => 'LinkPage',
      _i23.LinkQuotaExceeded => 'LinkQuotaExceeded',
      _i24.LinkRow => 'LinkRow',
      _i25.LinkStateData => 'LinkStateData',
      _i26.SaveOutcome => 'SaveOutcome',
      _i27.AuthChallengeRow => 'AuthChallengeRow',
      _i28.InvalidPasskeyRequest => 'InvalidPasskeyRequest',
      _i29.InviteRow => 'InviteRow',
      _i30.PasskeyInfo => 'PasskeyInfo',
      _i31.PasskeyRow => 'PasskeyRow',
      _i32.RecoveryCodeRow => 'RecoveryCodeRow',
      _ => null,
    };
  }

  @override
  String? getClassNameForObject(Object? data) {
    String? className = super.getClassNameForObject(data);
    if (className != null) return className;

    if (data is Map<String, dynamic> && data['__className__'] is String) {
      return (data['__className__'] as String).replaceFirst('atode.', '');
    }

    switch (data) {
      case _i3.AccountInfo():
        return 'AccountInfo';
      case _i4.AccountRow():
        return 'AccountRow';
      case _i5.ApiTokenRow():
        return 'ApiTokenRow';
      case _i6.ClientInfo():
        return 'ClientInfo';
      case _i7.ClientRow():
        return 'ClientRow';
      case _i8.DeviceSessionRow():
        return 'DeviceSessionRow';
      case _i9.DeviceTokens():
        return 'DeviceTokens';
      case _i10.InvalidClientRequest():
        return 'InvalidClientRequest';
      case _i11.NewClientToken():
        return 'NewClientToken';
      case _i12.TokenNotTraded():
        return 'TokenNotTraded';
      case _i13.WebSessionRow():
        return 'WebSessionRow';
      case _i14.EmailSendRow():
        return 'EmailSendRow';
      case _i15.EmailVerificationRow():
        return 'EmailVerificationRow';
      case _i16.AuthorizationRequestRow():
        return 'AuthorizationRequestRow';
      case _i17.ChangePage():
        return 'ChangePage';
      case _i18.InvalidListRequest():
        return 'InvalidListRequest';
      case _i19.InvalidSaveRequest():
        return 'InvalidSaveRequest';
      case _i20.InvalidUpdateRequest():
        return 'InvalidUpdateRequest';
      case _i21.LinkData():
        return 'LinkData';
      case _i22.LinkPage():
        return 'LinkPage';
      case _i23.LinkQuotaExceeded():
        return 'LinkQuotaExceeded';
      case _i24.LinkRow():
        return 'LinkRow';
      case _i25.LinkStateData():
        return 'LinkStateData';
      case _i26.SaveOutcome():
        return 'SaveOutcome';
      case _i27.AuthChallengeRow():
        return 'AuthChallengeRow';
      case _i28.InvalidPasskeyRequest():
        return 'InvalidPasskeyRequest';
      case _i29.InviteRow():
        return 'InviteRow';
      case _i30.PasskeyInfo():
        return 'PasskeyInfo';
      case _i31.PasskeyRow():
        return 'PasskeyRow';
      case _i32.RecoveryCodeRow():
        return 'RecoveryCodeRow';
    }
    className = _i2.Protocol().getClassNameForObject(data);
    if (className != null) {
      return 'serverpod.$className';
    }
    return null;
  }

  @override
  dynamic deserializeByClassName(Map<String, dynamic> data) {
    var dataClassName = data['className'];
    if (dataClassName is! String) {
      return super.deserializeByClassName(data);
    }
    if (dataClassName == 'AccountInfo') {
      return deserialize<_i3.AccountInfo>(data['data']);
    }
    if (dataClassName == 'AccountRow') {
      return deserialize<_i4.AccountRow>(data['data']);
    }
    if (dataClassName == 'ApiTokenRow') {
      return deserialize<_i5.ApiTokenRow>(data['data']);
    }
    if (dataClassName == 'ClientInfo') {
      return deserialize<_i6.ClientInfo>(data['data']);
    }
    if (dataClassName == 'ClientRow') {
      return deserialize<_i7.ClientRow>(data['data']);
    }
    if (dataClassName == 'DeviceSessionRow') {
      return deserialize<_i8.DeviceSessionRow>(data['data']);
    }
    if (dataClassName == 'DeviceTokens') {
      return deserialize<_i9.DeviceTokens>(data['data']);
    }
    if (dataClassName == 'InvalidClientRequest') {
      return deserialize<_i10.InvalidClientRequest>(data['data']);
    }
    if (dataClassName == 'NewClientToken') {
      return deserialize<_i11.NewClientToken>(data['data']);
    }
    if (dataClassName == 'TokenNotTraded') {
      return deserialize<_i12.TokenNotTraded>(data['data']);
    }
    if (dataClassName == 'WebSessionRow') {
      return deserialize<_i13.WebSessionRow>(data['data']);
    }
    if (dataClassName == 'EmailSendRow') {
      return deserialize<_i14.EmailSendRow>(data['data']);
    }
    if (dataClassName == 'EmailVerificationRow') {
      return deserialize<_i15.EmailVerificationRow>(data['data']);
    }
    if (dataClassName == 'AuthorizationRequestRow') {
      return deserialize<_i16.AuthorizationRequestRow>(data['data']);
    }
    if (dataClassName == 'ChangePage') {
      return deserialize<_i17.ChangePage>(data['data']);
    }
    if (dataClassName == 'InvalidListRequest') {
      return deserialize<_i18.InvalidListRequest>(data['data']);
    }
    if (dataClassName == 'InvalidSaveRequest') {
      return deserialize<_i19.InvalidSaveRequest>(data['data']);
    }
    if (dataClassName == 'InvalidUpdateRequest') {
      return deserialize<_i20.InvalidUpdateRequest>(data['data']);
    }
    if (dataClassName == 'LinkData') {
      return deserialize<_i21.LinkData>(data['data']);
    }
    if (dataClassName == 'LinkPage') {
      return deserialize<_i22.LinkPage>(data['data']);
    }
    if (dataClassName == 'LinkQuotaExceeded') {
      return deserialize<_i23.LinkQuotaExceeded>(data['data']);
    }
    if (dataClassName == 'LinkRow') {
      return deserialize<_i24.LinkRow>(data['data']);
    }
    if (dataClassName == 'LinkStateData') {
      return deserialize<_i25.LinkStateData>(data['data']);
    }
    if (dataClassName == 'SaveOutcome') {
      return deserialize<_i26.SaveOutcome>(data['data']);
    }
    if (dataClassName == 'AuthChallengeRow') {
      return deserialize<_i27.AuthChallengeRow>(data['data']);
    }
    if (dataClassName == 'InvalidPasskeyRequest') {
      return deserialize<_i28.InvalidPasskeyRequest>(data['data']);
    }
    if (dataClassName == 'InviteRow') {
      return deserialize<_i29.InviteRow>(data['data']);
    }
    if (dataClassName == 'PasskeyInfo') {
      return deserialize<_i30.PasskeyInfo>(data['data']);
    }
    if (dataClassName == 'PasskeyRow') {
      return deserialize<_i31.PasskeyRow>(data['data']);
    }
    if (dataClassName == 'RecoveryCodeRow') {
      return deserialize<_i32.RecoveryCodeRow>(data['data']);
    }
    if (dataClassName.startsWith('serverpod.')) {
      data['className'] = dataClassName.substring(10);
      return _i2.Protocol().deserializeByClassName(data);
    }
    return super.deserializeByClassName(data);
  }

  @override
  _i1.Table? getTableForType(Type t) {
    {
      var table = _i2.Protocol().getTableForType(t);
      if (table != null) {
        return table;
      }
    }
    switch (t) {
      case _i4.AccountRow:
        return _i4.AccountRow.t;
      case _i5.ApiTokenRow:
        return _i5.ApiTokenRow.t;
      case _i7.ClientRow:
        return _i7.ClientRow.t;
      case _i8.DeviceSessionRow:
        return _i8.DeviceSessionRow.t;
      case _i13.WebSessionRow:
        return _i13.WebSessionRow.t;
      case _i14.EmailSendRow:
        return _i14.EmailSendRow.t;
      case _i15.EmailVerificationRow:
        return _i15.EmailVerificationRow.t;
      case _i16.AuthorizationRequestRow:
        return _i16.AuthorizationRequestRow.t;
      case _i24.LinkRow:
        return _i24.LinkRow.t;
      case _i27.AuthChallengeRow:
        return _i27.AuthChallengeRow.t;
      case _i29.InviteRow:
        return _i29.InviteRow.t;
      case _i31.PasskeyRow:
        return _i31.PasskeyRow.t;
      case _i32.RecoveryCodeRow:
        return _i32.RecoveryCodeRow.t;
    }
    return null;
  }

  @override
  List<_i2.TableDefinition> getTargetTableDefinitions() =>
      targetTableDefinitions;

  @override
  String getModuleName() => 'atode';

  /// Maps any `Record`s known to this [Protocol] to their JSON representation
  ///
  /// Throws in case the record type is not known.
  ///
  /// This method will return `null` (only) for `null` inputs.
  Map<String, dynamic>? mapRecordToJson(Record? record) {
    if (record == null) {
      return null;
    }
    try {
      return _i2.Protocol().mapRecordToJson(record);
    } catch (_) {}
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
