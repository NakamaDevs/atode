import 'package:flutter/foundation.dart';

/// This app as a client of the server (GH-22): one for each platform.
enum AppClient {
  ios(
    id: 'atode-ios',
    label: 'iPhone app',
    redirectPath: '/app/oauth/ios',
    device: 'phone',
    system: 'iOS',
  ),
  android(
    id: 'atode-android',
    label: 'Android app',
    redirectPath: '/app/oauth/android',
    device: 'device',
    system: 'Android',
  );

  const AppClient({
    required this.id,
    required this.label,
    required this.redirectPath,
    required this.device,
    required this.system,
  });

  /// The client of the platform that the app runs on.
  static AppClient get current =>
      defaultTargetPlatform == TargetPlatform.android ? android : ios;

  /// The `client_id` on the server.
  final String id;

  /// The label in the device list.
  final String label;

  /// The path of the `https` redirect of the hand-off (GH22-AC8).
  final String redirectPath;

  /// How a message names the device. An Android device can be a tablet.
  final String device;

  /// The name of the system in a message.
  final String system;

  /// The message when the system or the browser does not accept this app
  /// for [host]: another signing certificate, or a server that does not
  /// name the app (GH22-AC21).
  static String unverified(String host) =>
      'This sign-in needs the app from Google Play and a server that is set '
      'up for it. Use a token for $host.';
}
