import 'dart:io';
import 'dart:typed_data';

import 'guard_config.dart';

/// The client of one request, as M9 sees it.
final class ClientAddress {
  const ClientAddress({
    required this.address,
    required this.key,
    required this.badForwardedFor,
  });

  final InternetAddress address;

  /// The rate limit key: the IPv4 address, or the `/64` of an IPv6 address
  /// (M9-AC5).
  final String key;

  /// Whether a trusted proxy sent an `X-Forwarded-For` whose rightmost entry
  /// is not an IP address (M9-AC4).
  final bool badForwardedFor;

  /// The client IP for logs.
  String get ip => address.address;
}

/// Finds the client of a request from its TCP [peer] and its
/// `X-Forwarded-For` header lines (M9-AC1 to AC5).
///
/// The header counts only when [peer] is in [trustedProxies]. Then the
/// client is its rightmost entry: the exe.dev proxy appends the address it
/// sees, and a client can forge only the entries before it. `X-Real-IP` and
/// `Forwarded` are never read, and neither is Serverpod's `remoteInfo`,
/// which takes the leftmost entry.
ClientAddress resolveClient(
  InternetAddress peer,
  Iterable<String>? forwardedFor,
  List<Cidr> trustedProxies,
) {
  final from = plainAddress(peer);
  if (forwardedFor == null || !trustedProxies.any((r) => r.contains(from))) {
    return _client(from);
  }
  final entries = forwardedFor
      .expand((line) => line.split(','))
      .map((entry) => entry.trim())
      .where((entry) => entry.isNotEmpty)
      .toList();
  if (entries.isEmpty) return _client(from);
  final last = InternetAddress.tryParse(entries.last);
  if (last == null) return _client(from, badForwardedFor: true);
  return _client(plainAddress(last));
}

ClientAddress _client(InternetAddress address, {bool badForwardedFor = false}) {
  final bytes = address.rawAddress;
  final String key;
  if (bytes.length == 4) {
    key = address.address;
  } else {
    final prefix = InternetAddress.fromRawAddress(
      Uint8List.fromList([...bytes.sublist(0, 8), ...List.filled(8, 0)]),
    );
    key = '${prefix.address}/64';
  }
  return ClientAddress(
    address: address,
    key: key,
    badForwardedFor: badForwardedFor,
  );
}
