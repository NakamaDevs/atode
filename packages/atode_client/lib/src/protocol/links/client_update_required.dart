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

/// A feed call from a client build that the server no longer serves
/// (GH-77). The client must not retry; the user must update Atode.
abstract class ClientUpdateRequired
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  ClientUpdateRequired._({required this.message, this.minimumVersion});

  factory ClientUpdateRequired({
    required String message,
    String? minimumVersion,
  }) = _ClientUpdateRequiredImpl;

  factory ClientUpdateRequired.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return ClientUpdateRequired(
      message: jsonSerialization['message'] as String,
      minimumVersion: jsonSerialization['minimumVersion'] as String?,
    );
  }

  String message;

  /// The lowest version of this client that the server serves. Null when
  /// the client sent no build that the server can read.
  String? minimumVersion;

  /// Returns a shallow copy of this [ClientUpdateRequired]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ClientUpdateRequired copyWith({String? message, String? minimumVersion});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ClientUpdateRequired',
      'message': message,
      if (minimumVersion != null) 'minimumVersion': minimumVersion,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ClientUpdateRequired',
      'message': message,
      if (minimumVersion != null) 'minimumVersion': minimumVersion,
    };
  }

  @override
  String toString() {
    return 'ClientUpdateRequired(message: $message, minimumVersion: $minimumVersion)';
  }
}

class _Undefined {}

class _ClientUpdateRequiredImpl extends ClientUpdateRequired {
  _ClientUpdateRequiredImpl({required String message, String? minimumVersion})
    : super._(message: message, minimumVersion: minimumVersion);

  /// Returns a shallow copy of this [ClientUpdateRequired]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ClientUpdateRequired copyWith({
    String? message,
    Object? minimumVersion = _Undefined,
  }) {
    return ClientUpdateRequired(
      message: message ?? this.message,
      minimumVersion: minimumVersion is String?
          ? minimumVersion
          : this.minimumVersion,
    );
  }
}
