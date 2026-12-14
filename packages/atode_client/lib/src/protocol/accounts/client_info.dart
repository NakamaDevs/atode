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

/// A client of the signed-in account. It never holds a token or a hash.
abstract class ClientInfo
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ClientInfo._({
    required this.id,
    required this.label,
    required this.createdAt,
    this.lastUsedAt,
    this.revokedAt,
    this.kind,
    this.method,
  });

  factory ClientInfo({
    required _isc.UuidValue id,
    required String label,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    DateTime? revokedAt,
    String? kind,
    String? method,
  }) = _ClientInfoImpl;

  factory ClientInfo.fromJson(Map<String, dynamic> jsonSerialization) {
    return ClientInfo(
      id: _isc.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      label: jsonSerialization['label'] as String,
      createdAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(
              jsonSerialization['lastUsedAt'],
            ),
      revokedAt: jsonSerialization['revokedAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['revokedAt']),
      kind: jsonSerialization['kind'] as String?,
      method: jsonSerialization['method'] as String?,
    );
  }

  _isc.UuidValue id;

  String label;

  DateTime createdAt;

  /// The last use of any of its tokens, to the minute.
  DateTime? lastUsedAt;

  DateTime? revokedAt;

  /// The kind of client, such as `atode-cli`, or null (GH-53).
  String? kind;

  /// How the person signed in for it: `passkey`, `github`, or `token`.
  String? method;

  /// Returns a shallow copy of this [ClientInfo]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ClientInfo copyWith({
    _isc.UuidValue? id,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt = const _isc.$UndefinedDateTime(),
    DateTime? revokedAt = const _isc.$UndefinedDateTime(),
    String? kind,
    String? method,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ClientInfo',
      'id': id.toJson(),
      'label': label,
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
      if (revokedAt != null) 'revokedAt': revokedAt?.toJson(),
      if (kind != null) 'kind': kind,
      if (method != null) 'method': method,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ClientInfo',
      'id': id.toJson(),
      'label': label,
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
      if (revokedAt != null) 'revokedAt': revokedAt?.toJson(),
      if (kind != null) 'kind': kind,
      if (method != null) 'method': method,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _ClientInfoImpl extends ClientInfo {
  _ClientInfoImpl({
    required _isc.UuidValue id,
    required String label,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    DateTime? revokedAt,
    String? kind,
    String? method,
  }) : super._(
         id: id,
         label: label,
         createdAt: createdAt,
         lastUsedAt: lastUsedAt,
         revokedAt: revokedAt,
         kind: kind,
         method: method,
       );

  /// Returns a shallow copy of this [ClientInfo]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ClientInfo copyWith({
    _isc.UuidValue? id,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt = const _isc.$UndefinedDateTime(),
    DateTime? revokedAt = const _isc.$UndefinedDateTime(),
    Object? kind = _Undefined,
    Object? method = _Undefined,
  }) {
    return ClientInfo(
      id: id ?? this.id,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is _isc.UndefinedSentinel
          ? this.lastUsedAt
          : lastUsedAt,
      revokedAt: revokedAt is _isc.UndefinedSentinel
          ? this.revokedAt
          : revokedAt,
      kind: kind is String? ? kind : this.kind,
      method: method is String? ? method : this.method,
    );
  }
}
