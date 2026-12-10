import 'storage_area.dart';

/// Where a client syncs: the Atode server URL and its API token.
final class SyncSettings {
  const SyncSettings._(this.serverUrl, this.token);

  /// Checks and cleans what the user typed (M5-AC1).
  ///
  /// [serverUrl] must be absolute `http` or `https`, with a host and without
  /// user info, query, or fragment. The result ends with `/`, which the
  /// Serverpod client needs. [token] must have at least [minTokenLength]
  /// characters, as the server requires. Throws [FormatException] otherwise.
  factory SyncSettings.parse({
    required String serverUrl,
    required String token,
  }) {
    final text = parseServerUrl(serverUrl);
    final cleanToken = token.trim();
    if (cleanToken.length < minTokenLength) {
      throw const FormatException(
        'The token needs at least $minTokenLength characters.',
      );
    }
    return SyncSettings._(text, cleanToken);
  }

  /// Checks and cleans a server URL alone, as [SyncSettings.parse] does.
  /// Throws [FormatException] for a URL that is not valid.
  static String parseServerUrl(String serverUrl) {
    final url = Uri.tryParse(serverUrl.trim());
    if (url == null ||
        !(url.isScheme('http') || url.isScheme('https')) ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment) {
      throw const FormatException(
        'Enter an http or https URL with a host, and no ? or # part.',
      );
    }
    final text = '$url';
    return text.endsWith('/') ? text : '$text/';
  }

  /// These settings with another token: the refresh token after a trade or
  /// a rotation (GH54-AC38).
  SyncSettings withToken(String token) => SyncSettings._(serverUrl, token);

  /// The server refuses shorter tokens (M4-AC13).
  static const minTokenLength = 32;

  /// The server URL, ending with `/`.
  final String serverUrl;

  /// The credential of the device: the `atode_` token that the person
  /// pasted, and after the trade the refresh token of the device session
  /// (GH-54). Never log it and never show it.
  final String token;

  Map<String, Object?> toJson() => {'serverUrl': serverUrl, 'token': token};

  /// Reads [json] from storage, or returns null when it is not valid.
  static SyncSettings? fromJson(Object? json) {
    if (json is! Map) return null;
    final serverUrl = json['serverUrl'];
    final token = json['token'];
    if (serverUrl is! String || token is! String) return null;
    try {
      return SyncSettings.parse(serverUrl: serverUrl, token: token);
    } on FormatException {
      return null;
    }
  }
}

/// Where a client keeps its [SyncSettings] (GH17-AC5).
///
/// Each client gives its own: the extension keeps them in
/// `chrome.storage.local`, and a mobile app can keep the token in its secure
/// storage, apart from the links.
abstract interface class SyncSettingsStore {
  /// The stored settings, or null when there are none or they are not valid.
  Future<SyncSettings?> read();

  Future<void> write(SyncSettings settings);

  Future<void> clear();
}

/// Keeps [SyncSettings] under one key of a [StorageArea] (M5-AC1).
///
/// The extension gives it `chrome.storage.local`, never
/// `chrome.storage.sync`, so the token stays on this computer.
final class StorageAreaSyncSettings implements SyncSettingsStore {
  StorageAreaSyncSettings(this.area);

  static const key = 'atode.settings.v1';

  final StorageArea area;

  @override
  Future<SyncSettings?> read() async =>
      SyncSettings.fromJson(await area.get(key));

  @override
  Future<void> write(SyncSettings settings) => area.set(key, settings.toJson());

  @override
  Future<void> clear() => area.remove(key);
}
