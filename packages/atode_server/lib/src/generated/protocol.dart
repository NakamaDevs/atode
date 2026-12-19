/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member
// ignore_for_file: dead_code, unnecessary_type_check

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:atode_server/src/generated/accounts/client_info.dart'
    as _iqyrbb21;
import 'package:atode_server/src/generated/articles/article_data.dart'
    as _iqym6io2;
import 'package:atode_server/src/generated/articles/article_result.dart'
    as _i66s6l4i;
import 'package:atode_server/src/generated/articles/article_update.dart'
    as _ijsvi1da;
import 'package:atode_server/src/generated/backups/backup_report_info.dart'
    as _iavchdxh;
import 'package:atode_server/src/generated/links/attributes_result.dart'
    as _izo64med;
import 'package:atode_server/src/generated/links/attributes_update.dart'
    as _ixnofejf;
import 'package:atode_server/src/generated/links/link_data.dart' as _ikshofeo;
import 'package:atode_server/src/generated/links/link_session.dart'
    as _iy37ehrk;
import 'package:atode_server/src/generated/links/link_state_data.dart'
    as _ind7eirx;
import 'package:atode_server/src/generated/links/save_outcome.dart'
    as _ilgttil8;
import 'package:atode_server/src/generated/passkeys/passkey_info.dart'
    as _i6r3d3yh;
import 'package:serverpod/protocol.dart' as _isp;
import 'package:serverpod/serverpod.dart' as _is;

import 'accounts/account_info.dart' as _iuahxdsl;
import 'accounts/account_row.dart' as _i308kkdo;
import 'accounts/api_token_row.dart' as _i3bd5t5f;
import 'accounts/client_info.dart' as _imbfgdnh;
import 'accounts/client_row.dart' as _i6iz2je1;
import 'accounts/device_session_row.dart' as _itqlx4a0;
import 'accounts/device_tokens.dart' as _i5nc32gq;
import 'accounts/fresh_sign_in_required.dart' as _ire2kw1q;
import 'accounts/invalid_client_request.dart' as _irqiwgde;
import 'accounts/new_client_token.dart' as _icp4qt0l;
import 'accounts/token_not_traded.dart' as _irb1jzea;
import 'accounts/web_session_row.dart' as _io66u663;
import 'articles/article_data.dart' as _iwg297a6;
import 'articles/article_digest.dart' as _ide7kfr8;
import 'articles/article_digest_page.dart' as _i26ml8mp;
import 'articles/article_result.dart' as _i6yybza3;
import 'articles/article_row.dart' as _i79n5yzl;
import 'articles/article_update.dart' as _iobj7h1t;
import 'articles/invalid_article_request.dart' as _iotdj5li;
import 'backups/backup_report_data.dart' as _i59znhl5;
import 'backups/backup_report_info.dart' as _isi9ttla;
import 'backups/backup_report_row.dart' as _i1zkdmt8;
import 'backups/invalid_backup_report.dart' as _i68db5xv;
import 'email/email_send_row.dart' as _i89xfdnn;
import 'email/email_verification_row.dart' as _ibi4w7kt;
import 'exports/export_status.dart' as _inzx4jdp;
import 'handoff/authorization_request_row.dart' as _ipx0feh0;
import 'handoff/oauth_client_row.dart' as _ioefv2ws;
import 'links/attributes_result.dart' as _i61jef07;
import 'links/attributes_update.dart' as _i5opvpfz;
import 'links/change_page.dart' as _igaoatkm;
import 'links/client_update_required.dart' as _iu609ebc;
import 'links/invalid_attributes_request.dart' as _ijkl4edi;
import 'links/invalid_list_request.dart' as _irlvw18e;
import 'links/invalid_save_request.dart' as _inf45dli;
import 'links/invalid_update_request.dart' as _ids5wzwf;
import 'links/link_data.dart' as _irdcztoh;
import 'links/link_page.dart' as _ibkwe0ve;
import 'links/link_query.dart' as _is5avviz;
import 'links/link_quota_exceeded.dart' as _ir23no55;
import 'links/link_row.dart' as _ighihfvz;
import 'links/link_session.dart' as _ihejzsla;
import 'links/link_state_data.dart' as _iqbaac7h;
import 'links/link_state_page.dart' as _i97uagpf;
import 'links/save_outcome.dart' as _i5hj171e;
import 'passkeys/auth_challenge_row.dart' as _ix48g5bk;
import 'passkeys/invalid_passkey_request.dart' as _imcv8as1;
import 'passkeys/invite_row.dart' as _ixyfpp1c;
import 'passkeys/passkey_info.dart' as _icmrygps;
import 'passkeys/passkey_row.dart' as _iif1h9oj;
import 'passkeys/recovery_code_row.dart' as _ilaw0co6;
export 'accounts/account_info.dart';
export 'accounts/account_row.dart';
export 'accounts/api_token_row.dart';
export 'accounts/client_info.dart';
export 'accounts/client_row.dart';
export 'accounts/device_session_row.dart';
export 'accounts/device_tokens.dart';
export 'accounts/fresh_sign_in_required.dart';
export 'accounts/invalid_client_request.dart';
export 'accounts/new_client_token.dart';
export 'accounts/token_not_traded.dart';
export 'accounts/web_session_row.dart';
export 'articles/article_data.dart';
export 'articles/article_digest.dart';
export 'articles/article_digest_page.dart';
export 'articles/article_result.dart';
export 'articles/article_row.dart';
export 'articles/article_update.dart';
export 'articles/invalid_article_request.dart';
export 'backups/backup_report_data.dart';
export 'backups/backup_report_info.dart';
export 'backups/backup_report_row.dart';
export 'backups/invalid_backup_report.dart';
export 'email/email_send_row.dart';
export 'email/email_verification_row.dart';
export 'exports/export_status.dart';
export 'handoff/authorization_request_row.dart';
export 'handoff/oauth_client_row.dart';
export 'links/attributes_result.dart';
export 'links/attributes_update.dart';
export 'links/change_page.dart';
export 'links/client_update_required.dart';
export 'links/invalid_attributes_request.dart';
export 'links/invalid_list_request.dart';
export 'links/invalid_save_request.dart';
export 'links/invalid_update_request.dart';
export 'links/link_data.dart';
export 'links/link_page.dart';
export 'links/link_query.dart';
export 'links/link_quota_exceeded.dart';
export 'links/link_row.dart';
export 'links/link_session.dart';
export 'links/link_state_data.dart';
export 'links/link_state_page.dart';
export 'links/save_outcome.dart';
export 'passkeys/auth_challenge_row.dart';
export 'passkeys/invalid_passkey_request.dart';
export 'passkeys/invite_row.dart';
export 'passkeys/passkey_info.dart';
export 'passkeys/passkey_row.dart';
export 'passkeys/recovery_code_row.dart';

