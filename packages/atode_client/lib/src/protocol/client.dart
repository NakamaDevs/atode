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

import 'package:atode_client/src/protocol/links/save_outcome.dart' as _i3;
import 'package:atode_client/src/protocol/links/link_data.dart' as _i4;
import 'package:atode_client/src/protocol/links/link_page.dart' as _i5;

import 'protocol.dart' as _i6;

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
  _i2.Future<List<_i3.SaveOutcome>> save(List<_i4.LinkData> links) =>
      caller.callServerEndpoint<List<_i3.SaveOutcome>>('link', 'save', {
        'links': links,
      });

  /// Returns the links stored after [cursor], oldest first, at most [limit].
  ///
  /// A null [cursor] starts at the beginning. Throws [InvalidListRequest]
  /// when [limit] is not between 1 and [maxListLimit], or when [cursor] is
  /// not one that [list] returned.
  _i2.Future<_i5.LinkPage> list(String? cursor, int limit) =>
      caller.callServerEndpoint<_i5.LinkPage>('link', 'list', {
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
         _i6.Protocol(),
         securityContext: securityContext,
         streamingConnectionTimeout: streamingConnectionTimeout,
         connectionTimeout: connectionTimeout,
         onFailedCall: onFailedCall,
         onSucceededCall: onSucceededCall,
         disconnectStreamsOnLostInternetConnection:
             disconnectStreamsOnLostInternetConnection,
       ) {
    link = EndpointLink(this);
  }

  late final EndpointLink link;

  @override
  Map<String, _i1.EndpointRef> get endpointRefLookup => {'link': link};

  @override
  Map<String, _i1.ModuleEndpointCaller> get moduleLookup => {};
}
