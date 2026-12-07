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

/// The result of saving one link: the stored link and whether it is new.
abstract class SaveOutcome
    implements _i1.SerializableModel, _i1.ProtocolSerialization {
  SaveOutcome._({required this.link, required this.created});

  factory SaveOutcome({required _i2.LinkData link, required bool created}) =
      _SaveOutcomeImpl;

  factory SaveOutcome.fromJson(Map<String, dynamic> jsonSerialization) {
    return SaveOutcome(
      link: _i3.Protocol().deserialize<_i2.LinkData>(jsonSerialization['link']),
      created: _i1.BoolJsonExtension.fromJson(jsonSerialization['created']),
    );
  }

  _i2.LinkData link;

  bool created;

  /// Returns a shallow copy of this [SaveOutcome]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  SaveOutcome copyWith({_i2.LinkData? link, bool? created});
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
    return _i1.SerializationManager.encode(this);
  }
}

class _SaveOutcomeImpl extends SaveOutcome {
  _SaveOutcomeImpl({required _i2.LinkData link, required bool created})
    : super._(link: link, created: created);

  /// Returns a shallow copy of this [SaveOutcome]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  SaveOutcome copyWith({_i2.LinkData? link, bool? created}) {
    return SaveOutcome(
      link: link ?? this.link.copyWith(),
      created: created ?? this.created,
    );
  }
}
