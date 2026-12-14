import 'dart:io';

import 'package:atode_mobile/src/transport.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';

void main() {
  test('GH21-AC16: iOS and macOS use URLSession, the others use dart:io', () {
    expect(transportKindFor(TargetPlatform.iOS), TransportKind.urlSession);
    expect(transportKindFor(TargetPlatform.macOS), TransportKind.urlSession);
    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.fuchsia,
    ]) {
      expect(
        transportKindFor(platform),
        TransportKind.dartIo,
        reason: '$platform',
      );
    }
  });

  test('GH21-AC16: the dart:io kind opens the dart:io client', () {
    final client = openTransport(TargetPlatform.android);
    addTearDown(client.close);
    expect(client, isA<IOClient>());
  });

  test('GH21-AC16: no file of the app makes the generated client', () {
    // Each connection must come from openAtodeClient or openDeviceCalls
    // with `transport: openTransport`. A direct `Client(` would use
    // dart:io on iOS again.
    final direct = RegExp(r'(?<![A-Za-z_.])Client\(');
    final found = <String>[];
    var opens = 0;
    var transports = 0;
    final files = Directory('lib').listSync(recursive: true).whereType<File>();
    for (final file in files.where((file) => file.path.endsWith('.dart'))) {
      final text = file.readAsStringSync();
      if (direct.hasMatch(text)) found.add(file.path);
      opens += RegExp(r'open(AtodeClient|DeviceCalls)\(')
          .allMatches(text)
          .length;
      transports += 'transport: openTransport'.allMatches(text).length;
    }
    expect(found, isEmpty);
    expect(opens, greaterThanOrEqualTo(2));
    expect(transports, opens);
  });
}
