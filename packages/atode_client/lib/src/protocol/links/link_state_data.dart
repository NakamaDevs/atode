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
import 'package:atode_client/src/protocol/protocol.dart' as _icrl3z0k;
import 'package:serverpod_client/serverpod_client.dart' as _isc;

import '../links/link_data.dart' as _i5k1fk6h;

/// The sync state of a link on the wire (M11): the link, the time of the
/// last change of each field that can change, and the delete time.
abstract class LinkStateData
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LinkStateData._({
    required this.link,
    required this.readChangedAt,
    required this.archivedChangedAt,
    required this.tagsChangedAt,
    required this.favoriteChangedAt,
    this.attributesChangedAt,
    this.deletedAt,
  });

  factory LinkStateData({
    required _i5k1fk6h.LinkData link,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? attributesChangedAt,
    DateTime? deletedAt,
  }) = _LinkStateDataImpl;

  factory LinkStateData.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkStateData(
      link: _icrl3z0k.Protocol().deserialize<_i5k1fk6h.LinkData>(
        jsonSerialization['link'],
      ),
      readChangedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['readChangedAt'],
      ),
      archivedChangedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['archivedChangedAt'],
      ),
      tagsChangedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['tagsChangedAt'],
      ),
      favoriteChangedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['favoriteChangedAt'],
      ),
      attributesChangedAt: jsonSerialization['attributesChangedAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(
              jsonSerialization['attributesChangedAt'],
            ),
      deletedAt: jsonSerialization['deletedAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['deletedAt']),
    );
  }

  _i5k1fk6h.LinkData link;

  DateTime readChangedAt;

  DateTime archivedChangedAt;

  DateTime tagsChangedAt;

  DateTime favoriteChangedAt;

  /// When customAttributes last changed (GH-41). Null from a client that
  /// does not know the field; it reads as the link's savedAt.
  DateTime? attributesChangedAt;

  /// When the link was deleted, or null for a live link.
  DateTime? deletedAt;

  /// Returns a shallow copy of this [LinkStateData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LinkStateData copyWith({
    _i5k1fk6h.LinkData? link,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? attributesChangedAt = const _isc.$UndefinedDateTime(),
    DateTime? deletedAt = const _isc.$UndefinedDateTime(),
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
      if (attributesChangedAt != null)
        'attributesChangedAt': attributesChangedAt?.toJson(),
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
      if (attributesChangedAt != null)
        'attributesChangedAt': attributesChangedAt?.toJson(),
      if (deletedAt != null) 'deletedAt': deletedAt?.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _LinkStateDataImpl extends LinkStateData {
  _LinkStateDataImpl({
    required _i5k1fk6h.LinkData link,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? attributesChangedAt,
    DateTime? deletedAt,
  }) : super._(
         link: link,
         readChangedAt: readChangedAt,
         archivedChangedAt: archivedChangedAt,
         tagsChangedAt: tagsChangedAt,
         favoriteChangedAt: favoriteChangedAt,
         attributesChangedAt: attributesChangedAt,
         deletedAt: deletedAt,
       );

  /// Returns a shallow copy of this [LinkStateData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LinkStateData copyWith({
    _i5k1fk6h.LinkData? link,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? attributesChangedAt = const _isc.$UndefinedDateTime(),
    DateTime? deletedAt = const _isc.$UndefinedDateTime(),
  }) {
    return LinkStateData(
      link: link ?? this.link.copyWith(),
      readChangedAt: readChangedAt ?? this.readChangedAt,
      archivedChangedAt: archivedChangedAt ?? this.archivedChangedAt,
      tagsChangedAt: tagsChangedAt ?? this.tagsChangedAt,
      favoriteChangedAt: favoriteChangedAt ?? this.favoriteChangedAt,
      attributesChangedAt: attributesChangedAt is _isc.UndefinedSentinel
          ? this.attributesChangedAt
          : attributesChangedAt,
      deletedAt: deletedAt is _isc.UndefinedSentinel
          ? this.deletedAt
          : deletedAt,
    );
  }
}
