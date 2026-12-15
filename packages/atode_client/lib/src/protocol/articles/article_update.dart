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

/// One write of article.put (GH-41 step 3).
abstract class ArticleUpdate
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ArticleUpdate._({
    required this.normalizedUrl,
    required this.markdown,
    required this.source,
  });

  factory ArticleUpdate({
    required String normalizedUrl,
    required String markdown,
    required String source,
  }) = _ArticleUpdateImpl;

  factory ArticleUpdate.fromJson(Map<String, dynamic> jsonSerialization) {
    return ArticleUpdate(
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      markdown: jsonSerialization['markdown'] as String,
      source: jsonSerialization['source'] as String,
    );
  }

  String normalizedUrl;

  String markdown;

  /// A namespace name: [a-z0-9_-], as in customAttributes.
  String source;

  /// Returns a shallow copy of this [ArticleUpdate]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ArticleUpdate copyWith({
    String? normalizedUrl,
    String? markdown,
    String? source,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ArticleUpdate',
      'normalizedUrl': normalizedUrl,
      'markdown': markdown,
      'source': source,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ArticleUpdate',
      'normalizedUrl': normalizedUrl,
      'markdown': markdown,
      'source': source,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _ArticleUpdateImpl extends ArticleUpdate {
  _ArticleUpdateImpl({
    required String normalizedUrl,
    required String markdown,
    required String source,
  }) : super._(
         normalizedUrl: normalizedUrl,
         markdown: markdown,
         source: source,
       );

  /// Returns a shallow copy of this [ArticleUpdate]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ArticleUpdate copyWith({
    String? normalizedUrl,
    String? markdown,
    String? source,
  }) {
    return ArticleUpdate(
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      markdown: markdown ?? this.markdown,
      source: source ?? this.source,
    );
  }
}
