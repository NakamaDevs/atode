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

import '../links/link_data.dart' as _i5k1fk6h;

/// The result of saving one link: the stored link and whether it is new.
abstract class SaveOutcome
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  SaveOutcome._({required this.link, required this.created});

  factory SaveOutcome({
    required _i5k1fk6h.LinkData link,
    required bool created,
  }) = _SaveOutcomeImpl;

  factory SaveOutcome.fromJson(Map<String, dynamic> jsonSerialization) {
    return SaveOutcome(
      link: _icrl3z0k.Protocol().deserialize<_i5k1fk6h.LinkData>(
        jsonSerialization['link'],
      ),
      created: _isc.BoolJsonExtension.fromJson(jsonSerialization['created']),
    );
  }

  _i5k1fk6h.LinkData link;

  bool created;

  /// Returns a shallow copy of this [SaveOutcome]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  SaveOutcome copyWith({_i5k1fk6h.LinkData? link, bool? created});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'SaveOutcome',
      'link': link.toJson(),
      'created': created,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'SaveOutcome',
      'link': link.toJsonForProtocol(),
      'created': created,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _SaveOutcomeImpl extends SaveOutcome {
  _SaveOutcomeImpl({required _i5k1fk6h.LinkData link, required bool created})
    : super._(link: link, created: created);

  /// Returns a shallow copy of this [SaveOutcome]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  SaveOutcome copyWith({_i5k1fk6h.LinkData? link, bool? created}) {
    return SaveOutcome(
      link: link ?? this.link.copyWith(),
      created: created ?? this.created,
    );
  }
}
