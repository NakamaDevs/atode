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

import '../links/link_state_data.dart' as _ibama64r;

/// One page of the change feed (M11), in change order, tombstones included.
abstract class ChangePage
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ChangePage._({
    required this.states,
    required this.cursor,
    required this.hasMore,
  });

  factory ChangePage({
    required List<_ibama64r.LinkStateData> states,
    required String cursor,
    required bool hasMore,
  }) = _ChangePageImpl;

  factory ChangePage.fromJson(Map<String, dynamic> jsonSerialization) {
    return ChangePage(
      states: _icrl3z0k.Protocol().deserialize<List<_ibama64r.LinkStateData>>(
        jsonSerialization['states'],
      ),
      cursor: jsonSerialization['cursor'] as String,
      hasMore: _isc.BoolJsonExtension.fromJson(jsonSerialization['hasMore']),
    );
  }

  List<_ibama64r.LinkStateData> states;

  /// Pass it to the next changes or list call. It is opaque to clients.
  String cursor;

  /// Whether more changes follow at once.
  bool hasMore;

  /// Returns a shallow copy of this [ChangePage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ChangePage copyWith({
    List<_ibama64r.LinkStateData>? states,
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
    return _isc.SerializationManager.encode(this);
  }
}

class _ChangePageImpl extends ChangePage {
  _ChangePageImpl({
    required List<_ibama64r.LinkStateData> states,
    required String cursor,
    required bool hasMore,
  }) : super._(states: states, cursor: cursor, hasMore: hasMore);

  /// Returns a shallow copy of this [ChangePage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ChangePage copyWith({
    List<_ibama64r.LinkStateData>? states,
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
