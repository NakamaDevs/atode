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

/// The article text of one link on the wire (GH-41 step 3).
abstract class ArticleData
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ArticleData._({
    required this.normalizedUrl,
    required this.markdown,
    required this.source,
    required this.sha256,
    required this.bytes,
    required this.updatedAt,
  });

  factory ArticleData({
    required String normalizedUrl,
    required String markdown,
    required String source,
    required String sha256,
    required int bytes,
    required DateTime updatedAt,
  }) = _ArticleDataImpl;

  factory ArticleData.fromJson(Map<String, dynamic> jsonSerialization) {
    return ArticleData(
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      markdown: jsonSerialization['markdown'] as String,
      source: jsonSerialization['source'] as String,
      sha256: jsonSerialization['sha256'] as String,
      bytes: jsonSerialization['bytes'] as int,
      updatedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  String normalizedUrl;

  String markdown;

  String source;

  String sha256;

  int bytes;

  DateTime updatedAt;

  /// Returns a shallow copy of this [ArticleData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ArticleData copyWith({
    String? normalizedUrl,
    String? markdown,
    String? source,
    String? sha256,
    int? bytes,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ArticleData',
      'normalizedUrl': normalizedUrl,
      'markdown': markdown,
      'source': source,
      'sha256': sha256,
      'bytes': bytes,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ArticleData',
      'normalizedUrl': normalizedUrl,
      'markdown': markdown,
      'source': source,
      'sha256': sha256,
      'bytes': bytes,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _ArticleDataImpl extends ArticleData {
  _ArticleDataImpl({
    required String normalizedUrl,
    required String markdown,
    required String source,
    required String sha256,
    required int bytes,
    required DateTime updatedAt,
  }) : super._(
         normalizedUrl: normalizedUrl,
         markdown: markdown,
         source: source,
         sha256: sha256,
         bytes: bytes,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [ArticleData]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ArticleData copyWith({
    String? normalizedUrl,
    String? markdown,
    String? source,
    String? sha256,
    int? bytes,
    DateTime? updatedAt,
  }) {
    return ArticleData(
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      markdown: markdown ?? this.markdown,
      source: source ?? this.source,
      sha256: sha256 ?? this.sha256,
      bytes: bytes ?? this.bytes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
