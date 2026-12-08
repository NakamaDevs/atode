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
import 'package:atode_client/src/protocol/accounts/client_info.dart' as _i4;
import 'package:atode_client/src/protocol/accounts/new_client_token.dart'
    as _i5;
import 'package:atode_client/src/protocol/links/save_outcome.dart' as _i6;
import 'package:atode_client/src/protocol/links/link_data.dart' as _i7;
import 'package:atode_client/src/protocol/links/link_page.dart' as _i8;
import 'package:atode_client/src/protocol/links/link_state_data.dart' as _i9;
import 'package:atode_client/src/protocol/links/change_page.dart' as _i10;

import 'protocol.dart' as _i11;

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

  /// The account's clients, oldest first. Never a token or a hash.
  _i2.Future<List<_i4.ClientInfo>> listClients() => caller
      .callServerEndpoint<List<_i4.ClientInfo>>('account', 'listClients', {});

  /// Creates a client with [label] and returns its token, once.
  _i2.Future<_i5.NewClientToken> createClient(String label) =>
      caller.callServerEndpoint<_i5.NewClientToken>('account', 'createClient', {
        'label': label,
      });

  /// Revokes every token of the client [clientId] and returns a new one,
  /// once.
  _i2.Future<_i5.NewClientToken> rotateToken(_i1.UuidValue clientId) =>
      caller.callServerEndpoint<_i5.NewClientToken>('account', 'rotateToken', {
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

/// Saves links and reads the list feed of the token's account. Every call
/// needs an API token (M8).
/// {@category Endpoint}
class EndpointLink extends _i1.EndpointRef {
  EndpointLink(_i1.EndpointCaller caller) : super(caller);

  @override
  String get name => 'link';

  /// Saves [links] and returns one outcome for each, in request order.
  ///
  /// Throws [InvalidSaveRequest], and stores nothing, when there are more
  /// than [maxSaveBatch] links or atode_core rejects one of them.
  _i2.Future<List<_i6.SaveOutcome>> save(List<_i7.LinkData> links) =>
      caller.callServerEndpoint<List<_i6.SaveOutcome>>('link', 'save', {
        'links': links,
      });

  /// Returns the links stored after [cursor], oldest first, at most [limit].
  ///
  /// A null [cursor] starts at the beginning. Throws [InvalidListRequest]
  /// when [limit] is not between 1 and [maxListLimit], or when [cursor] is
  /// not one that [list] returned.
  _i2.Future<_i8.LinkPage> list(String? cursor, int limit) =>
      caller.callServerEndpoint<_i8.LinkPage>('link', 'list', {
        'cursor': cursor,
        'limit': limit,
      });

  /// Merges [states] into the stored links and returns the merged state of
  /// each, in request order (M11).
  _i2.Future<List<_i9.LinkStateData>> update(List<_i9.LinkStateData> states) =>
      caller.callServerEndpoint<List<_i9.LinkStateData>>('link', 'update', {
        'states': states,
      });

  /// Returns the states that changed after [cursor], tombstones included,
  /// in change order, at most [limit] (M11).
  _i2.Future<_i10.ChangePage> changes(String? cursor, int limit) =>
      caller.callServerEndpoint<_i10.ChangePage>('link', 'changes', {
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
         _i11.Protocol(),
         securityContext: securityContext,
         streamingConnectionTimeout: streamingConnectionTimeout,
         connectionTimeout: connectionTimeout,
         onFailedCall: onFailedCall,
         onSucceededCall: onSucceededCall,
         disconnectStreamsOnLostInternetConnection:
             disconnectStreamsOnLostInternetConnection,
       ) {
    account = EndpointAccount(this);
    link = EndpointLink(this);
  }

  late final EndpointAccount account;

  late final EndpointLink link;

  @override
  Map<String, _i1.EndpointRef> get endpointRefLookup => {
    'account': account,
    'link': link,
  };

  @override
  Map<String, _i1.ModuleEndpointCaller> get moduleLookup => {};
}
