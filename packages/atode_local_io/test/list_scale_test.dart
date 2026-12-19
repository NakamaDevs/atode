// The budgets of the paged store with 150,000 links (GH-108). The numbers
// are from the compiled tool, as the apps are compiled too.
@TestOn('vm')
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('GH108-AC7: the budgets with 150,000 links', () async {
    final folder = Directory.systemTemp.createTempSync('atode-scale-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final tool = '${folder.path}/list_scale';
    final links = '${folder.path}/links';

    Future<String> run(String program, List<String> arguments) async {
      final result = await Process.run(program, arguments);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      return result.stdout as String;
    }

    await run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      'tool/list_scale.dart',
      '-o',
      tool,
    ]);
    await run(tool, ['fill', links, '150000']);
    await run(tool, ['paged', links]);
    final output = await run(tool, ['paged', links]);
    printOnFailure(output);

    double number(String label) => double.parse(
      RegExp('${RegExp.escape(label)} ([0-9.]+)').firstMatch(output)![1]!,
    );
    expect(number('first snapshot and page:'), lessThan(500));
    expect(number('page of 100 at any place: median'), lessThan(16));
    expect(
      number('second sync page: find 500 stored links:') +
          number('second sync page: write 500 links:') +
          number('second sync page: snapshot and first page:'),
      lessThan(250),
    );
    expect(number('peak rss'), lessThan(200));
  });
}
