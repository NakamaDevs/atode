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

/// One write of link.putAttributes (GH-41): the namespace of one link and
/// its new value.
abstract class AttributesUpdate
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  AttributesUpdate._({
    required this.normalizedUrl,
    required this.namespace,
    required this.value,
  });

  factory AttributesUpdate({
    required String normalizedUrl,
    required String namespace,
    required String value,
  }) = _AttributesUpdateImpl;

  factory AttributesUpdate.fromJson(Map<String, dynamic> jsonSerialization) {
    return AttributesUpdate(
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      namespace: jsonSerialization['namespace'] as String,
      value: jsonSerialization['value'] as String,
    );
  }

  /// The key of the link, as atode_core normalizeUrl gives it.
  String normalizedUrl;

  /// The namespace to replace, for example goodlinks.
  String namespace;

  /// The new value of the namespace: the JSON text of an object. The server
  /// sets its "source" and "importedAt" members.
  String value;

  /// Returns a shallow copy of this [AttributesUpdate]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  AttributesUpdate copyWith({
    String? normalizedUrl,
    String? namespace,
    String? value,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AttributesUpdate',
      'normalizedUrl': normalizedUrl,
      'namespace': namespace,
      'value': value,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'AttributesUpdate',
      'normalizedUrl': normalizedUrl,
      'namespace': namespace,
      'value': value,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _AttributesUpdateImpl extends AttributesUpdate {
  _AttributesUpdateImpl({
    required String normalizedUrl,
    required String namespace,
    required String value,
  }) : super._(
         normalizedUrl: normalizedUrl,
         namespace: namespace,
         value: value,
       );

  /// Returns a shallow copy of this [AttributesUpdate]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  AttributesUpdate copyWith({
    String? normalizedUrl,
    String? namespace,
    String? value,
  }) {
    return AttributesUpdate(
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      namespace: namespace ?? this.namespace,
      value: value ?? this.value,
    );
  }
}
