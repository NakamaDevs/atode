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

/// A putAttributes call the server refuses. It changed none of its links.
abstract class InvalidAttributesRequest
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  InvalidAttributesRequest._({required this.message});

  factory InvalidAttributesRequest({required String message}) =
      _InvalidAttributesRequestImpl;

  factory InvalidAttributesRequest.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return InvalidAttributesRequest(
      message: jsonSerialization['message'] as String,
    );
  }

  String message;

  /// Returns a shallow copy of this [InvalidAttributesRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  InvalidAttributesRequest copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'InvalidAttributesRequest', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'InvalidAttributesRequest', 'message': message};
  }

  @override
  String toString() {
    return 'InvalidAttributesRequest(message: $message)';
  }
}

class _InvalidAttributesRequestImpl extends InvalidAttributesRequest {
  _InvalidAttributesRequestImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidAttributesRequest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  InvalidAttributesRequest copyWith({String? message}) {
    return InvalidAttributesRequest(message: message ?? this.message);
  }
}
