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

/// The report that a device sends after a backup (GH71-AC11). It has no
/// link, no title, and no URL.
abstract class BackupReportData
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  BackupReportData._({
    required this.device,
    required this.at,
    required this.ok,
    required this.linkCount,
    this.error,
    required this.appVersion,
    required this.formatVersion,
    this.name,
    this.linksSha256,
  });

  factory BackupReportData({
    required String device,
    required DateTime at,
    required bool ok,
    required int linkCount,
    String? error,
    required String appVersion,
    required int formatVersion,
    String? name,
    String? linksSha256,
  }) = _BackupReportDataImpl;

  factory BackupReportData.fromJson(Map<String, dynamic> jsonSerialization) {
    return BackupReportData(
      device: jsonSerialization['device'] as String,
      at: _isc.DateTimeJsonExtension.fromJson(jsonSerialization['at']),
      ok: _isc.BoolJsonExtension.fromJson(jsonSerialization['ok']),
      linkCount: jsonSerialization['linkCount'] as int,
      error: jsonSerialization['error'] as String?,
      appVersion: jsonSerialization['appVersion'] as String,
      formatVersion: jsonSerialization['formatVersion'] as int,
      name: jsonSerialization['name'] as String?,
      linksSha256: jsonSerialization['linksSha256'] as String?,
    );
  }

  /// The device part of the folder name, such as `desktop-macos`.
  String device;

  DateTime at;

  bool ok;

  int linkCount;

  /// Why the backup failed, or null.
  String? error;

  String appVersion;

  int formatVersion;

  /// The folder name of a good backup.
  String? name;

  /// The hex SHA-256 of links.json of a good backup.
  String? linksSha256;

  /// Returns a shallow copy of this [BackupReportData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  BackupReportData copyWith({
    String? device,
    DateTime? at,
    bool? ok,
    int? linkCount,
    String? error,
    String? appVersion,
    int? formatVersion,
    String? name,
    String? linksSha256,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BackupReportData',
      'device': device,
      'at': at.toJson(),
      'ok': ok,
      'linkCount': linkCount,
      if (error != null) 'error': error,
      'appVersion': appVersion,
      'formatVersion': formatVersion,
      if (name != null) 'name': name,
      if (linksSha256 != null) 'linksSha256': linksSha256,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'BackupReportData',
      'device': device,
      'at': at.toJson(),
      'ok': ok,
      'linkCount': linkCount,
      if (error != null) 'error': error,
      'appVersion': appVersion,
      'formatVersion': formatVersion,
      if (name != null) 'name': name,
      if (linksSha256 != null) 'linksSha256': linksSha256,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _BackupReportDataImpl extends BackupReportData {
  _BackupReportDataImpl({
    required String device,
    required DateTime at,
    required bool ok,
    required int linkCount,
    String? error,
    required String appVersion,
    required int formatVersion,
    String? name,
    String? linksSha256,
  }) : super._(
         device: device,
         at: at,
         ok: ok,
         linkCount: linkCount,
         error: error,
         appVersion: appVersion,
         formatVersion: formatVersion,
         name: name,
         linksSha256: linksSha256,
       );

  /// Returns a shallow copy of this [BackupReportData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  BackupReportData copyWith({
    String? device,
    DateTime? at,
    bool? ok,
    int? linkCount,
    Object? error = _Undefined,
    String? appVersion,
    int? formatVersion,
    Object? name = _Undefined,
    Object? linksSha256 = _Undefined,
  }) {
    return BackupReportData(
      device: device ?? this.device,
      at: at ?? this.at,
      ok: ok ?? this.ok,
      linkCount: linkCount ?? this.linkCount,
      error: error is String? ? error : this.error,
      appVersion: appVersion ?? this.appVersion,
      formatVersion: formatVersion ?? this.formatVersion,
      name: name is String? ? name : this.name,
      linksSha256: linksSha256 is String? ? linksSha256 : this.linksSha256,
    );
  }
}
