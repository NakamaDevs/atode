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

/// A passkey call the server refuses: a bad label, a passkey that is not
/// one of the account's, or the last way to sign in.
abstract class InvalidPasskeyRequest
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  InvalidPasskeyRequest._({required this.message});

  factory InvalidPasskeyRequest({required String message}) =
      _InvalidPasskeyRequestImpl;

  factory InvalidPasskeyRequest.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return InvalidPasskeyRequest(
      message: jsonSerialization['message'] as String,
    );
  }

  String message;

  /// Returns a shallow copy of this [InvalidPasskeyRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  InvalidPasskeyRequest copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'InvalidPasskeyRequest', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'InvalidPasskeyRequest', 'message': message};
  }

  @override
  String toString() {
    return 'InvalidPasskeyRequest(message: $message)';
  }
}

class _InvalidPasskeyRequestImpl extends InvalidPasskeyRequest {
  _InvalidPasskeyRequestImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidPasskeyRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  InvalidPasskeyRequest copyWith({String? message}) {
    return InvalidPasskeyRequest(message: message ?? this.message);
  }
}
