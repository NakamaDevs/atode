import 'dart:convert';

import 'webauthn.dart';

/// The environment variable of the relying party ID (GH-53). Empty means
/// the host of the public origin.
const passkeyRpIdVariable = 'ATODE_PASSKEY_RP_ID';

/// The environment variable of the extra origins that may use passkeys,
/// comma separated (GH53-AC10).
const passkeyOriginsVariable = 'ATODE_PASSKEY_ORIGINS';

/// The environment variable of the iOS apps that may use passkeys, comma
/// separated, each `<team id>.<bundle id>` (GH53-AC18).
const iosAppIdsVariable = 'ATODE_IOS_APP_IDS';

/// The environment variable of the origins that the iOS app may send in
/// a passkey sign-in, comma separated (GH-22). Empty means that the server
/// refuses every iOS sign-in, and logs the signed origin (GH22-AC1).
const iosPasskeyOriginsVariable = 'ATODE_IOS_PASSKEY_ORIGINS';

/// The client of the iOS app (GH-22).
const iosClientId = 'atode-ios';

/// The client of the Android app (GH-22). Its passkey origins are the
/// certificates of [androidAppsVariable].
const androidClientId = 'atode-android';

/// The environment variable of the Android apps that may use passkeys,
/// comma separated, each `<package>=<fingerprint>` with the SHA-256
/// fingerprint of the signing certificate as 64 hexadecimal digits, with
/// or without colons. More fingerprints follow with `+` (GH53-AC18).
const androidAppsVariable = 'ATODE_ANDROID_APPS';

/// An Android app and the fingerprints of its signing certificates.
typedef AndroidApp = ({String packageName, List<String> fingerprints});

/// The passkey settings of the server (GH-53).
final class PasskeyConfig {
  PasskeyConfig({
    required this.relyingParty,
    required this.iosAppIds,
    required this.androidApps,
    this.appOrigins = const {
      iosClientId: <String>{},
      androidClientId: <String>{},
    },
  });

  final RelyingParty relyingParty;

  /// The origins that each app client may send in a passkey sign-in
  /// (GH-22). A challenge bound to an app uses this list only, not the
  /// web list.
  final Map<String, Set<String>> appOrigins;
  final List<String> iosAppIds;
  final List<AndroidApp> androidApps;

  /// The body of `/.well-known/apple-app-site-association`, or null with
  /// no iOS app.
  String? get appleAppSiteAssociation => iosAppIds.isEmpty
      ? null
      : jsonEncode({
          'webcredentials': {'apps': iosAppIds},
          // The hand-off redirect of the iOS app (GH22-AC10).
          'applinks': {
            'details': [
              {
                'appIDs': iosAppIds,
                'components': [
                  {'/': '/app/oauth/ios'},
                ],
              },
            ],
          },
        });

  /// The body of `/.well-known/assetlinks.json`, or null with no Android
  /// app.
  String? get assetLinks => androidApps.isEmpty
      ? null
      : jsonEncode([
          for (final app in androidApps)
            {
              'relation': [
                'delegate_permission/common.handle_all_urls',
                'delegate_permission/common.get_login_creds',
              ],
              'target': {
                'namespace': 'android_app',
                'package_name': app.packageName,
                'sha256_cert_fingerprints': app.fingerprints,
              },
            },
        ]);
}

final _androidOrigin = RegExp(r'^android:apk-key-hash:[A-Za-z0-9_-]{43}$');
final _extensionOrigin = RegExp(r'^chrome-extension://[a-p]{32}$');
final _iosAppId = RegExp(r'^[A-Z0-9]{10}\.[A-Za-z0-9.-]{1,155}$');
final _androidPackage = RegExp(
  r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
);
final _appOrigin = RegExp(r'^[a-z][a-z0-9+.-]*:[\x21-\x2b\x2d-\x7e]{1,200}$');
final _fingerprint = RegExp(r'^[0-9A-F]{64}$');
final _hostName = RegExp(r'^[a-z0-9]([a-z0-9.-]{0,251}[a-z0-9])?$');

/// Checks the passkey settings of [environment] before the server starts,
/// so a bad one stops the start and not each sign-in (GH53-AC10).
///
/// With [publicOrigin], the check is the one of [readPasskeyConfig]. With
/// null, the origin is not known yet: the relying party ID and the web
/// origins wait for the first request, and the other entries are checked
/// now.
///
/// Throws [StateError], naming the variable, on a bad entry.
void checkPasskeySettings(
  Map<String, String> environment, {
  required Uri? publicOrigin,
}) {
  if (publicOrigin != null) {
    readPasskeyConfig(environment, publicOrigin: publicOrigin);
    return;
  }
  readPasskeyConfig(
    {
      ...environment,
      passkeyOriginsVariable: _list(environment[passkeyOriginsVariable])
          .where(
            (entry) =>
                !entry.startsWith('http://') && !entry.startsWith('https://'),
          )
          .join(','),
    }..remove(passkeyRpIdVariable),
    publicOrigin: Uri.parse('http://localhost'),
  );
}

