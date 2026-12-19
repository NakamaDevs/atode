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
import 'package:atode_client/src/protocol/accounts/client_info.dart'
    as _ic7508e8;
import 'package:atode_client/src/protocol/articles/article_data.dart'
    as _i4y3fvo3;
import 'package:atode_client/src/protocol/articles/article_result.dart'
    as _i2juz95m;
import 'package:atode_client/src/protocol/articles/article_update.dart'
    as _iqz630g0;
import 'package:atode_client/src/protocol/backups/backup_report_info.dart'
    as _iemnl8ow;
import 'package:atode_client/src/protocol/links/attributes_result.dart'
    as _iz5ioleu;
import 'package:atode_client/src/protocol/links/attributes_update.dart'
    as _i00h7h1x;
import 'package:atode_client/src/protocol/links/link_data.dart' as _ihr6x9py;
import 'package:atode_client/src/protocol/links/link_session.dart' as _ir6t6mug;
import 'package:atode_client/src/protocol/links/link_state_data.dart'
    as _i796pnt3;
import 'package:atode_client/src/protocol/links/save_outcome.dart' as _ij47cii7;
import 'package:atode_client/src/protocol/passkeys/passkey_info.dart'
    as _ii38wkd0;
import 'package:serverpod_client/serverpod_client.dart' as _isc;

import 'accounts/account_info.dart' as _iuahxdsl;
import 'accounts/client_info.dart' as _imbfgdnh;
import 'accounts/device_tokens.dart' as _i5nc32gq;
import 'accounts/fresh_sign_in_required.dart' as _ire2kw1q;
import 'accounts/invalid_client_request.dart' as _irqiwgde;
import 'accounts/new_client_token.dart' as _icp4qt0l;
import 'accounts/token_not_traded.dart' as _irb1jzea;
import 'articles/article_data.dart' as _iwg297a6;
import 'articles/article_digest.dart' as _ide7kfr8;
import 'articles/article_digest_page.dart' as _i26ml8mp;
import 'articles/article_result.dart' as _i6yybza3;
import 'articles/article_update.dart' as _iobj7h1t;
import 'articles/invalid_article_request.dart' as _iotdj5li;
import 'backups/backup_report_data.dart' as _i59znhl5;
import 'backups/backup_report_info.dart' as _isi9ttla;
import 'backups/invalid_backup_report.dart' as _i68db5xv;
import 'exports/export_status.dart' as _inzx4jdp;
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
import 'links/link_session.dart' as _ihejzsla;
import 'links/link_state_data.dart' as _iqbaac7h;
import 'links/link_state_page.dart' as _i97uagpf;
import 'links/save_outcome.dart' as _i5hj171e;
import 'passkeys/invalid_passkey_request.dart' as _imcv8as1;
import 'passkeys/passkey_info.dart' as _icmrygps;
export 'accounts/account_info.dart';
export 'accounts/client_info.dart';
export 'accounts/device_tokens.dart';
export 'accounts/fresh_sign_in_required.dart';
export 'accounts/invalid_client_request.dart';
export 'accounts/new_client_token.dart';
export 'accounts/token_not_traded.dart';
export 'articles/article_data.dart';
export 'articles/article_digest.dart';
export 'articles/article_digest_page.dart';
export 'articles/article_result.dart';
export 'articles/article_update.dart';
export 'articles/invalid_article_request.dart';
export 'backups/backup_report_data.dart';
export 'backups/backup_report_info.dart';
export 'backups/invalid_backup_report.dart';
export 'exports/export_status.dart';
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
export 'links/link_session.dart';
export 'links/link_state_data.dart';
export 'links/link_state_page.dart';
export 'links/save_outcome.dart';
export 'passkeys/invalid_passkey_request.dart';
export 'passkeys/passkey_info.dart';
export 'client.dart';

