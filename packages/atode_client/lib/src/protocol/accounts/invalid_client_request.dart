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

/// A client call the server refuses: a bad label, or a client that is not
/// one of the account's clients or is revoked.
abstract class InvalidClientRequest
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  InvalidClientRequest._({required this.message});

  factory InvalidClientRequest({required String message}) =
      _InvalidClientRequestImpl;

  factory InvalidClientRequest.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return InvalidClientRequest(
      message: jsonSerialization['message'] as String,
    );
  }

  String message;

  /// Returns a shallow copy of this [InvalidClientRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  InvalidClientRequest copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'InvalidClientRequest', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'InvalidClientRequest', 'message': message};
  }

  @override
  String toString() {
    return 'InvalidClientRequest(message: $message)';
  }
}

class _InvalidClientRequestImpl extends InvalidClientRequest {
  _InvalidClientRequestImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidClientRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  InvalidClientRequest copyWith({String? message}) {
    return InvalidClientRequest(message: message ?? this.message);
  }
}
