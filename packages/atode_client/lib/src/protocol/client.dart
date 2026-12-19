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
import 'dart:async' as _ida;

import 'package:atode_client/src/protocol/accounts/account_info.dart'
    as _inn27nzm;
import 'package:atode_client/src/protocol/accounts/client_info.dart'
    as _ic7508e8;
import 'package:atode_client/src/protocol/accounts/device_tokens.dart'
    as _iydaifav;
import 'package:atode_client/src/protocol/accounts/new_client_token.dart'
    as _iuibmyd4;
import 'package:atode_client/src/protocol/articles/article_data.dart'
    as _i4y3fvo3;
import 'package:atode_client/src/protocol/articles/article_digest_page.dart'
    as _ijrr7su3;
import 'package:atode_client/src/protocol/articles/article_result.dart'
    as _i2juz95m;
import 'package:atode_client/src/protocol/articles/article_update.dart'
    as _iqz630g0;
import 'package:atode_client/src/protocol/backups/backup_report_data.dart'
    as _ic8kn6qa;
import 'package:atode_client/src/protocol/backups/backup_report_info.dart'
    as _iemnl8ow;
import 'package:atode_client/src/protocol/exports/export_status.dart'
    as _ifmtlygx;
import 'package:atode_client/src/protocol/links/attributes_result.dart'
    as _iz5ioleu;
import 'package:atode_client/src/protocol/links/attributes_update.dart'
    as _i00h7h1x;
import 'package:atode_client/src/protocol/links/change_page.dart' as _iq04zb5p;
import 'package:atode_client/src/protocol/links/link_data.dart' as _ihr6x9py;
import 'package:atode_client/src/protocol/links/link_page.dart' as _imxvqyh1;
import 'package:atode_client/src/protocol/links/link_query.dart' as _ivukn1wk;
import 'package:atode_client/src/protocol/links/link_session.dart' as _ir6t6mug;
import 'package:atode_client/src/protocol/links/link_state_data.dart'
    as _i796pnt3;
import 'package:atode_client/src/protocol/links/link_state_page.dart'
    as _iplzzf2v;
import 'package:atode_client/src/protocol/links/save_outcome.dart' as _ij47cii7;
import 'package:atode_client/src/protocol/passkeys/passkey_info.dart'
    as _ii38wkd0;
import 'package:http/http.dart' as _i85jenna;
import 'package:serverpod_client/serverpod_client.dart' as _isc;

import 'protocol.dart' as _il2as5qe;

