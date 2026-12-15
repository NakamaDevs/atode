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
import 'package:serverpod/serverpod.dart' as _is;

/// An article call the server refuses. It changed nothing.
abstract class InvalidArticleRequest
    implements
        _is.SerializableException,
        _is.SerializableModel,
        _is.ProtocolSerialization {
  InvalidArticleRequest._({required this.message});

  factory InvalidArticleRequest({required String message}) =
      _InvalidArticleRequestImpl;

  factory InvalidArticleRequest.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return InvalidArticleRequest(
      message: jsonSerialization['message'] as String,
    );
  }

  String message;

  /// Returns a shallow copy of this [InvalidArticleRequest]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  InvalidArticleRequest copyWith({String? message});
  @override
  Map<String, dynamic> toJson() {
    return {'__className__': 'InvalidArticleRequest', 'message': message};
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {'__className__': 'InvalidArticleRequest', 'message': message};
  }

  @override
  String toString() {
    return 'InvalidArticleRequest(message: $message)';
  }
}

class _InvalidArticleRequestImpl extends InvalidArticleRequest {
  _InvalidArticleRequestImpl({required String message})
    : super._(message: message);

  /// Returns a shallow copy of this [InvalidArticleRequest]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  InvalidArticleRequest copyWith({String? message}) {
    return InvalidArticleRequest(message: message ?? this.message);
  }
}
