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

/// The call needs a web session that began a short time ago (GH105-AC6).
/// The person signs in again with a passkey or GitHub, then tries again.
abstract class FreshSignInRequired
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  FreshSignInRequired._({required this.message});

  factory FreshSignInRequired({required String message}) =
      _FreshSignInRequiredImpl;

  factory FreshSignInRequired.fromJson(Map<String, dynamic> jsonSerialization) {
    return FreshSignInRequired(message: jsonSerialization['message'] as String);
  }

  String message;

  /// Returns a shallow copy of this [FreshSignInRequired]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  FreshSignInRequired copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'FreshSignInRequired', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'FreshSignInRequired', 'message': message};
  }

  @override
  String toString() {
    return 'FreshSignInRequired(message: $message)';
  }
}

class _FreshSignInRequiredImpl extends FreshSignInRequired {
  _FreshSignInRequiredImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [FreshSignInRequired]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  FreshSignInRequired copyWith({String? message}) {
    return FreshSignInRequired(message: message ?? this.message);
  }
}
