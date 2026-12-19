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

/// The export of the account of a web session (GH-106).
abstract class ExportStatus
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ExportStatus._({required this.state, int? links, this.bytes, this.expiresAt})
    : links = links ?? 0;

  factory ExportStatus({
    required String state,
    int? links,
    int? bytes,
    DateTime? expiresAt,
  }) = _ExportStatusImpl;

  factory ExportStatus.fromJson(Map<String, dynamic> jsonSerialization) {
    return ExportStatus(
      state: jsonSerialization['state'] as String,
      links: jsonSerialization['links'] as int?,
      bytes: jsonSerialization['bytes'] as int?,
      expiresAt: jsonSerialization['expiresAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['expiresAt']),
    );
  }

  /// `none`, `running`, `ready`, or `failed`.
  String state;

  /// The links that the job wrote until now.
  int links;

  /// The size of the file in bytes, when it is ready.
  int? bytes;

  /// When the server deletes the file, when it is ready.
  DateTime? expiresAt;

  /// Returns a shallow copy of this [ExportStatus]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ExportStatus copyWith({
    String? state,
    int? links,
    int? bytes,
    DateTime? expiresAt = const _isc.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ExportStatus',
      'state': state,
      'links': links,
      if (bytes != null) 'bytes': bytes,
      if (expiresAt != null) 'expiresAt': expiresAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ExportStatus',
      'state': state,
      'links': links,
      if (bytes != null) 'bytes': bytes,
      if (expiresAt != null) 'expiresAt': expiresAt?.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _ExportStatusImpl extends ExportStatus {
  _ExportStatusImpl({
    required String state,
    int? links,
    int? bytes,
    DateTime? expiresAt,
  }) : super._(state: state, links: links, bytes: bytes, expiresAt: expiresAt);

  /// Returns a shallow copy of this [ExportStatus]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ExportStatus copyWith({
    String? state,
    int? links,
    Object? bytes = _Undefined,
    DateTime? expiresAt = const _isc.$UndefinedDateTime(),
  }) {
    return ExportStatus(
      state: state ?? this.state,
      links: links ?? this.links,
      bytes: bytes is int? ? bytes : this.bytes,
      expiresAt: expiresAt is _isc.UndefinedSentinel
          ? this.expiresAt
          : expiresAt,
    );
  }
}
