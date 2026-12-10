@TestOn('vm')
library;

import 'dart:io';

import 'package:atode_mcp/atode_mcp.dart';
import 'package:test/test.dart';

void main() {
  test('GH29-AC2: the version in the code is the version in pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(atodeMcpVersion, version);
  });
}
