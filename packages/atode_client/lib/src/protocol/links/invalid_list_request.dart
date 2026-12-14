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

/// A list call the server refuses: a limit out of range or a bad cursor.
abstract class InvalidListRequest
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  InvalidListRequest._({required this.message});

  factory InvalidListRequest({required String message}) =
      _InvalidListRequestImpl;

  factory InvalidListRequest.fromJson(Map<String, dynamic> jsonSerialization) {
    return InvalidListRequest(message: jsonSerialization['message'] as String);
  }

  String message;

  /// Returns a shallow copy of this [InvalidListRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  InvalidListRequest copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'InvalidListRequest', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'InvalidListRequest', 'message': message};
  }

  @override
  String toString() {
    return 'InvalidListRequest(message: $message)';
  }
}

class _InvalidListRequestImpl extends InvalidListRequest {
  _InvalidListRequestImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidListRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  InvalidListRequest copyWith({String? message}) {
    return InvalidListRequest(message: message ?? this.message);
  }
}
