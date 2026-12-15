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

/// The digest of the article of one link (GH-41 step 3).
abstract class ArticleDigest
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ArticleDigest._({
    required this.normalizedUrl,
    required this.sha256,
    required this.bytes,
  });

  factory ArticleDigest({
    required String normalizedUrl,
    required String sha256,
    required int bytes,
  }) = _ArticleDigestImpl;

  factory ArticleDigest.fromJson(Map<String, dynamic> jsonSerialization) {
    return ArticleDigest(
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      sha256: jsonSerialization['sha256'] as String,
      bytes: jsonSerialization['bytes'] as int,
    );
  }

  String normalizedUrl;

  String sha256;

  int bytes;

  /// Returns a shallow copy of this [ArticleDigest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ArticleDigest copyWith({String? normalizedUrl, String? sha256, int? bytes});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ArticleDigest',
      'normalizedUrl': normalizedUrl,
      'sha256': sha256,
      'bytes': bytes,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ArticleDigest',
      'normalizedUrl': normalizedUrl,
      'sha256': sha256,
      'bytes': bytes,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _ArticleDigestImpl extends ArticleDigest {
  _ArticleDigestImpl({
    required String normalizedUrl,
    required String sha256,
    required int bytes,
  }) : super._(normalizedUrl: normalizedUrl, sha256: sha256, bytes: bytes);

  /// Returns a shallow copy of this [ArticleDigest]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ArticleDigest copyWith({String? normalizedUrl, String? sha256, int? bytes}) {
    return ArticleDigest(
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      sha256: sha256 ?? this.sha256,
      bytes: bytes ?? this.bytes,
    );
  }
}
