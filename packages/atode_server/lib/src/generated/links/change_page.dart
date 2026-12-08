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

import '../links/link_state_data.dart' as _i2;

import 'package:atode_server/src/generated/protocol.dart' as _i3;

/// One page of the change feed (M11), in change order, tombstones included.
abstract class ChangePage
    implements _i1.SerializableModel, _i1.ProtocolSerialization {
  ChangePage._({
    required this.states,
    required this.cursor,
    required this.hasMore,
  });

  factory ChangePage({
    required List<_i2.LinkStateData> states,
    required String cursor,
    required bool hasMore,
  }) = _ChangePageImpl;

  factory ChangePage.fromJson(Map<String, dynamic> jsonSerialization) {
    return ChangePage(
      states: _i3.Protocol().deserialize<List<_i2.LinkStateData>>(
        jsonSerialization['states'],
      ),
      cursor: jsonSerialization['cursor'] as String,
      hasMore: _i1.BoolJsonExtension.fromJson(jsonSerialization['hasMore']),
    );
  }

  List<_i2.LinkStateData> states;

  /// Pass it to the next changes or list call. It is opaque to clients.
  String cursor;

  /// Whether more changes follow at once.
  bool hasMore;

  /// Returns a shallow copy of this [ChangePage]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  ChangePage copyWith({
    List<_i2.LinkStateData>? states,
    String? cursor,
    bool? hasMore,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ChangePage',
      'states': states.toJson(valueToJson: (v) => v.toJson()),
      'cursor': cursor,
      'hasMore': hasMore,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ChangePage',
      'states': states.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'cursor': cursor,
      'hasMore': hasMore,
    };
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _ChangePageImpl extends ChangePage {
  _ChangePageImpl({
    required List<_i2.LinkStateData> states,
    required String cursor,
    required bool hasMore,
  }) : super._(states: states, cursor: cursor, hasMore: hasMore);

  /// Returns a shallow copy of this [ChangePage]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  ChangePage copyWith({
    List<_i2.LinkStateData>? states,
    String? cursor,
    bool? hasMore,
  }) {
    return ChangePage(
      states: states ?? this.states.map((e0) => e0.copyWith()).toList(),
      cursor: cursor ?? this.cursor,
      hasMore: hasMore ?? this.hasMore,
    );
  }
}
