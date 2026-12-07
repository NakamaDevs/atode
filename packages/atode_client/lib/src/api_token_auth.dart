import 'package:serverpod_client/serverpod_client.dart';

/// Sends the single-user API token of the Atode server as a bearer token.
///
/// Set it on the client: `client.authKeyProvider = ApiTokenAuth(token)`.
final class ApiTokenAuth implements ClientAuthKeyProvider {
  ApiTokenAuth(this.token);

  /// The token. Null sends no `Authorization` header.
  final String? token;

  @override
  Future<String?> get authHeaderValue async {
    final value = token;
    return value == null ? null : wrapAsBearerAuthHeaderValue(value);
  }
}
