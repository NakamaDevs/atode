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

/// A session of the account: the live links with one `session:` tag
/// (GH-109).
abstract class LinkSession
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LinkSession._({
    required this.tag,
    required this.links,
    required this.savedAt,
  });

  factory LinkSession({
    required String tag,
    required int links,
    required DateTime savedAt,
  }) = _LinkSessionImpl;

  factory LinkSession.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkSession(
      tag: jsonSerialization['tag'] as String,
      links: jsonSerialization['links'] as int,
      savedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['savedAt'],
      ),
    );
  }

  /// The tag, with its prefix `session:`.
  String tag;

  /// The number of live links with the tag, archived ones included.
  int links;

  /// The newest `savedAt` of these links.
  DateTime savedAt;

  /// Returns a shallow copy of this [LinkSession]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LinkSession copyWith({String? tag, int? links, DateTime? savedAt});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkSession',
      'tag': tag,
      'links': links,
      'savedAt': savedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkSession',
      'tag': tag,
      'links': links,
      'savedAt': savedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _LinkSessionImpl extends LinkSession {
  _LinkSessionImpl({
    required String tag,
    required int links,
    required DateTime savedAt,
  }) : super._(tag: tag, links: links, savedAt: savedAt);

  /// Returns a shallow copy of this [LinkSession]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LinkSession copyWith({String? tag, int? links, DateTime? savedAt}) {
    return LinkSession(
      tag: tag ?? this.tag,
      links: links ?? this.links,
      savedAt: savedAt ?? this.savedAt,
    );
  }
}
