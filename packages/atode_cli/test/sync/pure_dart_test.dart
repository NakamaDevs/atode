import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('GH34-AC1: no file under lib/src/sync imports dart:io, dart:ffi, or '
      'a file outside the folder', () {
    final files = Directory('lib/src/sync')
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    expect(files, isNotEmpty);
    final allowed = RegExp(
      r'''^(dart:(async|convert|math)|package:atode_(client|core|local|sync)/[a-z_]+\.dart|[a-z_]+\.dart)$''',
    );
    for (final file in files) {
      final imports = RegExp(
        r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
        multiLine: true,
      ).allMatches(file.readAsStringSync()).map((m) => m.group(1)!);
      for (final target in imports) {
        expect(
          allowed.hasMatch(target),
          isTrue,
          reason: '${file.path} imports $target',
        );
      }
    }
  });
}
