import 'package:atode_desktop/src/desktop_wiring.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GH30-AC20: Open link opens only http and https', () {
    Future<List<List<String>>> opened(String url) async {
      final calls = <List<String>>[];
      await openInBrowser(
        url,
        run: (executable, arguments) async =>
            calls.add([executable, ...arguments]),
      );
      return calls;
    }

    test('an http or https URL goes to the opener', () async {
      for (final url in ['https://example.com/a', 'HTTP://example.com/b']) {
        final calls = await opened(url);
        expect(calls, hasLength(1), reason: url);
        expect(calls.single.last, url);
      }
    });

    test('any other URL opens nothing', () async {
      for (final url in [
        'file:///Applications/Calculator.app',
        '/Applications/Calculator.app',
        '-a Calculator',
        'javascript:alert(1)',
        'smb://server/share',
        'https:no-host',
        '',
      ]) {
        expect(await opened(url), isEmpty, reason: url);
      }
    });
  });
}
