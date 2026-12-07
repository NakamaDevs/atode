import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:serverpod/serverpod.dart';

/// The server's [LinkStore] on the `link` table.
class PostgresLinkStore implements LinkStore {
  PostgresLinkStore(this._session);

  // ignore: unused_field
  final Session _session;

  @override
  Future<SaveResult> save(Link link) => throw UnimplementedError('save');

  @override
  Future<List<Link>> list({bool includeArchived = false, int? limit}) =>
      throw UnimplementedError('list');

  @override
  Future<Link?> find(String normalizedUrl) => throw UnimplementedError('find');

  @override
  Future<void> update(Link link) => throw UnimplementedError('update');

  @override
  Future<bool> delete(String normalizedUrl) =>
      throw UnimplementedError('delete');
}
