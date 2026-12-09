import 'dart:io';

import 'package:atode_cli/atode_cli.dart';
import 'package:test/test.dart';

void main() {
  test('GH34-AC2: the version in the code is the version in pubspec.yaml', () {
    final version = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(atodeVersion, version);
  });
}
