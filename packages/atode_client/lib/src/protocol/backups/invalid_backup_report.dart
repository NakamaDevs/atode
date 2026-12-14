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

/// A backup report that the server refuses. It kept nothing (GH71-AC12).
abstract class InvalidBackupReport
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  InvalidBackupReport._({required this.message});

  factory InvalidBackupReport({required String message}) =
      _InvalidBackupReportImpl;

  factory InvalidBackupReport.fromJson(Map<String, dynamic> jsonSerialization) {
    return InvalidBackupReport(message: jsonSerialization['message'] as String);
  }

  String message;

  /// Returns a shallow copy of this [InvalidBackupReport]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  InvalidBackupReport copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'InvalidBackupReport', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'InvalidBackupReport', 'message': message};
  }

  @override
  String toString() {
    return 'InvalidBackupReport(message: $message)';
  }
}

class _InvalidBackupReportImpl extends InvalidBackupReport {
  _InvalidBackupReportImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidBackupReport]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  InvalidBackupReport copyWith({String? message}) {
    return InvalidBackupReport(message: message ?? this.message);
  }
}
