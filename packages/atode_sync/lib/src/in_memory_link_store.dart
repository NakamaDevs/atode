import 'package:atode_core/atode_core.dart';

import 'link_store.dart';

/// A [LinkStore] that keeps links in memory. Tests and offline code use it.
final class InMemoryLinkStore implements LinkStore {
  final _links = <String, Link>{};

  @override
  Future<SaveResult> save(Link link) async {
    final existing = _links[link.normalizedUrl];
    if (existing != null) {
      return SaveResult(link: existing, created: false);
    }
    _links[link.normalizedUrl] = link;
    return SaveResult(link: link, created: true);
  }

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) async {
    if (limit != null && limit < 0) {
      throw ArgumentError.value(limit, 'limit', 'must not be negative');
    }
    final links = [
      for (final link in _links.values)
        if (includeArchived || !link.isArchived) link,
    ]..sort(compareForList);
    return List.unmodifiable(
      limit == null || limit >= links.length ? links : links.take(limit),
    );
  }

  @override
  Future<Link?> find(String normalizedUrl) async => _links[normalizedUrl];

  @override
  Future<void> update(Link link) async {
    if (!_links.containsKey(link.normalizedUrl)) {
      throw LinkNotFoundException(link.normalizedUrl);
    }
    _links[link.normalizedUrl] = link;
  }

  @override
  Future<bool> delete(String normalizedUrl) async =>
      _links.remove(normalizedUrl) != null;
}
