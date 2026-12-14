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

/// The signed-in account, as the web app shows it (M8).
abstract class AccountInfo
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  AccountInfo._({
    required this.githubLogin,
    String? displayName,
    bool? hasGitHub,
  }) : displayName = displayName ?? '',
       hasGitHub = hasGitHub ?? true;

  factory AccountInfo({
    required String githubLogin,
    String? displayName,
    bool? hasGitHub,
  }) = _AccountInfoImpl;

  factory AccountInfo.fromJson(Map<String, dynamic> jsonSerialization) {
    return AccountInfo(
      githubLogin: jsonSerialization['githubLogin'] as String,
      displayName: jsonSerialization['displayName'] as String?,
      hasGitHub: jsonSerialization['hasGitHub'] == null
          ? null
          : _isc.BoolJsonExtension.fromJson(jsonSerialization['hasGitHub']),
    );
  }

  String githubLogin;

  /// The name of a passkey account, or the empty string (GH-53).
  String displayName;

  /// Whether the account has a GitHub sign-in.
  bool hasGitHub;

  /// Returns a shallow copy of this [AccountInfo]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  AccountInfo copyWith({
    String? githubLogin,
    String? displayName,
    bool? hasGitHub,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AccountInfo',
      'githubLogin': githubLogin,
      'displayName': displayName,
      'hasGitHub': hasGitHub,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'AccountInfo',
      'githubLogin': githubLogin,
      'displayName': displayName,
      'hasGitHub': hasGitHub,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _AccountInfoImpl extends AccountInfo {
  _AccountInfoImpl({
    required String githubLogin,
    String? displayName,
    bool? hasGitHub,
  }) : super._(
         githubLogin: githubLogin,
         displayName: displayName,
         hasGitHub: hasGitHub,
       );

  /// Returns a shallow copy of this [AccountInfo]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  AccountInfo copyWith({
    String? githubLogin,
    String? displayName,
    bool? hasGitHub,
  }) {
    return AccountInfo(
      githubLogin: githubLogin ?? this.githubLogin,
      displayName: displayName ?? this.displayName,
      hasGitHub: hasGitHub ?? this.hasGitHub,
    );
  }
}