/// Reads the passkey settings from [environment] for the server at
/// [publicOrigin].
///
/// The public origin is always an allowed origin. Each entry of
/// `ATODE_PASSKEY_ORIGINS` must be the public origin, an
/// `android:apk-key-hash:` value with 43 base64url characters, or a
/// `chrome-extension://` origin with a 32-letter ID (GH53-AC10).
///
/// Throws [StateError], naming the variable, on a bad entry.
PasskeyConfig readPasskeyConfig(
  Map<String, String> environment, {
  required Uri publicOrigin,
}) {
  final origin = publicOrigin.origin;
  final rpId = (environment[passkeyRpIdVariable] ?? '').trim().toLowerCase();
  if (rpId.isNotEmpty) {
    final host = publicOrigin.host.toLowerCase();
    if (!_hostName.hasMatch(rpId) ||
        (host != rpId && !host.endsWith('.$rpId'))) {
      throw StateError(
        '$passkeyRpIdVariable must be the host of the public origin or a '
        'parent domain of it, not "$rpId".',
      );
    }
  }
  final origins = {origin};
  for (final entry in _list(environment[passkeyOriginsVariable])) {
    if (entry != origin &&
        !_androidOrigin.hasMatch(entry) &&
        !_extensionOrigin.hasMatch(entry)) {
      throw StateError(
        '$passkeyOriginsVariable has a bad entry: "$entry". Use the public '
        'origin, android:apk-key-hash:<43 base64url characters>, or '
        'chrome-extension://<32 letters>.',
      );
    }
    origins.add(entry);
  }
  final iosOrigins = <String>{};
  for (final entry in _list(environment[iosPasskeyOriginsVariable])) {
    if (!_appOrigin.hasMatch(entry) ||
        ((entry.startsWith('http://') || entry.startsWith('https://')) &&
            Uri.tryParse(entry)?.origin != entry)) {
      throw StateError(
        '$iosPasskeyOriginsVariable has a bad entry: "$entry". Use the '
        'exact origin that the iOS app sends, for example the public '
        'origin.',
      );
    }
    iosOrigins.add(entry);
  }
  final ios = _list(environment[iosAppIdsVariable]);
  for (final entry in ios) {
    if (!_iosAppId.hasMatch(entry)) {
      throw StateError(
        '$iosAppIdsVariable has a bad entry: "$entry". Use '
        '<team id>.<bundle id>.',
      );
    }
  }
  final android = <AndroidApp>[];
  for (final entry in _list(environment[androidAppsVariable])) {
    final parts = entry.split('=');
    final prints = parts.length == 2
        ? [
            for (final print in parts[1].split('+'))
              print.replaceAll(':', '').toUpperCase(),
          ]
        : const <String>[];
    if (parts.length != 2 ||
        !_androidPackage.hasMatch(parts[0]) ||
        prints.isEmpty ||
        prints.any((print) => !_fingerprint.hasMatch(print))) {
      throw StateError(
        '$androidAppsVariable has a bad entry: "$entry". Use '
        '<package>=<64 hexadecimal digits>, with + before each more '
        'fingerprint.',
      );
    }
    android.add((
      packageName: parts[0],
      fingerprints: [
        for (final print in prints)
          [for (var i = 0; i < 64; i += 2) print.substring(i, i + 2)].join(':'),
      ],
    ));
  }
  return PasskeyConfig(
    relyingParty: RelyingParty(
      id: rpId.isEmpty ? publicOrigin.host.toLowerCase() : rpId,
      origins: origins,
    ),
    iosAppIds: ios,
    androidApps: android,
    appOrigins: {
      iosClientId: iosOrigins,
      androidClientId: {
        for (final app in android) ...app.fingerprints.map(_keyHashOrigin),
      },
    },
  );
}

/// The origin that Android puts in a passkey answer of an app with the
/// certificate [fingerprint], in colon form (GH22-AC4).
String _keyHashOrigin(String fingerprint) {
  final bytes = [
    for (final byte in fingerprint.split(':')) int.parse(byte, radix: 16),
  ];
  return 'android:apk-key-hash:'
      '${base64Url.encode(bytes).replaceAll('=', '')}';
}

List<String> _list(String? value) => [
  for (final part in (value ?? '').split(','))
    if (part.trim().isNotEmpty) part.trim(),
];
