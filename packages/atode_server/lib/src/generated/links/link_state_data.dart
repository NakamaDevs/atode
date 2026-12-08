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

import 'package:serverpod/serverpod.dart' as _i1;

import '../links/link_data.dart' as _i2;

import 'package:atode_server/src/generated/protocol.dart' as _i3;

/// The sync state of a link on the wire (M11): the link, the time of the
/// last change of each field that can change, and the delete time.
abstract class LinkStateData
    implements _i1.SerializableModel, _i1.ProtocolSerialization {
  LinkStateData._({
    required this.link,
    required this.readChangedAt,
    required this.archivedChangedAt,
    required this.tagsChangedAt,
    required this.favoriteChangedAt,
    this.deletedAt,
  });

  factory LinkStateData({
    required _i2.LinkData link,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? deletedAt,
  }) = _LinkStateDataImpl;

  factory LinkStateData.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkStateData(
      link: _i3.Protocol().deserialize<_i2.LinkData>(jsonSerialization['link']),
      readChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['readChangedAt'],
      ),
      archivedChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['archivedChangedAt'],
      ),
      tagsChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['tagsChangedAt'],
      ),
      favoriteChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['favoriteChangedAt'],
      ),
      deletedAt: jsonSerialization['deletedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['deletedAt']),
    );
  }

  _i2.LinkData link;

  DateTime readChangedAt;

  DateTime archivedChangedAt;

  DateTime tagsChangedAt;

  DateTime favoriteChangedAt;

  /// When the link was deleted, or null for a live link.
  DateTime? deletedAt;

  /// Returns a shallow copy of this [LinkStateData]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  LinkStateData copyWith({
    _i2.LinkData? link,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? deletedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkStateData',
      'link': link.toJson(),
      'readChangedAt': readChangedAt.toJson(),
      'archivedChangedAt': archivedChangedAt.toJson(),
      'tagsChangedAt': tagsChangedAt.toJson(),
      'favoriteChangedAt': favoriteChangedAt.toJson(),
      if (deletedAt != null) 'deletedAt': deletedAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkStateData',
      'link': link.toJsonForProtocol(),
      'readChangedAt': readChangedAt.toJson(),
      'archivedChangedAt': archivedChangedAt.toJson(),
      'tagsChangedAt': tagsChangedAt.toJson(),
      'favoriteChangedAt': favoriteChangedAt.toJson(),
      if (deletedAt != null) 'deletedAt': deletedAt?.toJson(),
    };
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LinkStateDataImpl extends LinkStateData {
  _LinkStateDataImpl({
    required _i2.LinkData link,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? deletedAt,
  }) : super._(
         link: link,
         readChangedAt: readChangedAt,
         archivedChangedAt: archivedChangedAt,
         tagsChangedAt: tagsChangedAt,
         favoriteChangedAt: favoriteChangedAt,
         deletedAt: deletedAt,
       );

  /// Returns a shallow copy of this [LinkStateData]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  LinkStateData copyWith({
    _i2.LinkData? link,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    Object? deletedAt = _Undefined,
  }) {
    return LinkStateData(
      link: link ?? this.link.copyWith(),
      readChangedAt: readChangedAt ?? this.readChangedAt,
      archivedChangedAt: archivedChangedAt ?? this.archivedChangedAt,
      tagsChangedAt: tagsChangedAt ?? this.tagsChangedAt,
      favoriteChangedAt: favoriteChangedAt ?? this.favoriteChangedAt,
      deletedAt: deletedAt is DateTime? ? deletedAt : this.deletedAt,
    );
  }
}
