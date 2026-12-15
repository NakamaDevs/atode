import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

/// A [LinkStore] that reads and writes many links in one step (GH-76).
///
/// `LinkSyncer` uses it to apply a page of pulled states with one store
/// read and one store write, instead of one of each for every link.
abstract interface class BatchLinkStore implements LinkStore {
  /// The readable links stored for [normalizedUrls]. A key with no
  /// readable link is left out.
  Future<Map<String, Link>> findAll(Iterable<String> normalizedUrls);

  /// Stores every link of [put], replacing a stored link with the same
  /// normalized url, and removes the links of [remove].
  Future<void> writeAll({
    Iterable<Link> put = const [],
    Iterable<String> remove = const [],
  });
}
