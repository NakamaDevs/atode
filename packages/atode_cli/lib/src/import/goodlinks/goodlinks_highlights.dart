import 'goodlinks_cli.dart';

/// Reads every highlight of the library with `highlight search`, by
/// offset, and groups them by the `id` of their link (GH41-AC21). A
/// highlight that comes two times is kept one time.
///
/// A library has few highlights next to its links (the owner had none on
/// 2026-12-08), so the offset stays small and they fit in memory.
Future<Map<String, List<GoodLinksHighlight>>> readGoodLinksHighlights(
  GoodLinksCli cli, {
  int pageSize = 1000,
}) async {
  RangeError.checkValueInInterval(pageSize, 1, 1000, 'pageSize');
  final seen = <String>{};
  final byLink = <String, List<GoodLinksHighlight>>{};
  var offset = 0;
  while (true) {
    final page = await cli.highlights(
      GoodLinksHighlightQuery(limit: pageSize, offset: offset),
    );
    for (final highlight in page.highlights) {
      if (seen.add(highlight.id)) {
        (byLink[highlight.linkId] ??= []).add(highlight);
      }
    }
    if (!page.hasMore || page.highlights.isEmpty) return byLink;
    offset += page.highlights.length;
  }
}
