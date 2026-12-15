import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';

import 'link_service.dart';

/// Set to true after [removeOldLibrary] ran (GH77-AC42).
const oldLibraryRemovedKey = 'atode.store.v2';

/// Removes the link library that extension 0.12.0 and older kept in
/// `chrome.storage.local`: the single value, the `atode.link/` keys, and
/// the state of the old sync (GH77-AC42, AC43).
///
/// The states that the old sync did not send go to [outbox] first: the
/// links of its pending list and of its changes, or each link when no
/// sync ever ran. It runs once; a later call does nothing. True when it
/// found a library.
Future<bool> removeOldLibrary(KeyedStorageArea area, Outbox outbox) async {
  if (await area.get(oldLibraryRemovedKey) == true) return false;
  // The keyed store reads the single value of 0.11.0 and older too.
  final store = KeyedLinkStore(area);
  final links = {
    for (final link in await store.list(includeArchived: true))
      link.normalizedUrl: link,
  };
  final sync = await SyncStateStore(area).read();
  final unsent = <LinkState>[];
  if (sync.cursor == null) {
    // No sync ever ended, so the server has none of these links.
    for (final link in links.values) {
      unsent.add(
        (sync.changes[link.normalizedUrl] ?? const PendingChange()).stateOf(
          link,
        ),
      );
    }
  } else {
    for (final key in {...sync.pending, ...sync.changes.keys}) {
      final change = sync.changes[key] ?? const PendingChange();
      final link = links[key];
      if (change.isDelete) continue;
      if (link != null) unsent.add(change.stateOf(link));
    }
  }
  for (final change in sync.changes.values) {
    if (change.isDelete) unsent.add(change.tombstone());
  }
  await outbox.addAll(unsent);

  final oldKeys = [
    ...(await area.getPrefixed(KeyedLinkStore.keyPrefix)).keys,
    StorageAreaLinkStore.storageKey,
    SyncStateStore.key,
  ];
  await area.removeMany(oldKeys);
  await area.set(oldLibraryRemovedKey, true);
  return links.isNotEmpty || unsent.isNotEmpty;
}
