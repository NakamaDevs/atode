import 'package:atode_core/atode_core.dart';

import 'link_store.dart';

/// A [LinkStore] that keeps links in memory. Tests and offline code use it.
final class InMemoryLinkStore implements LinkStore {
  @override
  Future<SaveResult> save(Link link) => throw UnimplementedError();

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) =>
      throw UnimplementedError();

  @override
  Future<Link?> find(String normalizedUrl) => throw UnimplementedError();

  @override
  Future<void> update(Link link) => throw UnimplementedError();

  @override
  Future<bool> delete(String normalizedUrl) => throw UnimplementedError();
}
