import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mcp_clients.dart';

/// The addresses of a host name.
typedef AddressLookup = Future<List<InternetAddress>> Function(String host);

/// Opens the connection to [address] for the host name [host].
typedef SocketOpener = Future<Socket> Function(
  InternetAddress address,
  int port,
  String host,
);

/// The result of [MetadataFetcher.fetch]: the JSON of the document, or
/// null when the server got none. [limited] is true when the client
/// address started too many fetches.
typedef FetchResult = ({Object? json, bool limited});

/// The most bytes of a metadata document.
const maxDocumentBytes = 5 * 1024;

/// The time for one fetch, from the name lookup to the last byte.
const fetchTimeout = Duration(seconds: 5);

/// The most fetches that one client address starts in [fetchWindow].
const maxFetches = 10;

/// The time in which [maxFetches] counts.
const fetchWindow = Duration(minutes: 10);

/// Gets Client ID Metadata Documents (GH51-AC4 to AC8).
///
/// A person who is not signed in gives the URL, so each fetch has strict
/// limits. The host must resolve only to public addresses, and the
/// connection goes to an address that was checked, so a second name lookup
/// cannot change the target. The fetch follows no redirect, takes only
/// status 200 with a JSON type, and reads at most [maxBytes].
final class MetadataFetcher {
  MetadataFetcher({
    AddressLookup? lookup,
    SocketOpener? open,
    this.timeout = fetchTimeout,
    this.maxBytes = maxDocumentBytes,
    DateTime Function()? clock,
  }) : _lookup = lookup ?? InternetAddress.lookup,
       _open = open ?? _secure,
       _clock = clock ?? (() => DateTime.now().toUtc());

  final AddressLookup _lookup;
  final SocketOpener _open;
  final DateTime Function() _clock;
  final Duration timeout;
  final int maxBytes;

  /// The start times of the fetches of each client address.
  final _started = <String, List<DateTime>>{};

  static Future<Socket> _secure(
    InternetAddress address,
    int port,
    String host,
  ) async {
    final socket = await Socket.connect(address, port, timeout: fetchTimeout);
    try {
      // The certificate is checked for the host name, not for the address.
      return await SecureSocket.secure(socket, host: host);
    } on Object {
      socket.destroy();
      rethrow;
    }
  }

  bool _allowed(String from) {
    final now = _clock();
    final limit = now.subtract(fetchWindow);
    _started.removeWhere((_, times) => times.every((t) => !t.isAfter(limit)));
    final times = _started.putIfAbsent(from, () => [])
      ..removeWhere((t) => !t.isAfter(limit));
    if (times.length >= maxFetches) return false;
    times.add(now);
    return true;
  }

  /// Gets the document at [url], a URL that `readClientIdUrl` allowed, for
  /// the client address [from].
  Future<FetchResult> fetch(Uri url, {required String from}) async {
    if (!_allowed(from)) return (json: null, limited: true);
    final client = HttpClient();
    try {
      final json = await _get(client, url).timeout(timeout);
      return (json: json, limited: false);
    } on Object {
      // A failure says nothing to the caller but "no document".
      return (json: null, limited: false);
    } finally {
      client.close(force: true);
    }
  }

  Future<Object?> _get(HttpClient client, Uri url) async {
    final addresses = await _lookup(url.host);
    if (addresses.isEmpty || !addresses.every(isPublicAddress)) return null;
    final address = addresses.first;
    client
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (uri, _, _) {
        final socket = _open(address, 443, url.host);
        return Future.value(
          ConnectionTask.fromSocket(socket, () {
            unawaited(socket.then((s) => s.destroy(), onError: (_) {}));
          }),
        );
      };
    final request = await client.getUrl(url);
    request
      ..followRedirects = false
      ..headers.set(HttpHeaders.acceptHeader, 'application/json')
      ..headers.set(HttpHeaders.userAgentHeader, 'atode-server');
    final response = await request.close();
    final type = response.headers.contentType;
    final json =
        type != null &&
        type.primaryType == 'application' &&
        (type.subType == 'json' || type.subType.endsWith('+json'));
    if (response.statusCode != HttpStatus.ok ||
        !json ||
        response.contentLength > maxBytes) {
      return null;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) return null;
    }
    return jsonDecode(utf8.decode(bytes.takeBytes()));
  }
}
