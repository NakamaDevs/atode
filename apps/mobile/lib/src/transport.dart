import 'package:cupertino_http/cupertino_http.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Which HTTP client makes the server calls (GH21-AC16).
enum TransportKind {
  /// `URLSession`. The calls use the TLS of the operating system.
  urlSession,

  /// `dart:io`, with the TLS library of the Dart runtime.
  dartIo,
}

/// The kind for [platform]. iOS and macOS share one, and each other
/// platform has the `dart:io` one.
TransportKind transportKindFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => TransportKind.urlSession,
  _ => TransportKind.dartIo,
};

/// Opens the HTTP client for one Serverpod client. Pass it as `transport`
/// to `openAtodeClient` and `openDeviceCalls`.
///
/// On iOS the session is ephemeral: it keeps no response and no cookie on
/// the disk. A response of the `device` endpoint holds tokens.
http.Client openTransport([TargetPlatform? platform]) =>
    switch (transportKindFor(platform ?? defaultTargetPlatform)) {
      TransportKind.urlSession => CupertinoClient.fromSessionConfiguration(
        URLSessionConfiguration.ephemeralSessionConfiguration(),
      ),
      TransportKind.dartIo => IOClient(),
    };
