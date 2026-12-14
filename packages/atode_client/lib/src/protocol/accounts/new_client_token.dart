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
import 'package:atode_client/src/protocol/protocol.dart' as _icrl3z0k;
import 'package:serverpod_client/serverpod_client.dart' as _isc;

import '../accounts/client_info.dart' as _ihgi8gae;

/// A client and its new token. The server shows the token only here, once.
abstract class NewClientToken
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  NewClientToken._({required this.client, required this.token});

  factory NewClientToken({
    required _ihgi8gae.ClientInfo client,
    required String token,
  }) = _NewClientTokenImpl;

  factory NewClientToken.fromJson(Map<String, dynamic> jsonSerialization) {
    return NewClientToken(
      client: _icrl3z0k.Protocol().deserialize<_ihgi8gae.ClientInfo>(
        jsonSerialization['client'],
      ),
      token: jsonSerialization['token'] as String,
    );
  }

  _ihgi8gae.ClientInfo client;

  String token;

  /// Returns a shallow copy of this [NewClientToken]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  NewClientToken copyWith({_ihgi8gae.ClientInfo? client, String? token});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'NewClientToken',
      'client': client.toJson(),
      'token': token,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'NewClientToken',
      'client': client.toJsonForProtocol(),
      'token': token,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _NewClientTokenImpl extends NewClientToken {
  _NewClientTokenImpl({
    required _ihgi8gae.ClientInfo client,
    required String token,
  }) : super._(client: client, token: token);

  /// Returns a shallow copy of this [NewClientToken]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  NewClientToken copyWith({_ihgi8gae.ClientInfo? client, String? token}) {
    return NewClientToken(
      client: client ?? this.client.copyWith(),
      token: token ?? this.token,
    );
  }
}
