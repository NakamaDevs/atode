/// The web page of [serverUrl] that deletes the signed-in account, with a
/// sign-in first when needed. The apps open it in the browser, so the
/// deletion runs on the server that holds the account, also on a
/// self-hosted server.
///
/// Throws [FormatException] when [serverUrl] is not an `http` or `https`
/// address.
Uri accountDeletionPage(String serverUrl) {
  final server = Uri.tryParse(serverUrl.trim());
  if (server == null ||
      (server.scheme != 'https' && server.scheme != 'http') ||
      server.host.isEmpty) {
    throw FormatException('Not a server address', serverUrl);
  }
  final path = server.path.endsWith('/') ? server.path : '${server.path}/';
  return Uri(
    scheme: server.scheme,
    host: server.host,
    port: server.hasPort ? server.port : null,
    path: '${path}delete-account',
  );
}
