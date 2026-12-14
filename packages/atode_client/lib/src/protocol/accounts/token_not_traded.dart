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
import 'package:serverpod_client/serverpod_client.dart' as _isc;

/// The answer of `device.start` for the server's own token, the one in the
/// `atodeApiToken` password (GH-54). The deploy checks use it, so it is not
/// traded. The client keeps it and sends it as a bearer token.
abstract class TokenNotTraded
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  TokenNotTraded._({required this.message});

  factory TokenNotTraded({required String message}) = _TokenNotTradedImpl;

  factory TokenNotTraded.fromJson(Map<String, dynamic> jsonSerialization) {
    return TokenNotTraded(message: jsonSerialization['message'] as String);
  }

  String message;

  /// Returns a shallow copy of this [TokenNotTraded]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  TokenNotTraded copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'TokenNotTraded', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'TokenNotTraded', 'message': message};
  }

  @override
  String toString() {
    return 'TokenNotTraded(message: $message)';
  }
}

class _TokenNotTradedImpl extends TokenNotTraded {
  _TokenNotTradedImpl({required String message}) : super._(message: message);

  /// Returns a shallow copy of this [TokenNotTraded]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  TokenNotTraded copyWith({String? message}) {
    return TokenNotTraded(message: message ?? this.message);
  }
}