/// The web app's view of the signed-in account (M8-AC13 to AC16).
///
/// It reads the `atode_session` cookie, not a bearer token, so the web app
/// never holds a token in JavaScript. Every call also needs an `Origin`
/// header equal to the server's public origin.
/// {@category Endpoint}
class EndpointAccount extends _isc.EndpointRef {
  EndpointAccount(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'account';

  /// The GitHub login of the signed-in account.
  _ida.Future<_inn27nzm.AccountInfo> me() =>
      caller.callServerEndpoint<_inn27nzm.AccountInfo>('account', 'me', {});

  /// The account's passkeys, oldest first (GH53-AC15). Never a key or a
  /// credential ID.
  _ida.Future<List<_ii38wkd0.PasskeyInfo>> listPasskeys() =>
      caller.callServerEndpoint<List<_ii38wkd0.PasskeyInfo>>(
        'account',
        'listPasskeys',
        {},
      );

  /// Gives the passkey [passkeyId] the name [label].
  ///
  /// Throws [InvalidPasskeyRequest] for a bad label or a passkey of
  /// another account.
  _ida.Future<_ii38wkd0.PasskeyInfo> renamePasskey(
    _isc.UuidValue passkeyId,
    String label,
  ) => caller.callServerEndpoint<_ii38wkd0.PasskeyInfo>(
    'account',
    'renamePasskey',
    {'passkeyId': passkeyId, 'label': label},
  );

  /// Deletes the passkey [passkeyId].
  ///
  /// Throws [InvalidPasskeyRequest] for the last passkey of an account
  /// that has no GitHub sign-in, or a passkey of another account.
  _ida.Future<void> deletePasskey(_isc.UuidValue passkeyId) =>
      caller.callServerEndpoint<void>('account', 'deletePasskey', {
        'passkeyId': passkeyId,
      });

  /// Makes a new recovery code and ends the old one (GH53-AC17). The
  /// server shows the code only here, once.
  _ida.Future<String> newRecoveryCode() =>
      caller.callServerEndpoint<String>('account', 'newRecoveryCode', {});

  /// The newest links of the account, archived ones included, newest
  /// `savedAt` first, at most [limit] (M10-AC6).
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  _ida.Future<List<_ihr6x9py.LinkData>> recentLinks(int limit) =>
      caller.callServerEndpoint<List<_ihr6x9py.LinkData>>(
        'account',
        'recentLinks',
        {'limit': limit},
      );

  /// The archived links of the account that are not deleted, in the order
  /// of [recentLinks], from [offset], at most [limit] (GH69-AC3).
  ///
  /// Throws [InvalidListRequest] when [offset] is below 0 or [limit] is
  /// not between 1 and [LinkEndpoint.maxListLimit].
  _ida.Future<List<_ihr6x9py.LinkData>> archivedLinks(int offset, int limit) =>
      caller.callServerEndpoint<List<_ihr6x9py.LinkData>>(
        'account',
        'archivedLinks',
        {'offset': offset, 'limit': limit},
      );

  /// One page of the archived links of the account that are not deleted,
  /// newest archive first, at most [limit] (GH69-AC18). A null [cursor]
  /// starts at the first page; pass the cursor of a page to read the next
  /// one. A delete between two pages skips no row.
  ///
  /// Throws [InvalidListRequest] when [cursor] is not a cursor of this
  /// method, or when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  _ida.Future<_imxvqyh1.LinkPage> archivedPage(String? cursor, int limit) =>
      caller.callServerEndpoint<_imxvqyh1.LinkPage>('account', 'archivedPage', {
        'cursor': cursor,
        'limit': limit,
      });

  /// One page of the live links of the account that match [query], as
  /// `link.find` gives it, for the search of the web app (GH99-AC1). A null
  /// [cursor] reads the first page; pass the cursor of a page to read the
  /// next one. The cursors work in `link.find` too (GH99-AC2).
  ///
  /// Throws [InvalidListRequest] when `link.find` would (GH99-AC3).
  _ida.Future<_iplzzf2v.LinkStatePage> findLinks(
    _ivukn1wk.LinkQuery query,
    int limit, {
    String? cursor,
  }) => caller.callServerEndpoint<_iplzzf2v.LinkStatePage>(
    'account',
    'findLinks',
    {'query': query, 'limit': limit, 'cursor': cursor},
  );

  /// Deletes the archived links of [normalizedUrls]: each gets a tombstone
  /// that the other clients receive at their next sync (GH69-AC4). A key
  /// of a missing, live, or deleted link is skipped. Returns the deleted
  /// keys. Nothing runs SQL `DELETE`.
  ///
  /// Throws [InvalidUpdateRequest], and deletes nothing, when there are
  /// more than [LinkEndpoint.maxUpdateBatch] keys (GH69-AC5).
  _ida.Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls) =>
      caller.callServerEndpoint<List<String>>(
        'account',
        'deleteArchivedLinks',
        {'normalizedUrls': normalizedUrls},
      );

  /// The sessions of the account, newest first, at most [limit]
  /// (GH109-AC19). A session is the live links with one tag
  /// `session:<name>`.
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  _ida.Future<List<_ir6t6mug.LinkSession>> listSessions(int limit) =>
      caller.callServerEndpoint<List<_ir6t6mug.LinkSession>>(
        'account',
        'listSessions',
        {'limit': limit},
      );

