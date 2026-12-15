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

/// What link.find looks for (GH-97). Each field is optional, and each
/// given field must match. An empty query takes each live link.
abstract class LinkQuery
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LinkQuery._({
    this.text,
    this.archived,
    this.read,
    this.tags,
    this.hasHighlights,
    this.hasArticle,
    this.source,
    this.savedFrom,
    this.savedBefore,
    this.attributes,
  });

  factory LinkQuery({
    String? text,
    bool? archived,
    bool? read,
    List<String>? tags,
    bool? hasHighlights,
    bool? hasArticle,
    String? source,
    DateTime? savedFrom,
    DateTime? savedBefore,
    String? attributes,
  }) = _LinkQueryImpl;

  factory LinkQuery.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkQuery(
      text: jsonSerialization['text'] as String?,
      archived: jsonSerialization['archived'] == null
          ? null
          : _isc.BoolJsonExtension.fromJson(jsonSerialization['archived']),
      read: jsonSerialization['read'] == null
          ? null
          : _isc.BoolJsonExtension.fromJson(jsonSerialization['read']),
      tags: jsonSerialization['tags'] == null
          ? null
          : _icrl3z0k.Protocol().deserialize<List<String>>(
              jsonSerialization['tags'],
            ),
      hasHighlights: jsonSerialization['hasHighlights'] == null
          ? null
          : _isc.BoolJsonExtension.fromJson(jsonSerialization['hasHighlights']),
      hasArticle: jsonSerialization['hasArticle'] == null
          ? null
          : _isc.BoolJsonExtension.fromJson(jsonSerialization['hasArticle']),
      source: jsonSerialization['source'] as String?,
      savedFrom: jsonSerialization['savedFrom'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['savedFrom']),
      savedBefore: jsonSerialization['savedBefore'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(
              jsonSerialization['savedBefore'],
            ),
      attributes: jsonSerialization['attributes'] as String?,
    );
  }

  /// Words. Each word must start a word of the link text or of the
  /// article text, in any letter case (GH97-AC1 to AC3).
  String? text;

  /// Archived links only (true), or not archived only (false).
  bool? archived;

  /// Read links only (true), or unread only (false).
  bool? read;

  /// The link has each of these tags.
  List<String>? tags;

  /// The link has a highlight that is not deleted (true), or none (false).
  bool? hasHighlights;

  /// The link has article text on the server (true), or none (false).
  bool? hasArticle;

  /// The name of a LinkSource value, for example goodLinks.
  String? source;

  /// The first savedAt that matches.
  DateTime? savedFrom;

  /// The first savedAt after the range: savedAt is before it.
  DateTime? savedBefore;

  /// The JSON text of an object that customAttributes must contain (@>).
  String? attributes;

  /// Returns a shallow copy of this [LinkQuery]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LinkQuery copyWith({
    String? text,
    bool? archived,
    bool? read,
    List<String>? tags = const _isc.$UndefinedList<String>(),
    bool? hasHighlights,
    bool? hasArticle,
    String? source,
    DateTime? savedFrom = const _isc.$UndefinedDateTime(),
    DateTime? savedBefore = const _isc.$UndefinedDateTime(),
    String? attributes,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkQuery',
      if (text != null) 'text': text,
      if (archived != null) 'archived': archived,
      if (read != null) 'read': read,
      if (tags != null) 'tags': tags?.toJson(),
      if (hasHighlights != null) 'hasHighlights': hasHighlights,
      if (hasArticle != null) 'hasArticle': hasArticle,
      if (source != null) 'source': source,
      if (savedFrom != null) 'savedFrom': savedFrom?.toJson(),
      if (savedBefore != null) 'savedBefore': savedBefore?.toJson(),
      if (attributes != null) 'attributes': attributes,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkQuery',
      if (text != null) 'text': text,
      if (archived != null) 'archived': archived,
      if (read != null) 'read': read,
      if (tags != null) 'tags': tags?.toJson(),
      if (hasHighlights != null) 'hasHighlights': hasHighlights,
      if (hasArticle != null) 'hasArticle': hasArticle,
      if (source != null) 'source': source,
      if (savedFrom != null) 'savedFrom': savedFrom?.toJson(),
      if (savedBefore != null) 'savedBefore': savedBefore?.toJson(),
      if (attributes != null) 'attributes': attributes,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LinkQueryImpl extends LinkQuery {
  _LinkQueryImpl({
    String? text,
    bool? archived,
    bool? read,
    List<String>? tags,
    bool? hasHighlights,
    bool? hasArticle,
    String? source,
    DateTime? savedFrom,
    DateTime? savedBefore,
    String? attributes,
  }) : super._(
         text: text,
         archived: archived,
         read: read,
         tags: tags,
         hasHighlights: hasHighlights,
         hasArticle: hasArticle,
         source: source,
         savedFrom: savedFrom,
         savedBefore: savedBefore,
         attributes: attributes,
       );

  /// Returns a shallow copy of this [LinkQuery]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LinkQuery copyWith({
    Object? text = _Undefined,
    Object? archived = _Undefined,
    Object? read = _Undefined,
    List<String>? tags = const _isc.$UndefinedList<String>(),
    Object? hasHighlights = _Undefined,
    Object? hasArticle = _Undefined,
    Object? source = _Undefined,
    DateTime? savedFrom = const _isc.$UndefinedDateTime(),
    DateTime? savedBefore = const _isc.$UndefinedDateTime(),
    Object? attributes = _Undefined,
  }) {
    return LinkQuery(
      text: text is String? ? text : this.text,
      archived: archived is bool? ? archived : this.archived,
      read: read is bool? ? read : this.read,
      tags: tags is _isc.UndefinedSentinel
          ? this.tags?.map((e0) => e0).toList()
          : tags,
      hasHighlights: hasHighlights is bool?
          ? hasHighlights
          : this.hasHighlights,
      hasArticle: hasArticle is bool? ? hasArticle : this.hasArticle,
      source: source is String? ? source : this.source,
      savedFrom: savedFrom is _isc.UndefinedSentinel
          ? this.savedFrom
          : savedFrom,
      savedBefore: savedBefore is _isc.UndefinedSentinel
          ? this.savedBefore
          : savedBefore,
      attributes: attributes is String? ? attributes : this.attributes,
    );
  }
}
