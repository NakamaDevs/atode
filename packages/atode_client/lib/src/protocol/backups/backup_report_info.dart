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

/// The last backup report of one client, for the web app (GH71-AC13).
abstract class BackupReportInfo
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  BackupReportInfo._({
    required this.clientId,
    required this.clientLabel,
    required this.device,
    required this.at,
    required this.ok,
    required this.linkCount,
    this.error,
    required this.appVersion,
    this.name,
    required this.receivedAt,
  });

  factory BackupReportInfo({
    required _isc.UuidValue clientId,
    required String clientLabel,
    required String device,
    required DateTime at,
    required bool ok,
    required int linkCount,
    String? error,
    required String appVersion,
    String? name,
    required DateTime receivedAt,
  }) = _BackupReportInfoImpl;

  factory BackupReportInfo.fromJson(Map<String, dynamic> jsonSerialization) {
    return BackupReportInfo(
      clientId: _isc.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      clientLabel: jsonSerialization['clientLabel'] as String,
      device: jsonSerialization['device'] as String,
      at: _isc.DateTimeJsonExtension.fromJson(jsonSerialization['at']),
      ok: _isc.BoolJsonExtension.fromJson(jsonSerialization['ok']),
      linkCount: jsonSerialization['linkCount'] as int,
      error: jsonSerialization['error'] as String?,
      appVersion: jsonSerialization['appVersion'] as String,
      name: jsonSerialization['name'] as String?,
      receivedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['receivedAt'],
      ),
    );
  }

  _isc.UuidValue clientId;

  /// The label of the client, such as "Desktop on macOS".
  String clientLabel;

  String device;

  DateTime at;

  bool ok;

  int linkCount;

  String? error;

  String appVersion;

  String? name;

  DateTime receivedAt;

  /// Returns a shallow copy of this [BackupReportInfo]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  BackupReportInfo copyWith({
    _isc.UuidValue? clientId,
    String? clientLabel,
    String? device,
    DateTime? at,
    bool? ok,
    int? linkCount,
    String? error,
    String? appVersion,
    String? name,
    DateTime? receivedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BackupReportInfo',
      'clientId': clientId.toJson(),
      'clientLabel': clientLabel,
      'device': device,
      'at': at.toJson(),
      'ok': ok,
      'linkCount': linkCount,
      if (error != null) 'error': error,
      'appVersion': appVersion,
      if (name != null) 'name': name,
      'receivedAt': receivedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'BackupReportInfo',
      'clientId': clientId.toJson(),
      'clientLabel': clientLabel,
      'device': device,
      'at': at.toJson(),
      'ok': ok,
      'linkCount': linkCount,
      if (error != null) 'error': error,
      'appVersion': appVersion,
      if (name != null) 'name': name,
      'receivedAt': receivedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _BackupReportInfoImpl extends BackupReportInfo {
  _BackupReportInfoImpl({
    required _isc.UuidValue clientId,
    required String clientLabel,
    required String device,
    required DateTime at,
    required bool ok,
    required int linkCount,
    String? error,
    required String appVersion,
    String? name,
    required DateTime receivedAt,
  }) : super._(
         clientId: clientId,
         clientLabel: clientLabel,
         device: device,
         at: at,
         ok: ok,
         linkCount: linkCount,
         error: error,
         appVersion: appVersion,
         name: name,
         receivedAt: receivedAt,
       );

  /// Returns a shallow copy of this [BackupReportInfo]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  BackupReportInfo copyWith({
    _isc.UuidValue? clientId,
    String? clientLabel,
    String? device,
    DateTime? at,
    bool? ok,
    int? linkCount,
    Object? error = _Undefined,
    String? appVersion,
    Object? name = _Undefined,
    DateTime? receivedAt,
  }) {
    return BackupReportInfo(
      clientId: clientId ?? this.clientId,
      clientLabel: clientLabel ?? this.clientLabel,
      device: device ?? this.device,
      at: at ?? this.at,
      ok: ok ?? this.ok,
      linkCount: linkCount ?? this.linkCount,
      error: error is String? ? error : this.error,
      appVersion: appVersion ?? this.appVersion,
      name: name is String? ? name : this.name,
      receivedAt: receivedAt ?? this.receivedAt,
    );
  }
}