  /// Gives the session [tag] the name [name], in each of its links
  /// (GH109-AC20). Returns the number of links.
  ///
  /// Throws [InvalidUpdateRequest], and changes nothing, for a bad name, a
  /// name that another session has, or a session with no link.
  _ida.Future<int> renameSession(String tag, String name) =>
      caller.callServerEndpoint<int>('account', 'renameSession', {
        'tag': tag,
        'name': name,
      });

  /// Removes the tag [tag] of a session from its links (GH109-AC21). The
  /// links stay. Returns their number.
  ///
  /// Throws [InvalidUpdateRequest] for a session with no link, and for a
  /// tag that is not a session.
  _ida.Future<int> removeSession(String tag) =>
      caller.callServerEndpoint<int>('account', 'removeSession', {'tag': tag});

  /// The account's clients, oldest first. Never a token or a hash.
  _ida.Future<List<_ic7508e8.ClientInfo>> listClients() =>
      caller.callServerEndpoint<List<_ic7508e8.ClientInfo>>(
        'account',
        'listClients',
        {},
      );

  /// The last backup report of each client of the account that is not
  /// revoked, in the order of the clients (GH71-AC13).
  _ida.Future<List<_iemnl8ow.BackupReportInfo>> listBackupReports() =>
      caller.callServerEndpoint<List<_iemnl8ow.BackupReportInfo>>(
        'account',
        'listBackupReports',
        {},
      );

  /// Creates a client with [label] and returns its token, once.
  _ida.Future<_iuibmyd4.NewClientToken> createClient(String label) =>
      caller.callServerEndpoint<_iuibmyd4.NewClientToken>(
        'account',
        'createClient',
        {'label': label},
      );

  /// Revokes every token of the client [clientId] and returns a new one,
  /// once.
  _ida.Future<_iuibmyd4.NewClientToken> rotateToken(_isc.UuidValue clientId) =>
      caller.callServerEndpoint<_iuibmyd4.NewClientToken>(
        'account',
        'rotateToken',
        {'clientId': clientId},
      );

  /// Revokes the client [clientId] and all its tokens.
  _ida.Future<void> revokeClient(_isc.UuidValue clientId) =>
      caller.callServerEndpoint<void>('account', 'revokeClient', {
        'clientId': clientId,
      });

  /// Starts an export of all data of the account (GH-106), or returns the
  /// state of the one that runs. `POST /account/export` sends the file.
  ///
  /// Throws [InvalidClientRequest] when the server runs too many exports.
  _ida.Future<_ifmtlygx.ExportStatus> startExport() => caller
      .callServerEndpoint<_ifmtlygx.ExportStatus>('account', 'startExport', {});

  /// The state of the export of the account.
  _ida.Future<_ifmtlygx.ExportStatus> exportStatus() =>
      caller.callServerEndpoint<_ifmtlygx.ExportStatus>(
        'account',
        'exportStatus',
        {},
      );

  /// Ends this session.
  _ida.Future<void> signOut() =>
      caller.callServerEndpoint<void>('account', 'signOut', {});

  /// Deletes the account of this session and all its data at once
  /// (`account_deletion.dart`). The person confirms with [confirmation]:
  /// the account name that [me] gives, the display name or else the
  /// GitHub login, with no space around it.
  ///
  /// Only the web session can delete: a device token cannot, so a lost
  /// token or a tool with a token cannot delete the account.
  ///
  /// Throws [FreshSignInRequired] when the session began more than
  /// [freshSignInLimit] ago (GH105-AC6), and [InvalidClientRequest] when
  /// [confirmation] is not the name, or when the account holds the server's
  /// own token.
  _ida.Future<void> deleteAccount(String confirmation) =>
      caller.callServerEndpoint<void>('account', 'deleteAccount', {
        'confirmation': confirmation,
      });
}

