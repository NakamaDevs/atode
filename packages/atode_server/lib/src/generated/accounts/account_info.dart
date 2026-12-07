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

/// The signed-in account, as the web app shows it (M8).
abstract class AccountInfo
    implements _i1.SerializableModel, _i1.ProtocolSerialization {
  AccountInfo._({required this.githubLogin});

  factory AccountInfo({required String githubLogin}) = _AccountInfoImpl;

  factory AccountInfo.fromJson(Map<String, dynamic> jsonSerialization) {
    return AccountInfo(githubLogin: jsonSerialization['githubLogin'] as String);
  }

  String githubLogin;

  /// Returns a shallow copy of this [AccountInfo]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  AccountInfo copyWith({String? githubLogin});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'AccountInfo', 'githubLogin': githubLogin};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'AccountInfo', 'githubLogin': githubLogin};
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _AccountInfoImpl extends AccountInfo {
  _AccountInfoImpl({required String githubLogin})
    : super._(githubLogin: githubLogin);

  /// Returns a shallow copy of this [AccountInfo]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  AccountInfo copyWith({String? githubLogin}) {
    return AccountInfo(githubLogin: githubLogin ?? this.githubLogin);
  }
}
