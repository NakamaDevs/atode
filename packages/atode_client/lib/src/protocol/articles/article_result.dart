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

/// What article.put did with one write (GH-41 step 3).
enum ArticleResult implements _isc.SerializableModel {
  /// The text is stored.
  stored,

  /// The same text was stored. Nothing changed.
  unchanged,

  /// The account has no live link with this key. Nothing changed.
  notFound,

  /// onlyIfMissing, and the link has an article. Nothing changed.
  kept;

  static ArticleResult fromJson(String name) {
    switch (name) {
      case 'stored':
        return ArticleResult.stored;
      case 'unchanged':
        return ArticleResult.unchanged;
      case 'notFound':
        return ArticleResult.notFound;
      case 'kept':
        return ArticleResult.kept;
      default:
        throw ArgumentError(
          'Value "$name" cannot be converted to "ArticleResult"',
        );
    }
  }

  @override
  String toJson() => name;

  @override
  String toString() => name;
}
