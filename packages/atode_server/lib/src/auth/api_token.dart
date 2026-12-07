import 'package:serverpod/serverpod.dart';

/// The name of the password that holds the single-user API token.
const apiTokenPassword = 'atodeApiToken';

/// The shortest API token the server accepts.
const minApiTokenLength = 32;

/// Returns the API token from [getPassword], or throws [StateError] when it
/// is missing or shorter than [minApiTokenLength].
String requireApiToken(String? Function(String name) getPassword) =>
    throw UnimplementedError('requireApiToken');

/// An authentication handler that accepts only [expected].
AuthenticationHandler apiTokenHandler(String expected) =>
    (session, token) => throw UnimplementedError('apiTokenHandler');
