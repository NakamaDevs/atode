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

/// One page of link states in the order of the list: newest `savedAt`
/// first (GH77-AC29).
abstract class LinkStatePage
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LinkStatePage._({required this.states, this.cursor});

  factory LinkStatePage({
    required List<_ibama64r.LinkStateData> states,
    String? cursor,
  }) = _LinkStatePageImpl;

  factory LinkStatePage.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkStatePage(
      states: _icrl3z0k.Protocol().deserialize<List<_ibama64r.LinkStateData>>(
        jsonSerialization['states'],
      ),
      cursor: jsonSerialization['cursor'] as String?,
    );
  }

  /// The states. Each link has no customAttributes.
  List<_ibama64r.LinkStateData> states;

  /// Pass it to the next call for the page after this one. Null when no
  /// link follows. It is opaque to clients.
  String? cursor;

  /// Returns a shallow copy of this [LinkStatePage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LinkStatePage copyWith({
    List<_ibama64r.LinkStateData>? states,
    String? cursor,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkStatePage',
      'states': states.toJson(valueToJson: (v) => v.toJson()),
      if (cursor != null) 'cursor': cursor,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkStatePage',
      'states': states.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      if (cursor != null) 'cursor': cursor,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LinkStatePageImpl extends LinkStatePage {
  _LinkStatePageImpl({
    required List<_ibama64r.LinkStateData> states,
    String? cursor,
  }) : super._(states: states, cursor: cursor);

  /// Returns a shallow copy of this [LinkStatePage]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LinkStatePage copyWith({
    List<_ibama64r.LinkStateData>? states,
    Object? cursor = _Undefined,
  }) {
    return LinkStatePage(
      states: states ?? this.states.map((e0) => e0.copyWith()).toList(),
      cursor: cursor is String? ? cursor : this.cursor,
    );
  }
}
