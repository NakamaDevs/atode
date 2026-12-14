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

/// A link on the wire: the fields of `Link` from atode_core.
abstract class LinkData
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LinkData._({
    required this.url,
    required this.normalizedUrl,
    required this.title,
    required this.savedAt,
    required this.tags,
    required this.favorite,
    this.readAt,
    this.archivedAt,
    required this.source,
    this.customAttributes,
  });

  factory LinkData({
    required String url,
    required String normalizedUrl,
    required String title,
    required DateTime savedAt,
    required List<String> tags,
    required bool favorite,
    DateTime? readAt,
    DateTime? archivedAt,
    required String source,
    String? customAttributes,
  }) = _LinkDataImpl;

  factory LinkData.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkData(
      url: jsonSerialization['url'] as String,
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      title: jsonSerialization['title'] as String,
      savedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['savedAt'],
      ),
      tags: _icrl3z0k.Protocol().deserialize<List<String>>(
        jsonSerialization['tags'],
      ),
      favorite: _isc.BoolJsonExtension.fromJson(jsonSerialization['favorite']),
      readAt: jsonSerialization['readAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['readAt']),
      archivedAt: jsonSerialization['archivedAt'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(
              jsonSerialization['archivedAt'],
            ),
      source: jsonSerialization['source'] as String,
      customAttributes: jsonSerialization['customAttributes'] as String?,
    );
  }

  String url;

  String normalizedUrl;

  String title;

  DateTime savedAt;

  List<String> tags;

  bool favorite;

  DateTime? readAt;

  DateTime? archivedAt;

  /// The name of a `LinkSource` value, for example chromeExtension.
  String source;

  /// The canonical JSON text of the link's customAttributes (GH-41). Null
  /// from a client that does not know the field; it reads as `{}`.
  String? customAttributes;

  /// Returns a shallow copy of this [LinkData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LinkData copyWith({
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    List<String>? tags,
    bool? favorite,
    DateTime? readAt = const _isc.$UndefinedDateTime(),
    DateTime? archivedAt = const _isc.$UndefinedDateTime(),
    String? source,
    String? customAttributes,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkData',
      'url': url,
      'normalizedUrl': normalizedUrl,
      'title': title,
      'savedAt': savedAt.toJson(),
      'tags': tags.toJson(),
      'favorite': favorite,
      if (readAt != null) 'readAt': readAt?.toJson(),
      if (archivedAt != null) 'archivedAt': archivedAt?.toJson(),
      'source': source,
      if (customAttributes != null) 'customAttributes': customAttributes,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkData',
      'url': url,
      'normalizedUrl': normalizedUrl,
      'title': title,
      'savedAt': savedAt.toJson(),
      'tags': tags.toJson(),
      'favorite': favorite,
      if (readAt != null) 'readAt': readAt?.toJson(),
      if (archivedAt != null) 'archivedAt': archivedAt?.toJson(),
      'source': source,
      if (customAttributes != null) 'customAttributes': customAttributes,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LinkDataImpl extends LinkData {
  _LinkDataImpl({
    required String url,
    required String normalizedUrl,
    required String title,
    required DateTime savedAt,
    required List<String> tags,
    required bool favorite,
    DateTime? readAt,
    DateTime? archivedAt,
    required String source,
    String? customAttributes,
  }) : super._(
         url: url,
         normalizedUrl: normalizedUrl,
         title: title,
         savedAt: savedAt,
         tags: tags,
         favorite: favorite,
         readAt: readAt,
         archivedAt: archivedAt,
         source: source,
         customAttributes: customAttributes,
       );

  /// Returns a shallow copy of this [LinkData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LinkData copyWith({
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    List<String>? tags,
    bool? favorite,
    DateTime? readAt = const _isc.$UndefinedDateTime(),
    DateTime? archivedAt = const _isc.$UndefinedDateTime(),
    String? source,
    Object? customAttributes = _Undefined,
  }) {
    return LinkData(
      url: url ?? this.url,
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      title: title ?? this.title,
      savedAt: savedAt ?? this.savedAt,
      tags: tags ?? this.tags.map((e0) => e0).toList(),
      favorite: favorite ?? this.favorite,
      readAt: readAt is _isc.UndefinedSentinel ? this.readAt : readAt,
      archivedAt: archivedAt is _isc.UndefinedSentinel
          ? this.archivedAt
          : archivedAt,
      source: source ?? this.source,
      customAttributes: customAttributes is String?
          ? customAttributes
          : this.customAttributes,
    );
  }
}
