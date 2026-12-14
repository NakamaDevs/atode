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
import 'package:serverpod/serverpod.dart' as _is;

/// A passkey of the signed-in account, as the web app shows it (GH-53).
/// It never holds a key or a credential ID.
abstract class PasskeyInfo
    implements _is.SerializableModel, _is.ProtocolSerialization {
  PasskeyInfo._({
    required this.id,
    required this.label,
    required this.createdAt,
    this.lastUsedAt,
    required this.synced,
  });

  factory PasskeyInfo({
    required _is.UuidValue id,
    required String label,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    required bool synced,
  }) = _PasskeyInfoImpl;

  factory PasskeyInfo.fromJson(Map<String, dynamic> jsonSerialization) {
    return PasskeyInfo(
      id: _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      label: jsonSerialization['label'] as String,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
      synced: _is.BoolJsonExtension.fromJson(jsonSerialization['synced']),
    );
  }

  _is.UuidValue id;

  String label;

  DateTime createdAt;

  DateTime? lastUsedAt;

  /// True for a passkey that its provider syncs, false for one that stays
  /// on one device.
  bool synced;

  /// Returns a shallow copy of this [PasskeyInfo]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  PasskeyInfo copyWith({
    _is.UuidValue? id,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
    bool? synced,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'PasskeyInfo',
      'id': id.toJson(),
      'label': label,
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
      'synced': synced,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'PasskeyInfo',
      'id': id.toJson(),
      'label': label,
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
      'synced': synced,
    };
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _PasskeyInfoImpl extends PasskeyInfo {
  _PasskeyInfoImpl({
    required _is.UuidValue id,
    required String label,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    required bool synced,
  }) : super._(
         id: id,
         label: label,
         createdAt: createdAt,
         lastUsedAt: lastUsedAt,
         synced: synced,
       );

  /// Returns a shallow copy of this [PasskeyInfo]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  PasskeyInfo copyWith({
    _is.UuidValue? id,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
    bool? synced,
  }) {
    return PasskeyInfo(
      id: id ?? this.id,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is _is.UndefinedSentinel
          ? this.lastUsedAt
          : lastUsedAt,
      synced: synced ?? this.synced,
    );
  }
}
