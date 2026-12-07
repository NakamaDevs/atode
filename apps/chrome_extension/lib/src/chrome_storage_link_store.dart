import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'storage_area.dart';

/// A [LinkStore] that keeps every link under one key of a [StorageArea].
final class ChromeStorageLinkStore implements LinkStore {
  ChromeStorageLinkStore(this.area);

  /// The key that holds the map from normalized url to `Link.toJson`.
  static const storageKey = 'atode.links.v1';

  final StorageArea area;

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