class Protocol extends _isc.SerializationManager
    implements _isc.ProtocolDeserializationProvider {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

  @override
  _isc.ProtocolDeserialization get deserializationMetadata =>
      _isc.ProtocolDeserialization.cached(
        this,
        types: const [
          _isc.getType<_iuahxdsl.AccountInfo>,
          _isc.getType<_imbfgdnh.ClientInfo>,
          _isc.getType<_i5nc32gq.DeviceTokens>,
          _isc.getType<_ire2kw1q.FreshSignInRequired>,
          _isc.getType<_irqiwgde.InvalidClientRequest>,
          _isc.getType<_icp4qt0l.NewClientToken>,
          _isc.getType<_irb1jzea.TokenNotTraded>,
          _isc.getType<_iwg297a6.ArticleData>,
          _isc.getType<_ide7kfr8.ArticleDigest>,
          _isc.getType<_i26ml8mp.ArticleDigestPage>,
          _isc.getType<_i6yybza3.ArticleResult>,
          _isc.getType<_iobj7h1t.ArticleUpdate>,
          _isc.getType<_iotdj5li.InvalidArticleRequest>,
          _isc.getType<_i59znhl5.BackupReportData>,
          _isc.getType<_isi9ttla.BackupReportInfo>,
          _isc.getType<_i68db5xv.InvalidBackupReport>,
          _isc.getType<_inzx4jdp.ExportStatus>,
          _isc.getType<_i61jef07.AttributesResult>,
          _isc.getType<_i5opvpfz.AttributesUpdate>,
          _isc.getType<_igaoatkm.ChangePage>,
          _isc.getType<_iu609ebc.ClientUpdateRequired>,
          _isc.getType<_ijkl4edi.InvalidAttributesRequest>,
          _isc.getType<_irlvw18e.InvalidListRequest>,
          _isc.getType<_inf45dli.InvalidSaveRequest>,
          _isc.getType<_ids5wzwf.InvalidUpdateRequest>,
          _isc.getType<_irdcztoh.LinkData>,
          _isc.getType<_ibkwe0ve.LinkPage>,
          _isc.getType<_is5avviz.LinkQuery>,
          _isc.getType<_ir23no55.LinkQuotaExceeded>,
          _isc.getType<_ihejzsla.LinkSession>,
          _isc.getType<_iqbaac7h.LinkStateData>,
          _isc.getType<_i97uagpf.LinkStatePage>,
          _isc.getType<_i5hj171e.SaveOutcome>,
          _isc.getType<_imcv8as1.InvalidPasskeyRequest>,
          _isc.getType<_icmrygps.PasskeyInfo>,
          _isc.getType<_iuahxdsl.AccountInfo?>,
          _isc.getType<_imbfgdnh.ClientInfo?>,
          _isc.getType<_i5nc32gq.DeviceTokens?>,
          _isc.getType<_ire2kw1q.FreshSignInRequired?>,
          _isc.getType<_irqiwgde.InvalidClientRequest?>,
          _isc.getType<_icp4qt0l.NewClientToken?>,
          _isc.getType<_irb1jzea.TokenNotTraded?>,
          _isc.getType<_iwg297a6.ArticleData?>,
          _isc.getType<_ide7kfr8.ArticleDigest?>,
          _isc.getType<_i26ml8mp.ArticleDigestPage?>,
          _isc.getType<_i6yybza3.ArticleResult?>,
          _isc.getType<_iobj7h1t.ArticleUpdate?>,
          _isc.getType<_iotdj5li.InvalidArticleRequest?>,
          _isc.getType<_i59znhl5.BackupReportData?>,
          _isc.getType<_isi9ttla.BackupReportInfo?>,
          _isc.getType<_i68db5xv.InvalidBackupReport?>,
          _isc.getType<_inzx4jdp.ExportStatus?>,
          _isc.getType<_i61jef07.AttributesResult?>,
          _isc.getType<_i5opvpfz.AttributesUpdate?>,
          _isc.getType<_igaoatkm.ChangePage?>,
          _isc.getType<_iu609ebc.ClientUpdateRequired?>,
          _isc.getType<_ijkl4edi.InvalidAttributesRequest?>,
          _isc.getType<_irlvw18e.InvalidListRequest?>,
          _isc.getType<_inf45dli.InvalidSaveRequest?>,
          _isc.getType<_ids5wzwf.InvalidUpdateRequest?>,
          _isc.getType<_irdcztoh.LinkData?>,
          _isc.getType<_ibkwe0ve.LinkPage?>,
          _isc.getType<_is5avviz.LinkQuery?>,
          _isc.getType<_ir23no55.LinkQuotaExceeded?>,
          _isc.getType<_ihejzsla.LinkSession?>,
          _isc.getType<_iqbaac7h.LinkStateData?>,
          _isc.getType<_i97uagpf.LinkStatePage?>,
          _isc.getType<_i5hj171e.SaveOutcome?>,
          _isc.getType<_imcv8as1.InvalidPasskeyRequest?>,
          _isc.getType<_icmrygps.PasskeyInfo?>,
          _isc.getType<List<_ide7kfr8.ArticleDigest>>,
          _isc.getType<List<_iqbaac7h.LinkStateData>>,
          _isc.getType<List<String>>,
          _isc.getType<List<_irdcztoh.LinkData>>,
          _isc.getType<List<String>?>,
          _isc.getType<List<_ii38wkd0.PasskeyInfo>>,
          _isc.getType<List<_ihr6x9py.LinkData>>,
          _isc.getType<List<String>>,
          _isc.getType<List<_ir6t6mug.LinkSession>>,
          _isc.getType<List<_ic7508e8.ClientInfo>>,
          _isc.getType<List<_iemnl8ow.BackupReportInfo>>,
          _isc.getType<List<_i4y3fvo3.ArticleData>>,
          _isc.getType<List<_i2juz95m.ArticleResult>>,
          _isc.getType<List<_iqz630g0.ArticleUpdate>>,
          _isc.getType<List<_ij47cii7.SaveOutcome>>,
          _isc.getType<List<_iz5ioleu.AttributesResult>>,
          _isc.getType<List<_i00h7h1x.AttributesUpdate>>,
          _isc.getType<List<_i796pnt3.LinkStateData>>,
          _isc.getType<List<String>?>,
        ],
        modules: const [],
        classNames: const [
          'AccountInfo',
          'ClientInfo',
          'DeviceTokens',
          'FreshSignInRequired',
          'InvalidClientRequest',
          'NewClientToken',
          'TokenNotTraded',
          'ArticleData',
          'ArticleDigest',
          'ArticleDigestPage',
          'ArticleResult',
          'ArticleUpdate',
          'InvalidArticleRequest',
          'BackupReportData',
          'BackupReportInfo',
          'InvalidBackupReport',
          'ExportStatus',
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
          'LinkSession',
          'LinkStateData',
          'LinkStatePage',
          'SaveOutcome',
          'InvalidPasskeyRequest',
          'PasskeyInfo',
        ],
      );

  static String? getClassNameFromObjectJson(dynamic data) =>
      _isc.ProtocolDeserialization.readClassName(data);

  @override
  T deserialize<T>(dynamic data, [Type? t]) {
    t ??= T;
    final rawDataClassName = _isc.ProtocolDeserialization.readClassName(data);
    final dataClassName = rawDataClassName;
    if (dataClassName != null && dataClassName != getClassNameForType(t)) {
      try {
        return deserializeByClassName({
          'className': dataClassName,
          'data': data,
        });
      } on _isc.DeserializationClassNameNotFoundException catch (_) {
        // If the className is not recognized (e.g., older client receiving
        // data with a new subtype), fall back to deserializing without the
        // className, using the expected type T.
      }
    }

    if (t == _iuahxdsl.AccountInfo) {
      return _iuahxdsl.AccountInfo.fromJson(data) as T;
    }
    if (t == _imbfgdnh.ClientInfo) {
      return _imbfgdnh.ClientInfo.fromJson(data) as T;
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
    if (t == _i68db5xv.InvalidBackupReport) {
      return _i68db5xv.InvalidBackupReport.fromJson(data) as T;
    }
    if (t == _inzx4jdp.ExportStatus) {
      return _inzx4jdp.ExportStatus.fromJson(data) as T;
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
    if (t == _imcv8as1.InvalidPasskeyRequest) {
      return _imcv8as1.InvalidPasskeyRequest.fromJson(data) as T;
    }
    if (t == _icmrygps.PasskeyInfo) {
      return _icmrygps.PasskeyInfo.fromJson(data) as T;
    }
    if (t == _isc.getType<_iuahxdsl.AccountInfo?>()) {
      return (data != null ? _iuahxdsl.AccountInfo.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_imbfgdnh.ClientInfo?>()) {
      return (data != null ? _imbfgdnh.ClientInfo.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_i5nc32gq.DeviceTokens?>()) {
      return (data != null ? _i5nc32gq.DeviceTokens.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_ire2kw1q.FreshSignInRequired?>()) {
      return (data != null
              ? _ire2kw1q.FreshSignInRequired.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_irqiwgde.InvalidClientRequest?>()) {
      return (data != null
              ? _irqiwgde.InvalidClientRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_icp4qt0l.NewClientToken?>()) {
      return (data != null ? _icp4qt0l.NewClientToken.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_irb1jzea.TokenNotTraded?>()) {
      return (data != null ? _irb1jzea.TokenNotTraded.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_iwg297a6.ArticleData?>()) {
      return (data != null ? _iwg297a6.ArticleData.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_ide7kfr8.ArticleDigest?>()) {
      return (data != null ? _ide7kfr8.ArticleDigest.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_i26ml8mp.ArticleDigestPage?>()) {
      return (data != null ? _i26ml8mp.ArticleDigestPage.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_i6yybza3.ArticleResult?>()) {
      return (data != null ? _i6yybza3.ArticleResult.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_iobj7h1t.ArticleUpdate?>()) {
      return (data != null ? _iobj7h1t.ArticleUpdate.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_iotdj5li.InvalidArticleRequest?>()) {
      return (data != null
              ? _iotdj5li.InvalidArticleRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_i59znhl5.BackupReportData?>()) {
      return (data != null ? _i59znhl5.BackupReportData.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_isi9ttla.BackupReportInfo?>()) {
      return (data != null ? _isi9ttla.BackupReportInfo.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_i68db5xv.InvalidBackupReport?>()) {
      return (data != null
              ? _i68db5xv.InvalidBackupReport.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_inzx4jdp.ExportStatus?>()) {
      return (data != null ? _inzx4jdp.ExportStatus.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_i61jef07.AttributesResult?>()) {
      return (data != null ? _i61jef07.AttributesResult.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_i5opvpfz.AttributesUpdate?>()) {
      return (data != null ? _i5opvpfz.AttributesUpdate.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_igaoatkm.ChangePage?>()) {
      return (data != null ? _igaoatkm.ChangePage.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_iu609ebc.ClientUpdateRequired?>()) {
      return (data != null
              ? _iu609ebc.ClientUpdateRequired.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_ijkl4edi.InvalidAttributesRequest?>()) {
      return (data != null
              ? _ijkl4edi.InvalidAttributesRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_irlvw18e.InvalidListRequest?>()) {
      return (data != null ? _irlvw18e.InvalidListRequest.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_inf45dli.InvalidSaveRequest?>()) {
      return (data != null ? _inf45dli.InvalidSaveRequest.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_ids5wzwf.InvalidUpdateRequest?>()) {
      return (data != null
              ? _ids5wzwf.InvalidUpdateRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_irdcztoh.LinkData?>()) {
      return (data != null ? _irdcztoh.LinkData.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_ibkwe0ve.LinkPage?>()) {
      return (data != null ? _ibkwe0ve.LinkPage.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_is5avviz.LinkQuery?>()) {
      return (data != null ? _is5avviz.LinkQuery.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_ir23no55.LinkQuotaExceeded?>()) {
      return (data != null ? _ir23no55.LinkQuotaExceeded.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_ihejzsla.LinkSession?>()) {
      return (data != null ? _ihejzsla.LinkSession.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_iqbaac7h.LinkStateData?>()) {
      return (data != null ? _iqbaac7h.LinkStateData.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_i97uagpf.LinkStatePage?>()) {
      return (data != null ? _i97uagpf.LinkStatePage.fromJson(data) : null)
          as T;
    }
    if (t == _isc.getType<_i5hj171e.SaveOutcome?>()) {
      return (data != null ? _i5hj171e.SaveOutcome.fromJson(data) : null) as T;
    }
    if (t == _isc.getType<_imcv8as1.InvalidPasskeyRequest?>()) {
      return (data != null
              ? _imcv8as1.InvalidPasskeyRequest.fromJson(data)
              : null)
          as T;
    }
    if (t == _isc.getType<_icmrygps.PasskeyInfo?>()) {
      return (data != null ? _icmrygps.PasskeyInfo.fromJson(data) : null) as T;
    }
    if (t == List<_ide7kfr8.ArticleDigest>) {
      return (data as List)
              .map((e) => deserialize<_ide7kfr8.ArticleDigest>(e))
              .toList()
          as T;
    }
    if (t == List<_iqbaac7h.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_iqbaac7h.LinkStateData>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_irdcztoh.LinkData>) {
      return (data as List)
              .map((e) => deserialize<_irdcztoh.LinkData>(e))
              .toList()
          as T;
    }
    if (t == _isc.getType<List<String>?>()) {
      return (data != null
              ? (data as List).map((e) => deserialize<String>(e)).toList()
              : null)
          as T;
    }
    if (t == List<_ii38wkd0.PasskeyInfo>) {
      return (data as List)
              .map((e) => deserialize<_ii38wkd0.PasskeyInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_ihr6x9py.LinkData>) {
      return (data as List)
              .map((e) => deserialize<_ihr6x9py.LinkData>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_ir6t6mug.LinkSession>) {
      return (data as List)
              .map((e) => deserialize<_ir6t6mug.LinkSession>(e))
              .toList()
          as T;
    }
    if (t == List<_ic7508e8.ClientInfo>) {
      return (data as List)
              .map((e) => deserialize<_ic7508e8.ClientInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_iemnl8ow.BackupReportInfo>) {
      return (data as List)
              .map((e) => deserialize<_iemnl8ow.BackupReportInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_i4y3fvo3.ArticleData>) {
      return (data as List)
              .map((e) => deserialize<_i4y3fvo3.ArticleData>(e))
              .toList()
          as T;
    }
    if (t == List<_i2juz95m.ArticleResult>) {
      return (data as List)
              .map((e) => deserialize<_i2juz95m.ArticleResult>(e))
              .toList()
          as T;
    }
    if (t == List<_iqz630g0.ArticleUpdate>) {
      return (data as List)
              .map((e) => deserialize<_iqz630g0.ArticleUpdate>(e))
              .toList()
          as T;
    }
    if (t == List<_ij47cii7.SaveOutcome>) {
      return (data as List)
              .map((e) => deserialize<_ij47cii7.SaveOutcome>(e))
              .toList()
          as T;
    }
    if (t == List<_iz5ioleu.AttributesResult>) {
      return (data as List)
              .map((e) => deserialize<_iz5ioleu.AttributesResult>(e))
              .toList()
          as T;
    }
    if (t == List<_i00h7h1x.AttributesUpdate>) {
      return (data as List)
              .map((e) => deserialize<_i00h7h1x.AttributesUpdate>(e))
              .toList()
          as T;
    }
    if (t == List<_i796pnt3.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_i796pnt3.LinkStateData>(e))
              .toList()
          as T;
    }
    if (t == _isc.getType<List<String>?>()) {
      return (data != null
              ? (data as List).map((e) => deserialize<String>(e)).toList()
              : null)
          as T;
    }
    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _iuahxdsl.AccountInfo => 'AccountInfo',
      _imbfgdnh.ClientInfo => 'ClientInfo',
      _i5nc32gq.DeviceTokens => 'DeviceTokens',
      _ire2kw1q.FreshSignInRequired => 'FreshSignInRequired',
      _irqiwgde.InvalidClientRequest => 'InvalidClientRequest',
      _icp4qt0l.NewClientToken => 'NewClientToken',
      _irb1jzea.TokenNotTraded => 'TokenNotTraded',
      _iwg297a6.ArticleData => 'ArticleData',
      _ide7kfr8.ArticleDigest => 'ArticleDigest',
      _i26ml8mp.ArticleDigestPage => 'ArticleDigestPage',
      _i6yybza3.ArticleResult => 'ArticleResult',
      _iobj7h1t.ArticleUpdate => 'ArticleUpdate',
      _iotdj5li.InvalidArticleRequest => 'InvalidArticleRequest',
      _i59znhl5.BackupReportData => 'BackupReportData',
      _isi9ttla.BackupReportInfo => 'BackupReportInfo',
      _i68db5xv.InvalidBackupReport => 'InvalidBackupReport',
      _inzx4jdp.ExportStatus => 'ExportStatus',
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
      _ihejzsla.LinkSession => 'LinkSession',
      _iqbaac7h.LinkStateData => 'LinkStateData',
      _i97uagpf.LinkStatePage => 'LinkStatePage',
      _i5hj171e.SaveOutcome => 'SaveOutcome',
      _imcv8as1.InvalidPasskeyRequest => 'InvalidPasskeyRequest',
      _icmrygps.PasskeyInfo => 'PasskeyInfo',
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
      case _imbfgdnh.ClientInfo():
        return 'ClientInfo';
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
      case _iwg297a6.ArticleData():
        return 'ArticleData';
      case _ide7kfr8.ArticleDigest():
        return 'ArticleDigest';
      case _i26ml8mp.ArticleDigestPage():
        return 'ArticleDigestPage';
      case _i6yybza3.ArticleResult():
        return 'ArticleResult';
      case _iobj7h1t.ArticleUpdate():
        return 'ArticleUpdate';
      case _iotdj5li.InvalidArticleRequest():
        return 'InvalidArticleRequest';
      case _i59znhl5.BackupReportData():
        return 'BackupReportData';
      case _isi9ttla.BackupReportInfo():
        return 'BackupReportInfo';
      case _i68db5xv.InvalidBackupReport():
        return 'InvalidBackupReport';
      case _inzx4jdp.ExportStatus():
        return 'ExportStatus';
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
      case _ihejzsla.LinkSession():
        return 'LinkSession';
      case _iqbaac7h.LinkStateData():
        return 'LinkStateData';
      case _i97uagpf.LinkStatePage():
        return 'LinkStatePage';
      case _i5hj171e.SaveOutcome():
        return 'SaveOutcome';
      case _imcv8as1.InvalidPasskeyRequest():
        return 'InvalidPasskeyRequest';
      case _icmrygps.PasskeyInfo():
        return 'PasskeyInfo';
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
    if (dataClassName == 'ClientInfo') {
      return deserialize<_imbfgdnh.ClientInfo>(data['data']);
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
    if (dataClassName == 'InvalidBackupReport') {
      return deserialize<_i68db5xv.InvalidBackupReport>(data['data']);
    }
    if (dataClassName == 'ExportStatus') {
      return deserialize<_inzx4jdp.ExportStatus>(data['data']);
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
    if (dataClassName == 'InvalidPasskeyRequest') {
      return deserialize<_imcv8as1.InvalidPasskeyRequest>(data['data']);
    }
    if (dataClassName == 'PasskeyInfo') {
      return deserialize<_icmrygps.PasskeyInfo>(data['data']);
    }
    return super.deserializeByClassName(data);
  }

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
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
