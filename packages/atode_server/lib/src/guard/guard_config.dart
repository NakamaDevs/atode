import 'dart:io';
import 'dart:typed_data';

/// A count of events in a fixed window (M9).
final class Limit {
  const Limit(this.count, this.window);

  final int count;
  final Duration window;

  /// Parses `<count>/<seconds>`, such as `600/60`. Both must be positive.
  /// Throws [StateError] that names [name].
  static Limit parse(String name, String value) {
    final parts = value.trim().split('/');
    final count = parts.length == 2 ? int.tryParse(parts[0].trim()) : null;
    final seconds = parts.length == 2 ? int.tryParse(parts[1].trim()) : null;
    if (count == null || seconds == null || count < 1 || seconds < 1) {
      throw StateError(
        '$name must be <count>/<seconds> with two positive whole numbers, '
        'such as 600/60. It is "$value".',
      );
    }
    return Limit(count, Duration(seconds: seconds));
  }
}

/// An IPv4 or IPv6 address range, such as `172.16.0.0/12`.
final class Cidr {
  Cidr._(this._network, this.prefixLength);

  final Uint8List _network;
  final int prefixLength;

  /// Parses `<address>/<prefix>` or one address. Throws [FormatException].
  factory Cidr.parse(String value) {
    final parts = value.trim().split('/');
    if (parts.length > 2) throw FormatException('Not a range: $value');
    final address = InternetAddress.tryParse(parts[0]);
    if (address == null) throw FormatException('Not an address: $value');
    final bytes = address.rawAddress;
    final max = bytes.length * 8;
    final prefix = parts.length == 2 ? int.tryParse(parts[1]) : max;
    if (prefix == null || prefix < 0 || prefix > max) {
      throw FormatException('Not a prefix length: $value');
    }
    return Cidr._(bytes, prefix);
  }

  /// Parses a comma-separated list. Throws [StateError] that names [name].
  static List<Cidr> parseList(String name, String value) {
    final entries = value
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    try {
      return [for (final entry in entries) Cidr.parse(entry)];
    } on FormatException catch (e) {
      throw StateError(
        '$name must be a comma-separated list of CIDR ranges. ${e.message}',
      );
    }
  }

  /// Whether [address] is in this range. An IPv4-mapped IPv6 address
  /// counts as its IPv4 address.
  bool contains(InternetAddress address) {
    final bytes = plainAddress(address).rawAddress;
    if (bytes.length != _network.length) return false;
    var bits = prefixLength;
    for (var i = 0; i < bytes.length && bits > 0; i++, bits -= 8) {
      final mask = bits >= 8 ? 0xff : (0xff << (8 - bits)) & 0xff;
      if ((bytes[i] & mask) != (_network[i] & mask)) return false;
    }
    return true;
  }
}

/// [address] with an IPv4-mapped IPv6 address (`::ffff:a.b.c.d`) turned
/// into the IPv4 address.
InternetAddress plainAddress(InternetAddress address) {
  final bytes = address.rawAddress;
  if (bytes.length != 16) return address;
  for (var i = 0; i < 10; i++) {
    if (bytes[i] != 0) return address;
  }
  if (bytes[10] != 0xff || bytes[11] != 0xff) return address;
  return InternetAddress.fromRawAddress(bytes.sublist(12));
}

/// What a bot score above the block score does (M9).
enum BotMode { log, block }

/// The M9 limits and ranges. [GuardConfig.fromEnvironment] reads them.
final class GuardConfig {
  GuardConfig({
    required this.ipLimit,
    required this.tokenLimit,
    required this.authFailureLimit,
    required this.botLogScore,
    required this.botBlockScore,
    required this.botWindow,
    required this.botMode,
    required this.maxKeys,
    required this.trustedProxies,
    required this.blockedRanges,
  });

  /// The production values.
  static final defaults = GuardConfig.fromEnvironment(const {});

  final Limit ipLimit;
  final Limit tokenLimit;
  final Limit authFailureLimit;
  final int botLogScore;
  final int botBlockScore;

  /// The window of a bot score, and how long a token stays known-good.
  final Duration botWindow;
  final BotMode botMode;

  /// The most keys in each counter table.
  final int maxKeys;
  final List<Cidr> trustedProxies;
  final List<Cidr> blockedRanges;

  /// Reads the `ATODE_RATE_*`, `ATODE_BOT_*`, `ATODE_TRUSTED_PROXIES`, and
  /// `ATODE_BLOCKED_RANGES` variables. An unset or empty variable takes its
  /// default. Throws [StateError] that names a bad variable (M9-AC6).
  factory GuardConfig.fromEnvironment(Map<String, String> environment) {
    String read(String name, String fallback) {
      final value = environment[name]?.trim();
      return value == null || value.isEmpty ? fallback : value;
    }

    int positive(String name, String fallback) {
      final value = read(name, fallback);
      final number = int.tryParse(value);
      if (number == null || number < 1) {
        throw StateError(
          '$name must be a positive whole number. It is "$value".',
        );
      }
      return number;
    }

    final mode = read('ATODE_BOT_MODE', 'block');
    final botMode = switch (mode) {
      'block' => BotMode.block,
      'log' => BotMode.log,
      _ => throw StateError(
        'ATODE_BOT_MODE must be block or log. It is "$mode".',
      ),
    };

    return GuardConfig(
      ipLimit: Limit.parse('ATODE_RATE_IP', read('ATODE_RATE_IP', '600/60')),
      tokenLimit: Limit.parse(
        'ATODE_RATE_TOKEN',
        read('ATODE_RATE_TOKEN', '300/60'),
      ),
      authFailureLimit: Limit.parse(
        'ATODE_RATE_AUTH_FAILURES',
        read('ATODE_RATE_AUTH_FAILURES', '10/600'),
      ),
      botLogScore: positive('ATODE_BOT_LOG_SCORE', '10'),
      botBlockScore: positive('ATODE_BOT_BLOCK_SCORE', '50'),
      botWindow: Duration(seconds: positive('ATODE_BOT_WINDOW', '600')),
      botMode: botMode,
      maxKeys: positive('ATODE_RATE_MAX_KEYS', '50000'),
      trustedProxies: Cidr.parseList(
        'ATODE_TRUSTED_PROXIES',
        read('ATODE_TRUSTED_PROXIES', '127.0.0.0/8,::1/128,172.16.0.0/12'),
      ),
      blockedRanges: Cidr.parseList(
        'ATODE_BLOCKED_RANGES',
        read('ATODE_BLOCKED_RANGES', ''),
      ),
    );
  }
}
