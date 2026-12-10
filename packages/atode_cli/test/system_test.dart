@TestOn('mac-os || linux')
library;

import 'dart:async';

import 'package:atode_cli/atode_cli.dart';
import 'package:test/test.dart';

void main() {
  const short = Duration(seconds: 20);

  test(
    'runProgram gives the exit code, the output, and the error output',
    () async {
      final result = await runProgram('/bin/sh', [
        '-c',
        'printf out; printf err >&2; exit 3',
      ], short);
      expect(result.exitCode, 3);
      expect(result.stdout, 'out');
      expect(result.stderr, 'err');
    },
  );

  test('runProgram takes an argument as it is, with no shell', () async {
    final result = await runProgram('/bin/echo', [r'$(id) `id` ; id'], short);
    expect(result.stdout, '\$(id) `id` ; id\n');
  });

  test('runProgram reads more output than a pipe holds', () async {
    final result = await runProgram('/bin/sh', [
      '-c',
      'i=0; while [ \$i -lt 20000 ]; do echo 0123456789012345678901234567890123456789; i=\$((i+1)); done',
    ], short);
    expect(result.exitCode, 0);
    expect(result.stdout.length, 20000 * 41);
  });

  test('runProgram gives no text for output that is not UTF-8, and does '
      'not fail', () async {
    final result = await runProgram('/bin/sh', [
      '-c',
      r"printf '\377\376abc'; sleep 1",
    ], short);
    expect(result.exitCode, 0);
    expect(result.stdout, '');
  });

  test('runProgram stops a program that does not end in time', () async {
    final watch = Stopwatch()..start();
    await expectLater(
      runProgram('/bin/sh', ['-c', 'sleep 30'], const Duration(seconds: 1)),
      throwsA(isA<TimeoutException>()),
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });

  test(
    'runProgram does not wait for a helper that keeps the pipe open',
    () async {
      final watch = Stopwatch()..start();
      final result = await runProgram('/bin/sh', [
        '-c',
        'sleep 30 & echo done',
      ], short);
      expect(result.exitCode, 0);
      expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
    },
  );
}