/// The calls that give a device its token pair (GH-54).
///
/// The token is a parameter in the body of the POST, never in the URL, and
/// not in the `Authorization` header: a refresh token is not a bearer
/// token. So each call passes the M9 failure limit here (GH54-AC9).
/// {@category Endpoint}
class EndpointDevice extends _isc.EndpointRef {
  EndpointDevice(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'device';

  /// Trades the `atode_` token [token] of a client for its first pair, one
  /// time. The `atode_` token stops working.
  ///
  /// Throws [NotAuthorizedException] (401) when the server refuses it, and
  /// [TokenNotTraded] for the server's own token, which the client keeps.
  _ida.Future<_iydaifav.DeviceTokens> start(String token) =>
      caller.callServerEndpoint<_iydaifav.DeviceTokens>('device', 'start', {
        'token': token,
      });

  /// Trades the refresh token [token] for the next pair. The pair before
  /// stops working. A refresh token works one time: a second use signs the
  /// device out.
  ///
  /// Throws [NotAuthorizedException] (401) when the server refuses it.
  _ida.Future<_iydaifav.DeviceTokens> refresh(String token) =>
      caller.callServerEndpoint<_iydaifav.DeviceTokens>('device', 'refresh', {
        'token': token,
      });
}

/// Reads and writes the article text of the links of the token's account
/// (GH-41 step 3, Decision 11). Every call needs an API token. An article
/// write changes no link row, so it is not in the sync feed (Decision 10).
/// {@category Endpoint}
class EndpointArticle extends _isc.EndpointRef {
  EndpointArticle(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'article';

  /// The article of the live link [normalizedUrl], or null.
  _ida.Future<_i4y3fvo3.ArticleData?> read(String normalizedUrl) =>
      caller.callServerEndpoint<_i4y3fvo3.ArticleData?>('article', 'read', {
        'normalizedUrl': normalizedUrl,
      });

  /// The articles of the live links [normalizedUrls] that have one, in
  /// request order. Throws [InvalidArticleRequest] for more than
  /// [maxBatch] keys.
  _ida.Future<List<_i4y3fvo3.ArticleData>> readMany(
    List<String> normalizedUrls,
  ) => caller.callServerEndpoint<List<_i4y3fvo3.ArticleData>>(
    'article',
    'readMany',
    {'normalizedUrls': normalizedUrls},
  );

  /// The digests of the articles of live links after the key [after]
  /// (empty for the start), sorted by the key, at most [limit].
  _ida.Future<_ijrr7su3.ArticleDigestPage> digests(String after, int limit) =>
      caller.callServerEndpoint<_ijrr7su3.ArticleDigestPage>(
        'article',
        'digests',
        {'after': after, 'limit': limit},
      );

  /// Stores each article of [updates], and returns one result for each,
  /// in request order (GH41-AC27). With [onlyIfMissing], a link that has
  /// an article keeps it (GH41-AC35).
  ///
  /// Throws [InvalidArticleRequest], and stores nothing, when a limit of
  /// Decision 12 is broken (GH41-AC32).
  _ida.Future<List<_i2juz95m.ArticleResult>> put(
    List<_iqz630g0.ArticleUpdate> updates,
    bool onlyIfMissing,
  ) => caller.callServerEndpoint<List<_i2juz95m.ArticleResult>>(
    'article',
    'put',
    {'updates': updates, 'onlyIfMissing': onlyIfMissing},
  );
}

/// Takes the backup reports of devices (GH71-AC11, AC12). Every call needs
/// a device token, like the link endpoint. A report never holds link data.
/// {@category Endpoint}
class EndpointBackup extends _isc.EndpointRef {
  EndpointBackup(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'backup';

  /// Keeps [report] as the last report of the client of the token. A
  /// report that is not newer than the kept one changes nothing.
  ///
  /// Throws [InvalidBackupReport], and keeps nothing, when a field is not
  /// valid.
  _ida.Future<void> report(_ic8kn6qa.BackupReportData report) =>
      caller.callServerEndpoint<void>('backup', 'report', {'report': report});
}

/// Saves, changes, and deletes links, and reads the change feed of the
/// token's account. Every call needs an API token (M8).
/// {@category Endpoint}
class EndpointLink extends _isc.EndpointRef {
  EndpointLink(_isc.EndpointCaller caller) : super(caller);

