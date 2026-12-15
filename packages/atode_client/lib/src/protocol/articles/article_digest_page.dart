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

import '../articles/article_digest.dart' as _i257yy8g;

/// One page of article digests, sorted by normalizedUrl (GH-41 step 3).
abstract class ArticleDigestPage
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ArticleDigestPage._({required this.digests, required this.hasMore});

  factory ArticleDigestPage({
    required List<_i257yy8g.ArticleDigest> digests,
    required bool hasMore,
  }) = _ArticleDigestPageImpl;

  factory ArticleDigestPage.fromJson(Map<String, dynamic> jsonSerialization) {
    return ArticleDigestPage(
      digests: _icrl3z0k.Protocol().deserialize<List<_i257yy8g.ArticleDigest>>(
        jsonSerialization['digests'],
      ),
      hasMore: _isc.BoolJsonExtension.fromJson(jsonSerialization['hasMore']),
    );
  }

  List<_i257yy8g.ArticleDigest> digests;

  /// Whether more digests follow after the last one.
  bool hasMore;

  /// Returns a shallow copy of this [ArticleDigestPage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ArticleDigestPage copyWith({
    List<_i257yy8g.ArticleDigest>? digests,
    bool? hasMore,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ArticleDigestPage',
      'digests': digests.toJson(valueToJson: (v) => v.toJson()),
      'hasMore': hasMore,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ArticleDigestPage',
      'digests': digests.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'hasMore': hasMore,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _ArticleDigestPageImpl extends ArticleDigestPage {
  _ArticleDigestPageImpl({
    required List<_i257yy8g.ArticleDigest> digests,
    required bool hasMore,
  }) : super._(digests: digests, hasMore: hasMore);

  /// Returns a shallow copy of this [ArticleDigestPage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ArticleDigestPage copyWith({
    List<_i257yy8g.ArticleDigest>? digests,
    bool? hasMore,
  }) {
    return ArticleDigestPage(
      digests: digests ?? this.digests.map((e0) => e0.copyWith()).toList(),
      hasMore: hasMore ?? this.hasMore,
    );
  }
}
