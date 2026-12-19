import 'goodlinks_cli.dart';

/// Where the import is in the GoodLinks library.
///
/// After a normal page it is the saved time [at] of the last link and the
/// [ids] read at that second: the next request asks for links after
/// [at] minus one second, and the pager drops [ids] (GH39-AC3, GH39-AC4).
/// After a full read of one second it is [exclusive]: every link of [at]
/// is read, so the next request asks for links after [at] (GH39-AC7).
final class ImportCursor {
  const ImportCursor({this.at, this.ids = const {}, this.exclusive = false});

  /// The start of the library.
  static const start = ImportCursor();

  final DateTime? at;
  final Set<String> ids;
  final bool exclusive;
}

/// What one step of the pager read.
final class PagerStep {
  const PagerStep({required this.cursor, required this.hasMore, this.warning});

  /// The cursor after this step.
  final ImportCursor cursor;
  final bool hasMore;

  /// A note for the person, with no value from the library but a time and
  /// a count (GH39-AC9).
  final String? warning;
}

/// Reads a GoodLinks library oldest first, by date and not by offset: a
/// deep offset times out in GoodLinks 4.1.2.
final class GoodLinksPager {
  GoodLinksPager(this._cli, {this.pageSize = 1000, this.secondPasses = 3}) {
    RangeError.checkValueInInterval(pageSize, 1, 1000, 'pageSize');
  }

  final GoodLinksCli _cli;
  final int pageSize;

  /// How many times a second is read when its order changes (GH39-AC9).
  final int secondPasses;

  static const _second = Duration(seconds: 1);

  /// The upper limit of each request with `--added-after`. GoodLinks 4.1.2
  /// can leave out whole seconds when `--added-after` comes with no
  /// `--added-before`: it left out 6,456 of 148,481 links of the owner's
  /// library. The same request with this limit gives them (GH41-AC50).
  static final searchEnd = DateTime.utc(2100);

  /// Reads the next step after [cursor] and gives its new links to
  /// [onLinks], in one call or, for a second with more links than a page,
  /// in one call for each request. A link comes one time.
  Future<PagerStep> next(
    ImportCursor cursor,
    Future<void> Function(List<GoodLinksLink> links) onLinks,
  ) async {
    final at = cursor.at;
    // GoodLinks shows whole seconds but compares the full time, with its
    // fraction. So a request after `at` minus one second also gives links
    // shown at that earlier second, and a request after `at` gives the
    // links of `at` again. The pager skips the links that it gave before,
    // and goes on with --offset until a page reaches past `at`.
    bool given(GoodLinksLink link) =>
        at != null &&
        (link.addedAt.isBefore(at) ||
            (link.addedAt == at &&
                (cursor.exclusive || cursor.ids.contains(link.id))));
    Set<String>? previous;
    for (var offset = 0; ; offset += pageSize) {
      final page = await _cli.search(
        GoodLinksQuery(
          limit: pageSize,
          addedAfter: at == null
              ? null
              : (cursor.exclusive ? at : at.subtract(_second)),
          addedBefore: at == null ? null : searchEnd,
          offset: offset == 0 ? null : offset,
        ),
      );
      if (page.links.isEmpty) {
        return PagerStep(cursor: cursor, hasMore: false);
      }
      final ids = {for (final link in page.links) link.id};
      if (previous != null && ids.difference(previous).isEmpty) {
        // An offset that changes nothing would never reach the end.
        throw const GoodLinksException(
          'goodlinks gave the same links for another --offset',
          tries: 1,
          firstRequest: false,
        );
      }
      previous = ids;
      final fresh = [
        for (final link in page.links)
          if (!given(link)) link,
      ];
      if (fresh.isEmpty) {
        if (!page.hasMore) return PagerStep(cursor: cursor, hasMore: false);
        continue;
      }
      final last = page.links.last.addedAt;
      if (page.hasMore && fresh.every((link) => link.addedAt == last)) {
        // The page ends inside a second that can have more links than a
        // page: read that whole second with offsets.
        return _readSecond(
          last,
          last == at ? cursor : ImportCursor(at: last),
          onLinks,
        );
      }
      await onLinks(fresh);
      return PagerStep(
        cursor: ImportCursor(
          at: last,
          ids: {
            // A page that ends in the second where it started keeps the IDs
            // of the pages before.
            if (at == last) ...cursor.ids,
            for (final link in page.links)
              if (link.addedAt == last) link.id,
          },
        ),
        hasMore: page.hasMore,
      );
    }
  }

  /// Reads every link of the second [at] with offsets. The order of links
  /// with one time is not stable in GoodLinks, so a pass that gives an ID
  /// two times can also leave a link out. Then the second is read again,
  /// and only links that no pass gave before go to [onLinks].
  Future<PagerStep> _readSecond(
    DateTime at,
    ImportCursor cursor,
    Future<void> Function(List<GoodLinksLink> links) onLinks,
  ) async {
    final given = <String>{if (cursor.at == at) ...cursor.ids};
    var repeated = false;
    for (var pass = 1; pass <= secondPasses; pass++) {
      repeated = false;
      final inPass = <String>{};
      for (var offset = 0; ; offset += pageSize) {
        final page = await _cli.search(
          GoodLinksQuery(
            limit: pageSize,
            addedAfter: at.subtract(_second),
            addedBefore: at.add(_second),
            offset: offset,
          ),
        );
        final fresh = <GoodLinksLink>[];
        var newInPass = 0;
        for (final link in page.links) {
          // The window also gives links shown at the second before `at`
          // (GoodLinks compares the fraction of a second). They count for
          // the loop guard, but they are not part of this second.
          final isNew = inPass.add(link.id);
          if (isNew) newInPass++;
          if (link.addedAt != at) continue;
          if (!isNew) repeated = true;
          if (given.add(link.id)) fresh.add(link);
        }
        if (offset > 0 && page.links.isNotEmpty && newInPass == 0) {
          // An offset that changes nothing would never reach the end.
          throw const GoodLinksException(
            'goodlinks gave the same links for another --offset',
            tries: 1,
            firstRequest: false,
          );
        }
        if (fresh.isNotEmpty) await onLinks(fresh);
        if (!page.hasMore || page.links.isEmpty) break;
      }
      if (!repeated) break;
    }
    return PagerStep(
      cursor: ImportCursor(at: at, exclusive: true),
      // The next request tells: it is empty at the end of the library.
      hasMore: true,
      warning: repeated
          ? 'The order of the links saved at ${goodLinksTime(at)} changed '
                'in each of $secondPasses reads. The import read '
                '${given.length} different links of that second, and one '
                'can be missing.'
          : null,
    );
  }
}