  @override
  String get name => 'link';

  /// Saves [links] and returns one outcome for each, in request order.
  ///
  /// Throws [InvalidSaveRequest], and stores nothing, when there are more
  /// than [maxSaveBatch] links or atode_core rejects one of them. Throws
  /// [LinkQuotaExceeded], and stores nothing, when the new links take the
  /// account above its link limit (GH40-AC3).
  _ida.Future<List<_ij47cii7.SaveOutcome>> save(
    List<_ihr6x9py.LinkData> links,
  ) => caller.callServerEndpoint<List<_ij47cii7.SaveOutcome>>('link', 'save', {
    'links': links,
  });

  /// Replaces one namespace of the `customAttributes` of each link, and
  /// returns one result for each write, in request order (GH41-AC12).
  ///
  /// The namespace `atode` is not replaced: the server merges the written
  /// value with the stored value by highlight, with `mergeAtodeAttributes`
  /// (GH-83). A write that merges to the stored value is
  /// [AttributesResult.unchanged].
  ///
  /// Only the named namespace changes. The server sets its `source` to the
  /// namespace and its `importedAt` to the server's time. A link that is
  /// missing or deleted gives [AttributesResult.notFound]; the call never
  /// brings back a deleted link and never changes a link's own fields.
  ///
  /// Throws [InvalidAttributesRequest], and changes nothing, when there are
  /// more than [maxAttributesBatch] writes, a namespace name or a value is
  /// not valid, or a result breaks a rule of GH41-AC2 (GH41-AC13).
  _ida.Future<List<_iz5ioleu.AttributesResult>> putAttributes(
    List<_i00h7h1x.AttributesUpdate> updates,
  ) => caller.callServerEndpoint<List<_iz5ioleu.AttributesResult>>(
    'link',
    'putAttributes',
    {'updates': updates},
  );

  /// Returns the live links that changed after [cursor], in change order,
  /// at most [limit]. A link that changed after the cursor comes again
  /// with its new values; tombstones never come (M11-AC12).
  ///
  /// A null [cursor] starts at the beginning. Throws [InvalidListRequest]
  /// when [limit] is not between 1 and [maxListLimit], or when [cursor] is
  /// not one that [list] or [changes] returned. Throws
  /// [ClientUpdateRequired] when the server does not serve [build]
  /// (GH77-AC10).
  _ida.Future<_imxvqyh1.LinkPage> list(
    String? cursor,
    int limit, {
    String? build,
  }) => caller.callServerEndpoint<_imxvqyh1.LinkPage>('link', 'list', {
    'cursor': cursor,
    'limit': limit,
    'build': build,
  });

  /// Returns one page of the links that are not archived, newest `savedAt`
  /// first, at most [limit], as states with no `customAttributes`
  /// (GH77-AC29, AC30). A null [cursor] starts at the newest link. The
  /// cursor of the answer is null when no link follows.
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [maxPageLimit], or when [cursor] is not one that [recent] or [search]
  /// returned. Throws [ClientUpdateRequired] when the server does not
  /// serve [build] (GH77-AC33).
  _ida.Future<_iplzzf2v.LinkStatePage> recent(
    int limit, {
    String? cursor,
    String? build,
  }) => caller.callServerEndpoint<_iplzzf2v.LinkStatePage>('link', 'recent', {
    'limit': limit,
    'cursor': cursor,
    'build': build,
  });

  /// Returns one page of [recent] with only the links whose title or URL
  /// holds each word of [query], in any letter case (GH77-AC32). A query
  /// with no word gives no link.
  ///
  /// Throws as [recent] does, and [InvalidListRequest] when [query] has
  /// more than [maxQueryLength] characters.
  _ida.Future<_iplzzf2v.LinkStatePage> search(
    String query,
    int limit, {
    String? cursor,
    String? build,
  }) => caller.callServerEndpoint<_iplzzf2v.LinkStatePage>('link', 'search', {
    'query': query,
    'limit': limit,
    'cursor': cursor,
    'build': build,
  });