class Protocol extends _is.DatabaseSerializationManager
    implements _is.DatabaseProtocolDeserializationProvider {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

  @override
  _is.ProtocolDeserialization get deserializationMetadata =>
      _is.ProtocolDeserialization.cached(
        this,
        types: const [
          _is.getType<_iuahxdsl.AccountInfo>,
          _is.getType<_i308kkdo.AccountRow>,
          _is.getType<_i3bd5t5f.ApiTokenRow>,
          _is.getType<_imbfgdnh.ClientInfo>,
          _is.getType<_i6iz2je1.ClientRow>,
          _is.getType<_itqlx4a0.DeviceSessionRow>,
          _is.getType<_i5nc32gq.DeviceTokens>,
          _is.getType<_ire2kw1q.FreshSignInRequired>,
          _is.getType<_irqiwgde.InvalidClientRequest>,
          _is.getType<_icp4qt0l.NewClientToken>,
          _is.getType<_irb1jzea.TokenNotTraded>,
          _is.getType<_io66u663.WebSessionRow>,
          _is.getType<_iwg297a6.ArticleData>,
          _is.getType<_ide7kfr8.ArticleDigest>,
          _is.getType<_i26ml8mp.ArticleDigestPage>,
          _is.getType<_i6yybza3.ArticleResult>,
          _is.getType<_i79n5yzl.ArticleRow>,
          _is.getType<_iobj7h1t.ArticleUpdate>,
          _is.getType<_iotdj5li.InvalidArticleRequest>,
          _is.getType<_i59znhl5.BackupReportData>,
          _is.getType<_isi9ttla.BackupReportInfo>,
          _is.getType<_i1zkdmt8.BackupReportRow>,
          _is.getType<_i68db5xv.InvalidBackupReport>,
          _is.getType<_i89xfdnn.EmailSendRow>,
          _is.getType<_ibi4w7kt.EmailVerificationRow>,
          _is.getType<_inzx4jdp.ExportStatus>,
          _is.getType<_ipx0feh0.AuthorizationRequestRow>,
          _is.getType<_ioefv2ws.OauthClientRow>,
          _is.getType<_i61jef07.AttributesResult>,
          _is.getType<_i5opvpfz.AttributesUpdate>,
          _is.getType<_igaoatkm.ChangePage>,
          _is.getType<_iu609ebc.ClientUpdateRequired>,
          _is.getType<_ijkl4edi.InvalidAttributesRequest>,
          _is.getType<_irlvw18e.InvalidListRequest>,
          _is.getType<_inf45dli.InvalidSaveRequest>,
          _is.getType<_ids5wzwf.InvalidUpdateRequest>,
          _is.getType<_irdcztoh.LinkData>,
          _is.getType<_ibkwe0ve.LinkPage>,
          _is.getType<_is5avviz.LinkQuery>,
          _is.getType<_ir23no55.LinkQuotaExceeded>,
          _is.getType<_ighihfvz.LinkRow>,
          _is.getType<_ihejzsla.LinkSession>,
          _is.getType<_iqbaac7h.LinkStateData>,
          _is.getType<_i97uagpf.LinkStatePage>,
          _is.getType<_i5hj171e.SaveOutcome>,
          _is.getType<_ix48g5bk.AuthChallengeRow>,
          _is.getType<_imcv8as1.InvalidPasskeyRequest>,
          _is.getType<_ixyfpp1c.InviteRow>,
          _is.getType<_icmrygps.PasskeyInfo>,
          _is.getType<_iif1h9oj.PasskeyRow>,
          _is.getType<_ilaw0co6.RecoveryCodeRow>,
          _is.getType<_iuahxdsl.AccountInfo?>,
          _is.getType<_i308kkdo.AccountRow?>,
          _is.getType<_i3bd5t5f.ApiTokenRow?>,
          _is.getType<_imbfgdnh.ClientInfo?>,
          _is.getType<_i6iz2je1.ClientRow?>,
          _is.getType<_itqlx4a0.DeviceSessionRow?>,
          _is.getType<_i5nc32gq.DeviceTokens?>,
          _is.getType<_ire2kw1q.FreshSignInRequired?>,
          _is.getType<_irqiwgde.InvalidClientRequest?>,
          _is.getType<_icp4qt0l.NewClientToken?>,
          _is.getType<_irb1jzea.TokenNotTraded?>,
          _is.getType<_io66u663.WebSessionRow?>,
          _is.getType<_iwg297a6.ArticleData?>,
          _is.getType<_ide7kfr8.ArticleDigest?>,
          _is.getType<_i26ml8mp.ArticleDigestPage?>,
          _is.getType<_i6yybza3.ArticleResult?>,
          _is.getType<_i79n5yzl.ArticleRow?>,
          _is.getType<_iobj7h1t.ArticleUpdate?>,
          _is.getType<_iotdj5li.InvalidArticleRequest?>,
          _is.getType<_i59znhl5.BackupReportData?>,
          _is.getType<_isi9ttla.BackupReportInfo?>,
          _is.getType<_i1zkdmt8.BackupReportRow?>,
          _is.getType<_i68db5xv.InvalidBackupReport?>,
          _is.getType<_i89xfdnn.EmailSendRow?>,
          _is.getType<_ibi4w7kt.EmailVerificationRow?>,
          _is.getType<_inzx4jdp.ExportStatus?>,
          _is.getType<_ipx0feh0.AuthorizationRequestRow?>,
          _is.getType<_ioefv2ws.OauthClientRow?>,
          _is.getType<_i61jef07.AttributesResult?>,
          _is.getType<_i5opvpfz.AttributesUpdate?>,
          _is.getType<_igaoatkm.ChangePage?>,
          _is.getType<_iu609ebc.ClientUpdateRequired?>,
          _is.getType<_ijkl4edi.InvalidAttributesRequest?>,
          _is.getType<_irlvw18e.InvalidListRequest?>,
          _is.getType<_inf45dli.InvalidSaveRequest?>,
          _is.getType<_ids5wzwf.InvalidUpdateRequest?>,
          _is.getType<_irdcztoh.LinkData?>,
          _is.getType<_ibkwe0ve.LinkPage?>,
          _is.getType<_is5avviz.LinkQuery?>,
          _is.getType<_ir23no55.LinkQuotaExceeded?>,
          _is.getType<_ighihfvz.LinkRow?>,
          _is.getType<_ihejzsla.LinkSession?>,
          _is.getType<_iqbaac7h.LinkStateData?>,
          _is.getType<_i97uagpf.LinkStatePage?>,
          _is.getType<_i5hj171e.SaveOutcome?>,
          _is.getType<_ix48g5bk.AuthChallengeRow?>,
          _is.getType<_imcv8as1.InvalidPasskeyRequest?>,
          _is.getType<_ixyfpp1c.InviteRow?>,
          _is.getType<_icmrygps.PasskeyInfo?>,
          _is.getType<_iif1h9oj.PasskeyRow?>,
          _is.getType<_ilaw0co6.RecoveryCodeRow?>,
          _is.getType<List<_ide7kfr8.ArticleDigest>>,
          _is.getType<List<String>>,
          _is.getType<List<_iqbaac7h.LinkStateData>>,
          _is.getType<List<_irdcztoh.LinkData>>,
          _is.getType<List<String>?>,
          _is.getType<List<_i6r3d3yh.PasskeyInfo>>,
          _is.getType<List<_ikshofeo.LinkData>>,
          _is.getType<List<String>>,
          _is.getType<List<_iy37ehrk.LinkSession>>,
          _is.getType<List<_iqyrbb21.ClientInfo>>,
          _is.getType<List<_iavchdxh.BackupReportInfo>>,
          _is.getType<List<_iqym6io2.ArticleData>>,
          _is.getType<List<_i66s6l4i.ArticleResult>>,
          _is.getType<List<_ijsvi1da.ArticleUpdate>>,
          _is.getType<List<_ilgttil8.SaveOutcome>>,
          _is.getType<List<_izo64med.AttributesResult>>,
          _is.getType<List<_ixnofejf.AttributesUpdate>>,
          _is.getType<List<_ind7eirx.LinkStateData>>,
          _is.getType<List<String>?>,
        ],
        modules: const [_isp.Protocol.new],
        classNames: const [
          'AccountInfo',
          'AccountRow',
          'ApiTokenRow',
          'ClientInfo',
          'ClientRow',
          'DeviceSessionRow',
          'DeviceTokens',
          'FreshSignInRequired',
          'InvalidClientRequest',
          'NewClientToken',
          'TokenNotTraded',
          'WebSessionRow',
          'ArticleData',
          'ArticleDigest',
          'ArticleDigestPage',
          'ArticleResult',
          'ArticleRow',
          'ArticleUpdate',
          'InvalidArticleRequest',
          'BackupReportData',
          'BackupReportInfo',
          'BackupReportRow',
          'InvalidBackupReport',
          'EmailSendRow',
          'EmailVerificationRow',
          'ExportStatus',
          'AuthorizationRequestRow',
          'OauthClientRow',
          'AttributesResult',
          'AttributesUpdate',
          'ChangePage',
          'ClientUpdateRequired',
          'InvalidAttributesRequest',
          'InvalidListRequest',
          'InvalidSaveRequest',
          'InvalidUpdateRequest',
          'LinkData',
          'LinkPage',
          'LinkQuery',
          'LinkQuotaExceeded',
          'LinkRow',
          'LinkSession',
          'LinkStateData',
          'LinkStatePage',
          'SaveOutcome',
          'AuthChallengeRow',
          'InvalidPasskeyRequest',
          'InviteRow',
          'PasskeyInfo',
          'PasskeyRow',
          'RecoveryCodeRow',
        ],
      );

  static List<_isp.TableDefinition> get targetTableDefinitions => [
    ..._ownTableDefinitions,
    ..._isp.Protocol.targetTableDefinitions,
  ];

  static List<_isp.TableDefinition> get _ownTableDefinitions => [
    _isp.TableDefinition(
      name: 'account',
      dartName: 'AccountRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'githubUserId',
          columnType: _isp.ColumnType.bigint,
          isNullable: true,
          dartType: 'int?',
        ),
        _isp.ColumnDefinition(
          name: 'githubLogin',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'maxLinks',
          columnType: _isp.ColumnType.bigint,
          isNullable: true,
          dartType: 'int?',
        ),
        _isp.ColumnDefinition(
          name: 'userHandle',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'displayName',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'email',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'emailVerifiedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'account_github_user_id_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'githubUserId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'account_user_handle_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'userHandle',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'account_email_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'api_token',
      dartName: 'ApiTokenRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'tokenHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'clientId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'revokedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'api_token_fk_0',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'api_token_hash_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'tokenHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'api_token_client_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'article',
      dartName: 'ArticleRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'linkId',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'markdown',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'source',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'sha256',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'bytes',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'updatedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'article_fk_0',
          columns: ['linkId'],
          referenceTable: 'link',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'article_link_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'linkId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'auth_challenge',
      dartName: 'AuthChallengeRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'challengeHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'purpose',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'grant',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'grantHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _isp.ColumnDefinition(
          name: 'userHandle',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'displayName',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'requestId',
          columnType: _isp.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _isp.ColumnDefinition(
          name: 'clientId',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'auth_challenge_hash_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'authorization_request',
      dartName: 'AuthorizationRequestRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'cookieHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'clientKind',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'redirectUri',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'state',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'codeChallenge',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'label',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'installationId',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _isp.ColumnDefinition(
          name: 'method',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'formHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'codeHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'codeIssuedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'closedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'issuedClientId',
          columnType: _isp.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _isp.ColumnDefinition(
          name: 'addressHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'authorization_request_cookie_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'cookieHash',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'authorization_request_code_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'backup_report',
      dartName: 'BackupReportRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'clientId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'device',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'at',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'ok',
          columnType: _isp.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _isp.ColumnDefinition(
          name: 'linkCount',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'error',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'appVersion',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'formatVersion',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'name',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'linksSha256',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'receivedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'backup_report_fk_0',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'backup_report_client_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'clientId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'backup_report_account_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'client',
      dartName: 'ClientRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'label',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'revokedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'seedHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'kind',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'installationId',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'method',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'oauthClientId',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'client_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'client_account_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'device_session',
      dartName: 'DeviceSessionRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'clientId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'refreshHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'previousRefreshHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'rotatedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'accessHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'accessIssuedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'device_session_fk_0',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'device_session_client_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'clientId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'device_session_access_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'email_send',
      dartName: 'EmailSendRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'kind',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'email_send_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'email_send_account_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'createdAt',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'email_send_created_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'email_verification',
      dartName: 'EmailVerificationRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'email',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'codeHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'expiresAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'email_verification_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'email_verification_account_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'email_verification_hash_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'invite',
      dartName: 'InviteRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'codeHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'note',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _isp.ColumnDefinition(
          name: 'createdBy',
          columnType: _isp.ColumnType.uuid,
          isNullable: true,
          dartType: 'UuidValue?',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'expiresAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'usedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'canceledAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'invite_code_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'link',
      dartName: 'LinkRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'url',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'normalizedUrl',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'title',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'savedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'tags',
          columnType: _isp.ColumnType.json,
          isNullable: false,
          dartType: 'List<String>',
        ),
        _isp.ColumnDefinition(
          name: 'favorite',
          columnType: _isp.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _isp.ColumnDefinition(
          name: 'readAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'archivedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'source',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'readChangedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'archivedChangedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'tagsChangedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'favoriteChangedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'attributesChangedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'deletedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'changeSeq',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'clientId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'link_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.restrict,
          matchType: null,
        ),
        _isp.ForeignKeyDefinition(
          constraintName: 'link_fk_1',
          columns: ['clientId'],
          referenceTable: 'client',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.restrict,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'link_account_normalized_url_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'normalizedUrl',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'link_account_change_seq_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'changeSeq',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'link_account_saved_at_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'savedAt',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'link_account_archived_at_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'archivedAt',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'oauth_client',
      dartName: 'OauthClientRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'clientId',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'source',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'name',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'redirectUris',
          columnType: _isp.ColumnType.json,
          isNullable: false,
          dartType: 'List<String>',
        ),
        _isp.ColumnDefinition(
          name: 'fetchedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _isp.ColumnDefinition(
          name: 'addressHash',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'oauth_client_client_id_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'clientId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'passkey',
      dartName: 'PasskeyRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue?',
          columnDefault: 'random',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'credentialId',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'publicKey',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'algorithm',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'signCount',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int',
        ),
        _isp.ColumnDefinition(
          name: 'backupEligible',
          columnType: _isp.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _isp.ColumnDefinition(
          name: 'backupState',
          columnType: _isp.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _isp.ColumnDefinition(
          name: 'label',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'passkey_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'passkey_credential_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'credentialId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'passkey_account_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'recovery_code',
      dartName: 'RecoveryCodeRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'codeHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'recovery_code_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'recovery_code_account_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'accountId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'recovery_code_hash_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
    _isp.TableDefinition(
      name: 'web_session',
      dartName: 'WebSessionRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'sessionHash',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'accountId',
          columnType: _isp.ColumnType.uuid,
          isNullable: false,
          dartType: 'UuidValue',
        ),
        _isp.ColumnDefinition(
          name: 'createdAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'lastUsedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
      ],
      foreignKeys: [
        _isp.ForeignKeyDefinition(
          constraintName: 'web_session_fk_0',
          columns: ['accountId'],
          referenceTable: 'account',
          referenceTableSchema: 'public',
          referenceColumns: ['id'],
          onUpdate: _isp.ForeignKeyAction.noAction,
          onDelete: _isp.ForeignKeyAction.cascade,
          matchType: null,
        ),
      ],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'web_session_hash_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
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
  ];

  static String? getClassNameFromObjectJson(dynamic data) =>
      _is.ProtocolDeserialization.readClassName(data);

  @override
  T deserialize<T>(dynamic data, [Type? t]) {
    t ??= T;
    final rawDataClassName = _is.ProtocolDeserialization.readClassName(data);
    final dataClassName = rawDataClassName;
    if (dataClassName != null && dataClassName != getClassNameForType(t)) {
      try {
        return deserializeByClassName({
          'className': dataClassName,
          'data': data,
        });
      } on _is.DeserializationClassNameNotFoundException catch (_) {
        // If the className is not recognized (e.g., older client receiving
        // data with a new subtype), fall back to deserializing without the
        // className, using the expected type T.
      }
    }

    if (t == _iuahxdsl.AccountInfo) {
      return _iuahxdsl.AccountInfo.fromJson(data) as T;
    }
    if (t == _i308kkdo.AccountRow) {
      return _i308kkdo.AccountRow.fromJson(data) as T;
    }
    if (t == _i3bd5t5f.ApiTokenRow) {
      return _i3bd5t5f.ApiTokenRow.fromJson(data) as T;
    }
    if (t == _imbfgdnh.ClientInfo) {
      return _imbfgdnh.ClientInfo.fromJson(data) as T;
    }
    if (t == _i6iz2je1.ClientRow) {
      return _i6iz2je1.ClientRow.fromJson(data) as T;
    }
    if (t == _itqlx4a0.DeviceSessionRow) {
      return _itqlx4a0.DeviceSessionRow.fromJson(data) as T;
    }
    if (t == _i5nc32gq.DeviceTokens) {
      return _i5nc32gq.DeviceTokens.fromJson(data) as T;
    }
    if (t == _ire2kw1q.FreshSignInRequired) {
      return _ire2kw1q.FreshSignInRequired.fromJson(data) as T;
    }
    if (t == _irqiwgde.InvalidClientRequest) {
      return _irqiwgde.InvalidClientRequest.fromJson(data) as T;
    }
    if (t == _icp4qt0l.NewClientToken) {
      return _icp4qt0l.NewClientToken.fromJson(data) as T;
    }
    if (t == _irb1jzea.TokenNotTraded) {
      return _irb1jzea.TokenNotTraded.fromJson(data) as T;
    }
    if (t == _io66u663.WebSessionRow) {
      return _io66u663.WebSessionRow.fromJson(data) as T;
    }
    if (t == _iwg297a6.ArticleData) {
      return _iwg297a6.ArticleData.fromJson(data) as T;
    }
    if (t == _ide7kfr8.ArticleDigest) {
      return _ide7kfr8.ArticleDigest.fromJson(data) as T;
    }
    if (t == _i26ml8mp.ArticleDigestPage) {
      return _i26ml8mp.ArticleDigestPage.fromJson(data) as T;
    }
    if (t == _i6yybza3.ArticleResult) {
      return _i6yybza3.ArticleResult.fromJson(data) as T;
    }
    if (t == _i79n5yzl.ArticleRow) {
      return _i79n5yzl.ArticleRow.fromJson(data) as T;
    }
    if (t == _iobj7h1t.ArticleUpdate) {
      return _iobj7h1t.ArticleUpdate.fromJson(data) as T;
    }
    if (t == _iotdj5li.InvalidArticleRequest) {
      return _iotdj5li.InvalidArticleRequest.fromJson(data) as T;
    }
    if (t == _i59znhl5.BackupReportData) {
      return _i59znhl5.BackupReportData.fromJson(data) as T;
    }
    if (t == _isi9ttla.BackupReportInfo) {
      return _isi9ttla.BackupReportInfo.fromJson(data) as T;
    }
    if (t == _i1zkdmt8.BackupReportRow) {
      return _i1zkdmt8.BackupReportRow.fromJson(data) as T;
    }
    if (t == _i68db5xv.InvalidBackupReport) {
      return _i68db5xv.InvalidBackupReport.fromJson(data) as T;
    }
    if (t == _i89xfdnn.EmailSendRow) {
      return _i89xfdnn.EmailSendRow.fromJson(data) as T;
    }
    if (t == _ibi4w7kt.EmailVerificationRow) {
      return _ibi4w7kt.EmailVerificationRow.fromJson(data) as T;
    }
    if (t == _inzx4jdp.ExportStatus) {
      return _inzx4jdp.ExportStatus.fromJson(data) as T;
    }
    if (t == _ipx0feh0.AuthorizationRequestRow) {
      return _ipx0feh0.AuthorizationRequestRow.fromJson(data) as T;
    }
    if (t == _ioefv2ws.OauthClientRow) {
      return _ioefv2ws.OauthClientRow.fromJson(data) as T;
    }
    if (t == _i61jef07.AttributesResult) {
      return _i61jef07.AttributesResult.fromJson(data) as T;
    }
    if (t == _i5opvpfz.AttributesUpdate) {
      return _i5opvpfz.AttributesUpdate.fromJson(data) as T;
    }
    if (t == _igaoatkm.ChangePage) {
      return _igaoatkm.ChangePage.fromJson(data) as T;
    }
    if (t == _iu609ebc.ClientUpdateRequired) {
      return _iu609ebc.ClientUpdateRequired.fromJson(data) as T;
    }
    if (t == _ijkl4edi.InvalidAttributesRequest) {
      return _ijkl4edi.InvalidAttributesRequest.fromJson(data) as T;
    }
    if (t == _irlvw18e.InvalidListRequest) {
      return _irlvw18e.InvalidListRequest.fromJson(data) as T;
    }
    if (t == _inf45dli.InvalidSaveRequest) {
      return _inf45dli.InvalidSaveRequest.fromJson(data) as T;
    }
    if (t == _ids5wzwf.InvalidUpdateRequest) {
      return _ids5wzwf.InvalidUpdateRequest.fromJson(data) as T;
    }
    if (t == _irdcztoh.LinkData) {
      return _irdcztoh.LinkData.fromJson(data) as T;
    }
    if (t == _ibkwe0ve.LinkPage) {
      return _ibkwe0ve.LinkPage.fromJson(data) as T;
    }
    if (t == _is5avviz.LinkQuery) {
      return _is5avviz.LinkQuery.fromJson(data) as T;
    }
    if (t == _ir23no55.LinkQuotaExceeded) {
      return _ir23no55.LinkQuotaExceeded.fromJson(data) as T;
    }
    if (t == _ighihfvz.LinkRow) {
      return _ighihfvz.LinkRow.fromJson(data) as T;
    }
    if (t == _ihejzsla.LinkSession) {
      return _ihejzsla.LinkSession.fromJson(data) as T;
    }
    if (t == _iqbaac7h.LinkStateData) {
      return _iqbaac7h.LinkStateData.fromJson(data) as T;
    }
    if (t == _i97uagpf.LinkStatePage) {
      return _i97uagpf.LinkStatePage.fromJson(data) as T;
    }
    if (t == _i5hj171e.SaveOutcome) {
      return _i5hj171e.SaveOutcome.fromJson(data) as T;
    }
    if (t == _ix48g5bk.AuthChallengeRow) {
      return _ix48g5bk.AuthChallengeRow.fromJson(data) as T;
    }
    if (t == _imcv8as1.InvalidPasskeyRequest) {
      return _imcv8as1.InvalidPasskeyRequest.fromJson(data) as T;
    }
    if (t == _ixyfpp1c.InviteRow) {
      return _ixyfpp1c.InviteRow.fromJson(data) as T;
    }
    if (t == _icmrygps.PasskeyInfo) {
      return _icmrygps.PasskeyInfo.fromJson(data) as T;
    }
    if (t == _iif1h9oj.PasskeyRow) {
      return _iif1h9oj.PasskeyRow.fromJson(data) as T;
    }
    if (t == _ilaw0co6.RecoveryCodeRow) {
      return _ilaw0co6.RecoveryCodeRow.fromJson(data) as T;
    }
    if (t == _is.getType<_iuahxdsl.AccountInfo?>()) {
      return (data != null ? _iuahxdsl.AccountInfo.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i308kkdo.AccountRow?>()) {
      return (data != null ? _i308kkdo.AccountRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i3bd5t5f.ApiTokenRow?>()) {
      return (data != null ? _i3bd5t5f.ApiTokenRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_imbfgdnh.ClientInfo?>()) {
      return (data != null ? _imbfgdnh.ClientInfo.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i6iz2je1.ClientRow?>()) {
      return (data != null ? _i6iz2je1.ClientRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_itqlx4a0.DeviceSessionRow?>()) {
      return (data != null ? _itqlx4a0.DeviceSessionRow.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i5nc32gq.DeviceTokens?>()) {
      return (data != null ? _i5nc32gq.DeviceTokens.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ire2kw1q.FreshSignInRequired?>()) {
      return (data != null
              ? _ire2kw1q.FreshSignInRequired.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_irqiwgde.InvalidClientRequest?>()) {
      return (data != null
              ? _irqiwgde.InvalidClientRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_icp4qt0l.NewClientToken?>()) {
      return (data != null ? _icp4qt0l.NewClientToken.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_irb1jzea.TokenNotTraded?>()) {
      return (data != null ? _irb1jzea.TokenNotTraded.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_io66u663.WebSessionRow?>()) {
      return (data != null ? _io66u663.WebSessionRow.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_iwg297a6.ArticleData?>()) {
      return (data != null ? _iwg297a6.ArticleData.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ide7kfr8.ArticleDigest?>()) {
      return (data != null ? _ide7kfr8.ArticleDigest.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i26ml8mp.ArticleDigestPage?>()) {
      return (data != null ? _i26ml8mp.ArticleDigestPage.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i6yybza3.ArticleResult?>()) {
      return (data != null ? _i6yybza3.ArticleResult.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i79n5yzl.ArticleRow?>()) {
      return (data != null ? _i79n5yzl.ArticleRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iobj7h1t.ArticleUpdate?>()) {
      return (data != null ? _iobj7h1t.ArticleUpdate.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_iotdj5li.InvalidArticleRequest?>()) {
      return (data != null
              ? _iotdj5li.InvalidArticleRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_i59znhl5.BackupReportData?>()) {
      return (data != null ? _i59znhl5.BackupReportData.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_isi9ttla.BackupReportInfo?>()) {
      return (data != null ? _isi9ttla.BackupReportInfo.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i1zkdmt8.BackupReportRow?>()) {
      return (data != null ? _i1zkdmt8.BackupReportRow.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i68db5xv.InvalidBackupReport?>()) {
      return (data != null
              ? _i68db5xv.InvalidBackupReport.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_i89xfdnn.EmailSendRow?>()) {
      return (data != null ? _i89xfdnn.EmailSendRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ibi4w7kt.EmailVerificationRow?>()) {
      return (data != null
              ? _ibi4w7kt.EmailVerificationRow.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_inzx4jdp.ExportStatus?>()) {
      return (data != null ? _inzx4jdp.ExportStatus.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ipx0feh0.AuthorizationRequestRow?>()) {
      return (data != null
              ? _ipx0feh0.AuthorizationRequestRow.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_ioefv2ws.OauthClientRow?>()) {
      return (data != null ? _ioefv2ws.OauthClientRow.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i61jef07.AttributesResult?>()) {
      return (data != null ? _i61jef07.AttributesResult.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i5opvpfz.AttributesUpdate?>()) {
      return (data != null ? _i5opvpfz.AttributesUpdate.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_igaoatkm.ChangePage?>()) {
      return (data != null ? _igaoatkm.ChangePage.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iu609ebc.ClientUpdateRequired?>()) {
      return (data != null
              ? _iu609ebc.ClientUpdateRequired.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_ijkl4edi.InvalidAttributesRequest?>()) {
      return (data != null
              ? _ijkl4edi.InvalidAttributesRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_irlvw18e.InvalidListRequest?>()) {
      return (data != null ? _irlvw18e.InvalidListRequest.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_inf45dli.InvalidSaveRequest?>()) {
      return (data != null ? _inf45dli.InvalidSaveRequest.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_ids5wzwf.InvalidUpdateRequest?>()) {
      return (data != null
              ? _ids5wzwf.InvalidUpdateRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_irdcztoh.LinkData?>()) {
      return (data != null ? _irdcztoh.LinkData.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ibkwe0ve.LinkPage?>()) {
      return (data != null ? _ibkwe0ve.LinkPage.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_is5avviz.LinkQuery?>()) {
      return (data != null ? _is5avviz.LinkQuery.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ir23no55.LinkQuotaExceeded?>()) {
      return (data != null ? _ir23no55.LinkQuotaExceeded.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_ighihfvz.LinkRow?>()) {
      return (data != null ? _ighihfvz.LinkRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ihejzsla.LinkSession?>()) {
      return (data != null ? _ihejzsla.LinkSession.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iqbaac7h.LinkStateData?>()) {
      return (data != null ? _iqbaac7h.LinkStateData.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i97uagpf.LinkStatePage?>()) {
      return (data != null ? _i97uagpf.LinkStatePage.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i5hj171e.SaveOutcome?>()) {
      return (data != null ? _i5hj171e.SaveOutcome.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ix48g5bk.AuthChallengeRow?>()) {
      return (data != null ? _ix48g5bk.AuthChallengeRow.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_imcv8as1.InvalidPasskeyRequest?>()) {
      return (data != null
              ? _imcv8as1.InvalidPasskeyRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_ixyfpp1c.InviteRow?>()) {
      return (data != null ? _ixyfpp1c.InviteRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_icmrygps.PasskeyInfo?>()) {
      return (data != null ? _icmrygps.PasskeyInfo.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iif1h9oj.PasskeyRow?>()) {
      return (data != null ? _iif1h9oj.PasskeyRow.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ilaw0co6.RecoveryCodeRow?>()) {
      return (data != null ? _ilaw0co6.RecoveryCodeRow.fromJson(data) : null)
          as T;
    }
    if (t == List<_ide7kfr8.ArticleDigest>) {
      return (data as List)
              .map((e) => deserialize<_ide7kfr8.ArticleDigest>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_iqbaac7h.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_iqbaac7h.LinkStateData>(e))
              .toList()
          as T;
    }
    if (t == List<_irdcztoh.LinkData>) {
      return (data as List)
              .map((e) => deserialize<_irdcztoh.LinkData>(e))
              .toList()
          as T;
    }
    if (t == _is.getType<List<String>?>()) {
      return (data != null
              ? (data as List).map((e) => deserialize<String>(e)).toList()
              : null)
          as T;
    }
    if (t == List<_i6r3d3yh.PasskeyInfo>) {
      return (data as List)
              .map((e) => deserialize<_i6r3d3yh.PasskeyInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_ikshofeo.LinkData>) {
      return (data as List)
              .map((e) => deserialize<_ikshofeo.LinkData>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_iy37ehrk.LinkSession>) {
      return (data as List)
              .map((e) => deserialize<_iy37ehrk.LinkSession>(e))
              .toList()
          as T;
    }
    if (t == List<_iqyrbb21.ClientInfo>) {
      return (data as List)
              .map((e) => deserialize<_iqyrbb21.ClientInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_iavchdxh.BackupReportInfo>) {
      return (data as List)
              .map((e) => deserialize<_iavchdxh.BackupReportInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_iqym6io2.ArticleData>) {
      return (data as List)
              .map((e) => deserialize<_iqym6io2.ArticleData>(e))
              .toList()
          as T;
    }
    if (t == List<_i66s6l4i.ArticleResult>) {
      return (data as List)
              .map((e) => deserialize<_i66s6l4i.ArticleResult>(e))
              .toList()
          as T;
    }
    if (t == List<_ijsvi1da.ArticleUpdate>) {
      return (data as List)
              .map((e) => deserialize<_ijsvi1da.ArticleUpdate>(e))
              .toList()
          as T;
    }
    if (t == List<_ilgttil8.SaveOutcome>) {
      return (data as List)
              .map((e) => deserialize<_ilgttil8.SaveOutcome>(e))
              .toList()
          as T;
    }
    if (t == List<_izo64med.AttributesResult>) {
      return (data as List)
              .map((e) => deserialize<_izo64med.AttributesResult>(e))
              .toList()
          as T;
    }
    if (t == List<_ixnofejf.AttributesUpdate>) {
      return (data as List)
              .map((e) => deserialize<_ixnofejf.AttributesUpdate>(e))
              .toList()
          as T;
    }
    if (t == List<_ind7eirx.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_ind7eirx.LinkStateData>(e))
              .toList()
          as T;
    }
    if (t == _is.getType<List<String>?>()) {
      return (data != null
              ? (data as List).map((e) => deserialize<String>(e)).toList()
              : null)
          as T;
    }
    final modules = deserializationMetadata.modulesForDeserialization(
      t,
      className: rawDataClassName,
    );
    for (final module in modules) {
      try {
        return module.deserialize<T>(data, t);
      } on _is.DeserializationTypeNotFoundException catch (_) {}
    }

    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _iuahxdsl.AccountInfo => 'AccountInfo',
      _i308kkdo.AccountRow => 'AccountRow',
      _i3bd5t5f.ApiTokenRow => 'ApiTokenRow',
      _imbfgdnh.ClientInfo => 'ClientInfo',
      _i6iz2je1.ClientRow => 'ClientRow',
      _itqlx4a0.DeviceSessionRow => 'DeviceSessionRow',
      _i5nc32gq.DeviceTokens => 'DeviceTokens',
      _ire2kw1q.FreshSignInRequired => 'FreshSignInRequired',
      _irqiwgde.InvalidClientRequest => 'InvalidClientRequest',
      _icp4qt0l.NewClientToken => 'NewClientToken',
      _irb1jzea.TokenNotTraded => 'TokenNotTraded',
      _io66u663.WebSessionRow => 'WebSessionRow',
      _iwg297a6.ArticleData => 'ArticleData',
      _ide7kfr8.ArticleDigest => 'ArticleDigest',
      _i26ml8mp.ArticleDigestPage => 'ArticleDigestPage',
      _i6yybza3.ArticleResult => 'ArticleResult',
      _i79n5yzl.ArticleRow => 'ArticleRow',
      _iobj7h1t.ArticleUpdate => 'ArticleUpdate',
      _iotdj5li.InvalidArticleRequest => 'InvalidArticleRequest',
      _i59znhl5.BackupReportData => 'BackupReportData',
      _isi9ttla.BackupReportInfo => 'BackupReportInfo',
      _i1zkdmt8.BackupReportRow => 'BackupReportRow',
      _i68db5xv.InvalidBackupReport => 'InvalidBackupReport',
      _i89xfdnn.EmailSendRow => 'EmailSendRow',
      _ibi4w7kt.EmailVerificationRow => 'EmailVerificationRow',
      _inzx4jdp.ExportStatus => 'ExportStatus',
      _ipx0feh0.AuthorizationRequestRow => 'AuthorizationRequestRow',
      _ioefv2ws.OauthClientRow => 'OauthClientRow',
      _i61jef07.AttributesResult => 'AttributesResult',
      _i5opvpfz.AttributesUpdate => 'AttributesUpdate',
      _igaoatkm.ChangePage => 'ChangePage',
      _iu609ebc.ClientUpdateRequired => 'ClientUpdateRequired',
      _ijkl4edi.InvalidAttributesRequest => 'InvalidAttributesRequest',
      _irlvw18e.InvalidListRequest => 'InvalidListRequest',
      _inf45dli.InvalidSaveRequest => 'InvalidSaveRequest',
      _ids5wzwf.InvalidUpdateRequest => 'InvalidUpdateRequest',
      _irdcztoh.LinkData => 'LinkData',
      _ibkwe0ve.LinkPage => 'LinkPage',
      _is5avviz.LinkQuery => 'LinkQuery',
      _ir23no55.LinkQuotaExceeded => 'LinkQuotaExceeded',
      _ighihfvz.LinkRow => 'LinkRow',
      _ihejzsla.LinkSession => 'LinkSession',
      _iqbaac7h.LinkStateData => 'LinkStateData',
      _i97uagpf.LinkStatePage => 'LinkStatePage',
      _i5hj171e.SaveOutcome => 'SaveOutcome',
      _ix48g5bk.AuthChallengeRow => 'AuthChallengeRow',
      _imcv8as1.InvalidPasskeyRequest => 'InvalidPasskeyRequest',
      _ixyfpp1c.InviteRow => 'InviteRow',
      _icmrygps.PasskeyInfo => 'PasskeyInfo',
      _iif1h9oj.PasskeyRow => 'PasskeyRow',
      _ilaw0co6.RecoveryCodeRow => 'RecoveryCodeRow',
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
      case _iuahxdsl.AccountInfo():
        return 'AccountInfo';
      case _i308kkdo.AccountRow():
        return 'AccountRow';
      case _i3bd5t5f.ApiTokenRow():
        return 'ApiTokenRow';
      case _imbfgdnh.ClientInfo():
        return 'ClientInfo';
      case _i6iz2je1.ClientRow():
        return 'ClientRow';
      case _itqlx4a0.DeviceSessionRow():
        return 'DeviceSessionRow';
      case _i5nc32gq.DeviceTokens():
        return 'DeviceTokens';
      case _ire2kw1q.FreshSignInRequired():
        return 'FreshSignInRequired';
      case _irqiwgde.InvalidClientRequest():
        return 'InvalidClientRequest';
      case _icp4qt0l.NewClientToken():
        return 'NewClientToken';
      case _irb1jzea.TokenNotTraded():
        return 'TokenNotTraded';
      case _io66u663.WebSessionRow():
        return 'WebSessionRow';
      case _iwg297a6.ArticleData():
        return 'ArticleData';
      case _ide7kfr8.ArticleDigest():
        return 'ArticleDigest';
      case _i26ml8mp.ArticleDigestPage():
        return 'ArticleDigestPage';
      case _i6yybza3.ArticleResult():
        return 'ArticleResult';
      case _i79n5yzl.ArticleRow():
        return 'ArticleRow';
      case _iobj7h1t.ArticleUpdate():
        return 'ArticleUpdate';
      case _iotdj5li.InvalidArticleRequest():
        return 'InvalidArticleRequest';
      case _i59znhl5.BackupReportData():
        return 'BackupReportData';
      case _isi9ttla.BackupReportInfo():
        return 'BackupReportInfo';
      case _i1zkdmt8.BackupReportRow():
        return 'BackupReportRow';
      case _i68db5xv.InvalidBackupReport():
        return 'InvalidBackupReport';
      case _i89xfdnn.EmailSendRow():
        return 'EmailSendRow';
      case _ibi4w7kt.EmailVerificationRow():
        return 'EmailVerificationRow';
      case _inzx4jdp.ExportStatus():
        return 'ExportStatus';
      case _ipx0feh0.AuthorizationRequestRow():
        return 'AuthorizationRequestRow';
      case _ioefv2ws.OauthClientRow():
        return 'OauthClientRow';
      case _i61jef07.AttributesResult():
        return 'AttributesResult';
      case _i5opvpfz.AttributesUpdate():
        return 'AttributesUpdate';
      case _igaoatkm.ChangePage():
        return 'ChangePage';
      case _iu609ebc.ClientUpdateRequired():
        return 'ClientUpdateRequired';
      case _ijkl4edi.InvalidAttributesRequest():
        return 'InvalidAttributesRequest';
      case _irlvw18e.InvalidListRequest():
        return 'InvalidListRequest';
      case _inf45dli.InvalidSaveRequest():
        return 'InvalidSaveRequest';
      case _ids5wzwf.InvalidUpdateRequest():
        return 'InvalidUpdateRequest';
      case _irdcztoh.LinkData():
        return 'LinkData';
      case _ibkwe0ve.LinkPage():
        return 'LinkPage';
      case _is5avviz.LinkQuery():
        return 'LinkQuery';
      case _ir23no55.LinkQuotaExceeded():
        return 'LinkQuotaExceeded';
      case _ighihfvz.LinkRow():
        return 'LinkRow';
      case _ihejzsla.LinkSession():
        return 'LinkSession';
      case _iqbaac7h.LinkStateData():
        return 'LinkStateData';
      case _i97uagpf.LinkStatePage():
        return 'LinkStatePage';
      case _i5hj171e.SaveOutcome():
        return 'SaveOutcome';
      case _ix48g5bk.AuthChallengeRow():
        return 'AuthChallengeRow';
      case _imcv8as1.InvalidPasskeyRequest():
        return 'InvalidPasskeyRequest';
      case _ixyfpp1c.InviteRow():
        return 'InviteRow';
      case _icmrygps.PasskeyInfo():
        return 'PasskeyInfo';
      case _iif1h9oj.PasskeyRow():
        return 'PasskeyRow';
      case _ilaw0co6.RecoveryCodeRow():
        return 'RecoveryCodeRow';
    }
    className = _isp.Protocol().getClassNameForObject(data);
    if (className != null) {
      return className.contains('.') ? className : 'serverpod.$className';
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
      return deserialize<_iuahxdsl.AccountInfo>(data['data']);
    }
    if (dataClassName == 'AccountRow') {
      return deserialize<_i308kkdo.AccountRow>(data['data']);
    }
    if (dataClassName == 'ApiTokenRow') {
      return deserialize<_i3bd5t5f.ApiTokenRow>(data['data']);
    }
    if (dataClassName == 'ClientInfo') {
      return deserialize<_imbfgdnh.ClientInfo>(data['data']);
    }
    if (dataClassName == 'ClientRow') {
      return deserialize<_i6iz2je1.ClientRow>(data['data']);
    }
    if (dataClassName == 'DeviceSessionRow') {
      return deserialize<_itqlx4a0.DeviceSessionRow>(data['data']);
    }
    if (dataClassName == 'DeviceTokens') {
      return deserialize<_i5nc32gq.DeviceTokens>(data['data']);
    }
    if (dataClassName == 'FreshSignInRequired') {
      return deserialize<_ire2kw1q.FreshSignInRequired>(data['data']);
    }
    if (dataClassName == 'InvalidClientRequest') {
      return deserialize<_irqiwgde.InvalidClientRequest>(data['data']);
    }
    if (dataClassName == 'NewClientToken') {
      return deserialize<_icp4qt0l.NewClientToken>(data['data']);
    }
    if (dataClassName == 'TokenNotTraded') {
      return deserialize<_irb1jzea.TokenNotTraded>(data['data']);
    }
    if (dataClassName == 'WebSessionRow') {
      return deserialize<_io66u663.WebSessionRow>(data['data']);
    }
    if (dataClassName == 'ArticleData') {
      return deserialize<_iwg297a6.ArticleData>(data['data']);
    }
    if (dataClassName == 'ArticleDigest') {
      return deserialize<_ide7kfr8.ArticleDigest>(data['data']);
    }
    if (dataClassName == 'ArticleDigestPage') {
      return deserialize<_i26ml8mp.ArticleDigestPage>(data['data']);
    }
    if (dataClassName == 'ArticleResult') {
      return deserialize<_i6yybza3.ArticleResult>(data['data']);
    }
    if (dataClassName == 'ArticleRow') {
      return deserialize<_i79n5yzl.ArticleRow>(data['data']);
    }
    if (dataClassName == 'ArticleUpdate') {
      return deserialize<_iobj7h1t.ArticleUpdate>(data['data']);
    }
    if (dataClassName == 'InvalidArticleRequest') {
      return deserialize<_iotdj5li.InvalidArticleRequest>(data['data']);
    }
    if (dataClassName == 'BackupReportData') {
      return deserialize<_i59znhl5.BackupReportData>(data['data']);
    }
    if (dataClassName == 'BackupReportInfo') {
      return deserialize<_isi9ttla.BackupReportInfo>(data['data']);
    }
    if (dataClassName == 'BackupReportRow') {
      return deserialize<_i1zkdmt8.BackupReportRow>(data['data']);
    }
    if (dataClassName == 'InvalidBackupReport') {
      return deserialize<_i68db5xv.InvalidBackupReport>(data['data']);
    }
    if (dataClassName == 'EmailSendRow') {
      return deserialize<_i89xfdnn.EmailSendRow>(data['data']);
    }
    if (dataClassName == 'EmailVerificationRow') {
      return deserialize<_ibi4w7kt.EmailVerificationRow>(data['data']);
    }
    if (dataClassName == 'ExportStatus') {
      return deserialize<_inzx4jdp.ExportStatus>(data['data']);
    }
    if (dataClassName == 'AuthorizationRequestRow') {
      return deserialize<_ipx0feh0.AuthorizationRequestRow>(data['data']);
    }
    if (dataClassName == 'OauthClientRow') {
      return deserialize<_ioefv2ws.OauthClientRow>(data['data']);
    }
    if (dataClassName == 'AttributesResult') {
      return deserialize<_i61jef07.AttributesResult>(data['data']);
    }
    if (dataClassName == 'AttributesUpdate') {
      return deserialize<_i5opvpfz.AttributesUpdate>(data['data']);
    }
    if (dataClassName == 'ChangePage') {
      return deserialize<_igaoatkm.ChangePage>(data['data']);
    }
    if (dataClassName == 'ClientUpdateRequired') {
      return deserialize<_iu609ebc.ClientUpdateRequired>(data['data']);
    }
    if (dataClassName == 'InvalidAttributesRequest') {
      return deserialize<_ijkl4edi.InvalidAttributesRequest>(data['data']);
    }
    if (dataClassName == 'InvalidListRequest') {
      return deserialize<_irlvw18e.InvalidListRequest>(data['data']);
    }
    if (dataClassName == 'InvalidSaveRequest') {
      return deserialize<_inf45dli.InvalidSaveRequest>(data['data']);
    }
    if (dataClassName == 'InvalidUpdateRequest') {
      return deserialize<_ids5wzwf.InvalidUpdateRequest>(data['data']);
    }
    if (dataClassName == 'LinkData') {
      return deserialize<_irdcztoh.LinkData>(data['data']);
    }
    if (dataClassName == 'LinkPage') {
      return deserialize<_ibkwe0ve.LinkPage>(data['data']);
    }
    if (dataClassName == 'LinkQuery') {
      return deserialize<_is5avviz.LinkQuery>(data['data']);
    }
    if (dataClassName == 'LinkQuotaExceeded') {
      return deserialize<_ir23no55.LinkQuotaExceeded>(data['data']);
    }
    if (dataClassName == 'LinkRow') {
      return deserialize<_ighihfvz.LinkRow>(data['data']);
    }
    if (dataClassName == 'LinkSession') {
      return deserialize<_ihejzsla.LinkSession>(data['data']);
    }
    if (dataClassName == 'LinkStateData') {
      return deserialize<_iqbaac7h.LinkStateData>(data['data']);
    }
    if (dataClassName == 'LinkStatePage') {
      return deserialize<_i97uagpf.LinkStatePage>(data['data']);
    }
    if (dataClassName == 'SaveOutcome') {
      return deserialize<_i5hj171e.SaveOutcome>(data['data']);
    }
    if (dataClassName == 'AuthChallengeRow') {
      return deserialize<_ix48g5bk.AuthChallengeRow>(data['data']);
    }
    if (dataClassName == 'InvalidPasskeyRequest') {
      return deserialize<_imcv8as1.InvalidPasskeyRequest>(data['data']);
    }
    if (dataClassName == 'InviteRow') {
      return deserialize<_ixyfpp1c.InviteRow>(data['data']);
    }
    if (dataClassName == 'PasskeyInfo') {
      return deserialize<_icmrygps.PasskeyInfo>(data['data']);
    }
    if (dataClassName == 'PasskeyRow') {
      return deserialize<_iif1h9oj.PasskeyRow>(data['data']);
    }
    if (dataClassName == 'RecoveryCodeRow') {
      return deserialize<_ilaw0co6.RecoveryCodeRow>(data['data']);
    }
    if (dataClassName.startsWith('serverpod.')) {
      return _isp.Protocol().deserializeByClassName({
        ...data,
        'className': dataClassName.substring(10),
      });
    }
    return super.deserializeByClassName(data);
  }

  @override
  _is.Table? getTableForType(Type t) {
    {
      var table = _isp.Protocol().getTableForType(t);
      if (table != null) {
        return table;
      }
    }
    switch (t) {
      case _i308kkdo.AccountRow:
        return _i308kkdo.AccountRow.t;
      case _i3bd5t5f.ApiTokenRow:
        return _i3bd5t5f.ApiTokenRow.t;
      case _i6iz2je1.ClientRow:
        return _i6iz2je1.ClientRow.t;
      case _itqlx4a0.DeviceSessionRow:
        return _itqlx4a0.DeviceSessionRow.t;
      case _io66u663.WebSessionRow:
        return _io66u663.WebSessionRow.t;
      case _i79n5yzl.ArticleRow:
        return _i79n5yzl.ArticleRow.t;
      case _i1zkdmt8.BackupReportRow:
        return _i1zkdmt8.BackupReportRow.t;
      case _i89xfdnn.EmailSendRow:
        return _i89xfdnn.EmailSendRow.t;
      case _ibi4w7kt.EmailVerificationRow:
        return _ibi4w7kt.EmailVerificationRow.t;
      case _ipx0feh0.AuthorizationRequestRow:
        return _ipx0feh0.AuthorizationRequestRow.t;
      case _ioefv2ws.OauthClientRow:
        return _ioefv2ws.OauthClientRow.t;
      case _ighihfvz.LinkRow:
        return _ighihfvz.LinkRow.t;
      case _ix48g5bk.AuthChallengeRow:
        return _ix48g5bk.AuthChallengeRow.t;
      case _ixyfpp1c.InviteRow:
        return _ixyfpp1c.InviteRow.t;
      case _iif1h9oj.PasskeyRow:
        return _iif1h9oj.PasskeyRow.t;
      case _ilaw0co6.RecoveryCodeRow:
        return _ilaw0co6.RecoveryCodeRow.t;
    }
    return null;
  }

  @override
  List<_isp.TableDefinition> getTargetTableDefinitions() =>
      targetTableDefinitions;

  @override
  List<_isp.TableDefinition> getOwnTableDefinitions() => _ownTableDefinitions;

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
      return _isp.Protocol().mapRecordToJson(record);
    } catch (_) {}
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
