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

/// One page of the list feed, oldest first.
abstract class LinkPage
    implements _i1.SerializableModel, _i1.ProtocolSerialization {
  LinkPage._({
    required this.links,
    required this.cursor,
    required this.hasMore,
  });

  factory LinkPage({
    required List<_i2.LinkData> links,
    required String cursor,
    required bool hasMore,
  }) = _LinkPageImpl;

  factory LinkPage.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkPage(
      links: _i3.Protocol().deserialize<List<_i2.LinkData>>(
        jsonSerialization['links'],
      ),
      cursor: jsonSerialization['cursor'] as String,
      hasMore: _i1.BoolJsonExtension.fromJson(jsonSerialization['hasMore']),
    );
  }

  List<_i2.LinkData> links;

  /// Pass it to the next list call. It is opaque to clients.
  String cursor;

  /// Whether more links follow at once.
  bool hasMore;

  /// Returns a shallow copy of this [LinkPage]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  LinkPage copyWith({List<_i2.LinkData>? links, String? cursor, bool? hasMore});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkPage',
      'links': links.toJson(valueToJson: (v) => v.toJson()),
      'cursor': cursor,
      'hasMore': hasMore,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkPage',
      'links': links.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'cursor': cursor,
      'hasMore': hasMore,
    };
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _LinkPageImpl extends LinkPage {
  _LinkPageImpl({
    required List<_i2.LinkData> links,
    required String cursor,
    required bool hasMore,
  }) : super._(links: links, cursor: cursor, hasMore: hasMore);

  /// Returns a shallow copy of this [LinkPage]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  LinkPage copyWith({
    List<_i2.LinkData>? links,
    String? cursor,
    bool? hasMore,
  }) {
    return LinkPage(
      links: links ?? this.links.map((e0) => e0.copyWith()).toList(),
      cursor: cursor ?? this.cursor,
      hasMore: hasMore ?? this.hasMore,
    );
  }
}
