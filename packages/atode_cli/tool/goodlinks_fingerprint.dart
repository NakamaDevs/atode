/// Prints a fingerprint of the GoodLinks library on this Mac: counts and
/// SHA-256 values only (GH-41). It runs only `link search` and
/// `highlight search`. Run it before and after a real import.
///
/// `dart run tool/goodlinks_fingerprint.dart [--goodlinks-bin <path>]`
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_cli/src/import/goodlinks/goodlinks_cli.dart';
import 'package:atode_cli/src/import/goodlinks/goodlinks_fingerprint.dart';

const _appCli = '/Applications/GoodLinks.app/Contents/MacOS/CLI/goodlinks';

Future<void> main(List<String> arguments) async {
  final at = arguments.indexOf('--goodlinks-bin');
  final executable = at >= 0 ? arguments[at + 1] : _appCli;
  final cli = GoodLinksCli((args, timeout) async {
    final result = await Process.run(executable, args).timeout(timeout);
    return GoodLinksOutput(
      result.exitCode,
      '${result.stdout}',
      '${result.stderr}',
    );
  });
  try {
    stdout.writeln(jsonEncode(await fingerprintGoodLinks(cli)));
  } on GoodLinksException catch (error) {
    // The reason holds no value from the library (GH39-AC39).
    stderr.writeln(
      'goodlinks failed after ${error.tries} tries: ${error.reason}',
    );
    exitCode = 1;
  }
}
