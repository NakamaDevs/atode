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

import 'package:serverpod_client/serverpod_client.dart' as _i1;

import 'dart:async' as _i2;

import 'package:atode_client/src/protocol/accounts/account_info.dart' as _i3;
import 'package:atode_client/src/protocol/passkeys/passkey_info.dart' as _i4;
import 'package:atode_client/src/protocol/links/link_data.dart' as _i5;
import 'package:atode_client/src/protocol/accounts/client_info.dart' as _i6;
import 'package:atode_client/src/protocol/accounts/new_client_token.dart'
    as _i7;
import 'package:atode_client/src/protocol/accounts/device_tokens.dart' as _i8;
import 'package:atode_client/src/protocol/links/save_outcome.dart' as _i9;
import 'package:atode_client/src/protocol/links/link_page.dart' as _i10;
import 'package:atode_client/src/protocol/links/link_state_data.dart' as _i11;
import 'package:atode_client/src/protocol/links/change_page.dart' as _i12;

import 'protocol.dart' as _i13;

/// The web app's view of the signed-in account (M8-AC13 to AC16).
///
/// It reads the `atode_session` cookie, not a bearer token, so the web app
/// never holds a token in JavaScript. Every call also needs an `Origin`
/// header equal to the server's public origin.
/// {@category Endpoint}
class EndpointAccount extends _i1.EndpointRef {
  EndpointAccount(_i1.EndpointCaller caller) : super(caller);

  @override
  String get name => 'account';

  /// The GitHub login of the signed-in account.
  _i2.Future<_i3.AccountInfo> me() =>
      caller.callServerEndpoint<_i3.AccountInfo>('account', 'me', {});

  /// The account's passkeys, oldest first (GH53-AC15). Never a key or a
  /// credential ID.
  _i2.Future<List<_i4.PasskeyInfo>> listPasskeys() => caller
      .callServerEndpoint<List<_i4.PasskeyInfo>>('account', 'listPasskeys', {});

  /// Gives the passkey [passkeyId] the name [label].
  ///
  /// Throws [InvalidPasskeyRequest] for a bad label or a passkey of
  /// another account.
  _i2.Future<_i4.PasskeyInfo> renamePasskey(
    _i1.UuidValue passkeyId,
    String label,
  ) => caller.callServerEndpoint<_i4.PasskeyInfo>('account', 'renamePasskey', {
    'passkeyId': passkeyId,
    'label': label,
  });

  /// Deletes the passkey [passkeyId].
  ///
  /// Throws [InvalidPasskeyRequest] for the last passkey of an account
  /// that has no GitHub sign-in, or a passkey of another account.
  _i2.Future<void> deletePasskey(_i1.UuidValue passkeyId) =>
      caller.callServerEndpoint<void>('account', 'deletePasskey', {
        'passkeyId': passkeyId,
      });

  /// Makes a new recovery code and ends the old one (GH53-AC17). The
  /// server shows the code only here, once.
  _i2.Future<String> newRecoveryCode() =>
      caller.callServerEndpoint<String>('account', 'newRecoveryCode', {});

  /// The newest links of the account, archived ones included, newest
  /// `savedAt` first, at most [limit] (M10-AC6).
  ///
  /// Throws [InvalidListRequest] when [limit] is not between 1 and
  /// [LinkEndpoint.maxListLimit].
  _i2.Future<List<_i5.LinkData>> recentLinks(int limit) =>
      caller.callServerEndpoint<List<_i5.LinkData>>('account', 'recentLinks', {
        'limit': limit,
      });

  /// The account's clients, oldest first. Never a token or a hash.
  _i2.Future<List<_i6.ClientInfo>> listClients() => caller
      .callServerEndpoint<List<_i6.ClientInfo>>('account', 'listClients', {});

  /// Creates a client with [label] and returns its token, once.
  _i2.Future<_i7.NewClientToken> createClient(String label) =>
      caller.callServerEndpoint<_i7.NewClientToken>('account', 'createClient', {
        'label': label,
      });

  /// Revokes every token of the client [clientId] and returns a new one,
  /// once.
  _i2.Future<_i7.NewClientToken> rotateToken(_i1.UuidValue clientId) =>
      caller.callServerEndpoint<_i7.NewClientToken>('account', 'rotateToken', {
        'clientId': clientId,
      });

  /// Revokes the client [clientId] and all its tokens.
  _i2.Future<void> revokeClient(_i1.UuidValue clientId) =>
      caller.callServerEndpoint<void>('account', 'revokeClient', {
        'clientId': clientId,
      });

  /// Ends this session.
  _i2.Future<void> signOut() =>
      caller.callServerEndpoint<void>('account', 'signOut', {});
}

/// The calls that give a device its token pair (GH-54).
///
/// The token is a parameter in the body of the POST, never in the URL, and
/// not in the `Authorization` header: a refresh token is not a bearer
/// token. So each call passes the M9 failure limit here (GH54-AC9).
/// {@category Endpoint}
class EndpointDevice extends _i1.EndpointRef {
  EndpointDevice(_i1.EndpointCaller caller) : super(caller);

