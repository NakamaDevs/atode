import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'goodlinks_cli.dart';
import 'goodlinks_highlights.dart';
import 'goodlinks_pager.dart';

/// Reads the whole GoodLinks library with `link search` and
/// `highlight search` only, and gives counts and SHA-256 values (GH-41).
///
/// Two equal results before and after an import prove that the import
/// changed nothing in GoodLinks. The result holds no ID, title, URL, tag,
/// or text. Links are read by saved time with the import pager, because a
/// deep offset is slow in GoodLinks.
Future<Map<String, Object>> fingerprintGoodLinks(GoodLinksCli cli) async {
  final pager = GoodLinksPager(cli);
  final links = <String, Map<String, Object?>>{};
  var cursor = ImportCursor.start;
  while (true) {
    final step = await pager.next(cursor, (page) async {
      for (final link in page) {
        links[link.id] = link.raw;
      }
    });
    cursor = step.cursor;
    if (!step.hasMore) break;
  }
  final highlights = {
    for (final ofLink in (await readGoodLinksHighlights(cli)).values)
      for (final highlight in ofLink) highlight.id: highlight.raw,
  };
  return {
    'links': links.length,
    'linksSha256': _digest(links),
    'highlights': highlights.length,
    'highlightsSha256': _digest(highlights),
  };
}

/// SHA-256 of the objects in ID order, each with sorted keys.
String _digest(Map<String, Map<String, Object?>> byId) {
  final ids = byId.keys.toList()..sort();
  final text = jsonEncode([for (final id in ids) _sorted(byId[id])]);
  return sha256.convert(utf8.encode(text)).toString();
}

Object? _sorted(Object? value) => switch (value) {
  final Map<Object?, Object?> map => {
    for (final key in (map.keys.map((k) => '$k').toList()..sort()))
      key: _sorted(map[key]),
  },
  final List<Object?> list => [for (final item in list) _sorted(item)],
  _ => value,
};