  /// Returns one page of the live links that match [query], in the order
  /// of [recent], at most [limit], with their customAttributes (GH-97).
  /// The cursor of the answer is null when no link follows.
  ///
  /// Throws [InvalidListRequest] as [recent] does, and when [query] is not
  /// valid (GH97-AC12). Throws [ClientUpdateRequired] when the server does
  /// not serve [build].
  _ida.Future<_iplzzf2v.LinkStatePage> find(
    _ivukn1wk.LinkQuery query,
    int limit, {
    String? cursor,
    String? build,
  }) => caller.callServerEndpoint<_iplzzf2v.LinkStatePage>('link', 'find', {
    'query': query,
    'limit': limit,
    'cursor': cursor,
    'build': build,
  });

  /// Merges [states] into the stored links and returns the merged state of
  /// each, in request order (M11-AC5 to M11-AC9).
  ///
  /// Throws [InvalidUpdateRequest], and changes nothing, when there are
  /// more than [maxUpdateBatch] states or one of them is not valid. Throws
  /// [LinkQuotaExceeded], and changes nothing, when the states add more
  /// live links than they delete and the account is then above its link
  /// limit (GH40-AC8).
  _ida.Future<List<_i796pnt3.LinkStateData>> update(
    List<_i796pnt3.LinkStateData> states,
  ) => caller.callServerEndpoint<List<_i796pnt3.LinkStateData>>(
    'link',
    'update',
    {'states': states},
  );

  /// Returns the states that changed after [cursor], tombstones included,
  /// in change order, at most [limit] (M11-AC10). The cursor and limit
  /// and build rules are those of [list].
  ///
  /// With [omit], each state has its `customAttributes` without those
  /// namespaces (GH77-AC59). The clocks do not change. A client that shows
  /// no data of a namespace, such as the phone with `goodlinks`, asks for
  /// this, and its page is much smaller.
  ///
  /// Throws [InvalidListRequest] when [omit] has more than [maxOmit] names
  /// or a name that is not a namespace name (GH77-AC60).
  _ida.Future<_iq04zb5p.ChangePage> changes(
    String? cursor,
    int limit, {
    String? build,
    List<String>? omit,
  }) => caller.callServerEndpoint<_iq04zb5p.ChangePage>('link', 'changes', {
    'cursor': cursor,
    'limit': limit,
    'build': build,
    'omit': omit,
  });
}

class Client extends _isc.ServerpodClientShared {
  Client(
    String host, {
    dynamic securityContext,
    Duration? streamingConnectionTimeout,
    Duration? connectionTimeout,
    Function(_isc.MethodCallContext, Object, StackTrace)? onFailedCall,
    Function(_isc.MethodCallContext)? onSucceededCall,
    bool? disconnectStreamsOnLostInternetConnection,
    _i85jenna.Client? httpClientOverride,
  }) : super(
         host,
         _il2as5qe.Protocol(),
         securityContext: securityContext,
         streamingConnectionTimeout: streamingConnectionTimeout,
         connectionTimeout: connectionTimeout,
         onFailedCall: onFailedCall,
         onSucceededCall: onSucceededCall,
         disconnectStreamsOnLostInternetConnection:
             disconnectStreamsOnLostInternetConnection,
         httpClientOverride: httpClientOverride,
       );

  late final EndpointAccount account = EndpointAccount(this);

  late final EndpointDevice device = EndpointDevice(this);

  late final EndpointArticle article = EndpointArticle(this);

  late final EndpointBackup backup = EndpointBackup(this);

  late final EndpointLink link = EndpointLink(this);

  @override
  Map<String, _isc.EndpointRef> get endpointRefLookup => {
    'account': account,
    'device': device,
    'article': article,
    'backup': backup,
    'link': link,
  };

  @override
  Map<String, _isc.ModuleEndpointCaller> get moduleLookup => {};
}
