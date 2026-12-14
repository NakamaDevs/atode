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

/// A save or update call that would pass the link limit of the account
/// (GH-40). The server stored nothing from the call.
abstract class LinkQuotaExceeded
    implements
        _isc.SerializableException,
        _isc.SerializableModel,
        _isc.ProtocolSerialization {
  LinkQuotaExceeded._({
    required this.message,
    required this.limit,
    required this.liveLinks,
  });

  factory LinkQuotaExceeded({
    required String message,
    required int limit,
    required int liveLinks,
  }) = _LinkQuotaExceededImpl;

  factory LinkQuotaExceeded.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkQuotaExceeded(
      message: jsonSerialization['message'] as String,
      limit: jsonSerialization['limit'] as int,
      liveLinks: jsonSerialization['liveLinks'] as int,
    );
  }

  String message;

  /// The most live links the account can hold.
  int limit;

  /// The live links of the account before the call.
  int liveLinks;

  /// Returns a shallow copy of this [LinkQuotaExceeded]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LinkQuotaExceeded copyWith({String? message, int? limit, int? liveLinks});
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkQuotaExceeded',
      'message': message,
      'limit': limit,
      'liveLinks': liveLinks,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LinkQuotaExceeded',
      'message': message,
      'limit': limit,
      'liveLinks': liveLinks,
    };
  }

  @override
  String toString() {
    return 'LinkQuotaExceeded(message: $message, limit: $limit, liveLinks: $liveLinks)';
  }
}

class _LinkQuotaExceededImpl extends LinkQuotaExceeded {
  _LinkQuotaExceededImpl({
    required String message,
    required int limit,
    required int liveLinks,
  }) : super._(message: message, limit: limit, liveLinks: liveLinks);

  /// Returns a shallow copy of this [LinkQuotaExceeded]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LinkQuotaExceeded copyWith({String? message, int? limit, int? liveLinks}) {
    return LinkQuotaExceeded(
      message: message ?? this.message,
      limit: limit ?? this.limit,
      liveLinks: liveLinks ?? this.liveLinks,
    );
  }
}
