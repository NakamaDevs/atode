/// The variable that sets the lowest version of each client that can read
/// the link feed (GH77-AC8), such as `chrome-extension=0.12.0,mobile=0.7.0`.
const minClientVersionsVariable = 'ATODE_MIN_CLIENT_VERSIONS';

final _name = RegExp(r'^[a-z][a-z0-9-]{0,31}$');
final _version = RegExp(
  r'^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})'
  r'(-[0-9A-Za-z.-]{1,64})?(\+[0-9A-Za-z.-]{1,64})?$',
);

/// The three numbers of [version], and whether it is a pre-release.
({List<int> numbers, bool preRelease})? _parse(String version) {
  final match = _version.firstMatch(version);
  if (match == null) return null;
  return (
    numbers: [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)],
    preRelease: match.group(4) != null,
  );
}

/// Reads [minClientVersionsVariable]. An unset or empty variable gives no
/// minimum. Throws [StateError] that names the variable when an entry is
/// not `<name>=<major>.<minor>.<patch>` or a name comes twice.
ClientVersions readMinClientVersions(Map<String, String> environment) {
  final value = environment[minClientVersionsVariable]?.trim();
  if (value == null || value.isEmpty) return ClientVersions(const {});
  Never bad(String reason) => throw StateError(
    '$minClientVersionsVariable must be a comma-separated list of '
    '<name>=<major>.<minor>.<patch>, such as mobile=0.7.0. $reason '
    'It is "$value".',
  );
  final minimums = <String, String>{};
  for (final entry in value.split(',').map((e) => e.trim())) {
    final parts = entry.split('=');
    if (parts.length != 2) bad('The entry "$entry" has no single "=".');
    final name = parts[0].trim();
    final version = parts[1].trim();
    if (!_name.hasMatch(name)) bad('"$name" is not a client name.');
    final parsed = _parse(version);
    if (parsed == null || parsed.preRelease || version.contains('+')) {
      bad('"$version" is not a version of three numbers.');
    }
    if (minimums.containsKey(name)) bad('The name "$name" comes twice.');
    minimums[name] = version;
  }
  return ClientVersions(minimums);
}

/// Why the server does not serve a build.
final class ClientRefusal {
  const ClientRefusal(this.message, this.minimumVersion);

  final String message;

  /// The lowest version that the server serves, when the build has a name
  /// with a minimum.
  final String? minimumVersion;
}

/// The lowest version of each client that can read the link feed (GH-77).
///
/// An old client keeps every link under one storage key, and a full pull
/// of a large account takes it hours or passes its storage limit. A build
/// is `<name>/<version>`, such as `mobile/0.7.0`.
final class ClientVersions {
  ClientVersions(Map<String, String> minimums)
    : minimums = Map.unmodifiable(minimums);

  /// The minimums the endpoints use. `startServer` sets it from the
  /// environment.
  static ClientVersions current = ClientVersions(const {});

  /// The lowest version for each client name.
  final Map<String, String> minimums;

  /// Whether the server checks builds at all.
  bool get isOn => minimums.isNotEmpty;

  /// Returns why [build] cannot read the feed, or null when it can.
  ///
  /// With no minimum, every call passes (GH77-AC9). With a minimum, a call
  /// with no build or an unreadable one is refused (GH77-AC10), and so is
  /// a build below the minimum of its name (GH77-AC11). A pre-release of
  /// the minimum version is below it. A name with no minimum passes
  /// (GH77-AC12).
  ClientRefusal? refusal(String? build) {
    if (!isOn) return null;
    final parts = build?.split('/');
    final parsed =
        parts != null && parts.length == 2 && _name.hasMatch(parts[0])
        ? _parse(parts[1])
        : null;
    if (parsed == null) {
      return const ClientRefusal(
        'This version of Atode is too old for this server. Update Atode, '
        'then sync again.',
        null,
      );
    }
    final minimum = minimums[parts![0]];
    if (minimum == null) return null;
    final least = _parse(minimum)!.numbers;
    var order = 0;
    for (var i = 0; i < 3 && order == 0; i++) {
      order = parsed.numbers[i].compareTo(least[i]);
    }
    if (order > 0 || (order == 0 && !parsed.preRelease)) return null;
    return ClientRefusal(
      'This version of Atode is too old for this server. Update Atode to '
      'version $minimum or later, then sync again.',
      minimum,
    );
  }
}