  @override
  String get name => 'device';

  /// Trades the `atode_` token [token] of a client for its first pair, one
  /// time. The `atode_` token stops working.
  ///
  /// Throws [NotAuthorizedException] (401) when the server refuses it, and
  /// [TokenNotTraded] for the server's own token, which the client keeps.
  _i2.Future<_i8.DeviceTokens> start(String token) =>
      caller.callServerEndpoint<_i8.DeviceTokens>('device', 'start', {
        'token': token,
      });

  /// Trades the refresh token [token] for the next pair. The pair before
  /// stops working. A refresh token works one time: a second use signs the
  /// device out.
  ///
  /// Throws [NotAuthorizedException] (401) when the server refuses it.
  _i2.Future<_i8.DeviceTokens> refresh(String token) =>
      caller.callServerEndpoint<_i8.DeviceTokens>('device', 'refresh', {
        'token': token,
      });
}

/// Saves, changes, and deletes links, and reads the change feed of the
/// token's account. Every call needs an API token (M8).
/// {@category Endpoint}
class EndpointLink extends _i1.EndpointRef {
  EndpointLink(_i1.EndpointCaller caller) : super(caller);

  @override
  String get name => 'link';

  /// Saves [links] and returns one outcome for each, in request order.
  ///
  /// Throws [InvalidSaveRequest], and stores nothing, when there are more
  /// than [maxSaveBatch] links or atode_core rejects one of them. Throws
  /// [LinkQuotaExceeded], and stores nothing, when the new links take the
  /// account above its link limit (GH40-AC3).
  _i2.Future<List<_i9.SaveOutcome>> save(List<_i5.LinkData> links) =>
      caller.callServerEndpoint<List<_i9.SaveOutcome>>('link', 'save', {
        'links': links,
      });

  /// Returns the live links that changed after [cursor], in change order,
  /// at most [limit]. A link that changed after the cursor comes again
  /// with its new values; tombstones never come (M11-AC12).
  ///
  /// A null [cursor] starts at the beginning. Throws [InvalidListRequest]
  /// when [limit] is not between 1 and [maxListLimit], or when [cursor] is
  /// not one that [list] or [changes] returned.
  _i2.Future<_i10.LinkPage> list(String? cursor, int limit) =>
      caller.callServerEndpoint<_i10.LinkPage>('link', 'list', {
        'cursor': cursor,
        'limit': limit,
      });

  /// Merges [states] into the stored links and returns the merged state of
  /// each, in request order (M11-AC5 to M11-AC9).
  ///
  /// Throws [InvalidUpdateRequest], and changes nothing, when there are
  /// more than [maxUpdateBatch] states or one of them is not valid. Throws
  /// [LinkQuotaExceeded], and changes nothing, when the states add more
  /// live links than they delete and the account is then above its link
  /// limit (GH40-AC8).
  _i2.Future<List<_i11.LinkStateData>> update(
    List<_i11.LinkStateData> states,
  ) => caller.callServerEndpoint<List<_i11.LinkStateData>>('link', 'update', {
    'states': states,
  });

  /// Returns the states that changed after [cursor], tombstones included,
  /// in change order, at most [limit] (M11-AC10). The cursor and limit
  /// rules are those of [list].
  _i2.Future<_i12.ChangePage> changes(String? cursor, int limit) =>
      caller.callServerEndpoint<_i12.ChangePage>('link', 'changes', {
        'cursor': cursor,
        'limit': limit,
      });
}

class Client extends _i1.ServerpodClientShared {
  Client(
    String host, {
    dynamic securityContext,
    @Deprecated(
      'Use authKeyProvider instead. This will be removed in future releases.',
    )
    super.authenticationKeyManager,
    Duration? streamingConnectionTimeout,
    Duration? connectionTimeout,
    Function(_i1.MethodCallContext, Object, StackTrace)? onFailedCall,
    Function(_i1.MethodCallContext)? onSucceededCall,
    bool? disconnectStreamsOnLostInternetConnection,
  }) : super(
         host,
         _i13.Protocol(),
         securityContext: securityContext,
         streamingConnectionTimeout: streamingConnectionTimeout,
         connectionTimeout: connectionTimeout,
         onFailedCall: onFailedCall,
         onSucceededCall: onSucceededCall,
         disconnectStreamsOnLostInternetConnection:
             disconnectStreamsOnLostInternetConnection,
       ) {
    account = EndpointAccount(this);
    device = EndpointDevice(this);
    link = EndpointLink(this);
  }

  late final EndpointAccount account;

  late final EndpointDevice device;

  late final EndpointLink link;

  @override
  Map<String, _i1.EndpointRef> get endpointRefLookup => {
    'account': account,
    'device': device,
    'link': link,
  };

  @override
  Map<String, _i1.ModuleEndpointCaller> get moduleLookup => {};
}
