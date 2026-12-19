// GH-108: the self-check counts the library, not the links in memory.
import 'package:atode_core/atode_core.dart';
import 'package:atode_desktop/src/self_check.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('GH108-AC8 the self-check counts every link', () async {
    final app = TestApp();
    await app.controller.service.links.store.writeAll(
      put: [
        for (var i = 0; i < 1500; i++)
          Link(
            url: 'https://a.example/$i',
            normalizedUrl: 'https://a.example/$i',
            title: 'Title $i',
            savedAt: DateTime.utc(2026),
            source: LinkSource.manual,
            archivedAt: i < 200 ? DateTime.utc(2026, 2) : null,
          ),
      ],
    );
    final lines = <String>[];
    expect(await selfCheck(app.controller, lines.add), 0);
    expect(lines.first, contains('1500 links'));
  });
}
