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

/// The token pair of a device session (GH-54). The server shows it only
/// here, once.
abstract class DeviceTokens
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  DeviceTokens._({
    required this.accessToken,
    required this.refreshToken,
    required this.accessSeconds,
  });

  factory DeviceTokens({
    required String accessToken,
    required String refreshToken,
    required int accessSeconds,
  }) = _DeviceTokensImpl;

  factory DeviceTokens.fromJson(Map<String, dynamic> jsonSerialization) {
    return DeviceTokens(
      accessToken: jsonSerialization['accessToken'] as String,
      refreshToken: jsonSerialization['refreshToken'] as String,
      accessSeconds: jsonSerialization['accessSeconds'] as int,
    );
  }

  /// The bearer token of the API calls.
  String accessToken;

  /// Trade it for the next pair with `device.refresh`, one time.
  String refreshToken;

  /// How many seconds the access token works from now.
  int accessSeconds;

  /// Returns a shallow copy of this [DeviceTokens]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  DeviceTokens copyWith({
    String? accessToken,
    String? refreshToken,
    int? accessSeconds,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'DeviceTokens',
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'accessSeconds': accessSeconds,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'DeviceTokens',
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'accessSeconds': accessSeconds,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _DeviceTokensImpl extends DeviceTokens {
  _DeviceTokensImpl({
    required String accessToken,
    required String refreshToken,
    required int accessSeconds,
  }) : super._(
         accessToken: accessToken,
         refreshToken: refreshToken,
         accessSeconds: accessSeconds,
       );

  /// Returns a shallow copy of this [DeviceTokens]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  DeviceTokens copyWith({
    String? accessToken,
    String? refreshToken,
    int? accessSeconds,
  }) {
    return DeviceTokens(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      accessSeconds: accessSeconds ?? this.accessSeconds,
    );
  }
}
