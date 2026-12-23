import 'dart:math';

import 'package:atode_client/atode_client.dart'
    show
        AttributesResult,
        InvalidListRequest,
        LinkQuotaExceeded,
        ServerpodClientHttpException;
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart';

import 'storage_area.dart';
import 'sync_state.dart';

/// The `putAttributes` call of a server (GH-41), which replaces one
/// namespace of each link. A sync run sends the queue of [atodeNamespace]
/// values with it, after its pull (GH73-AC18, GH82-AC6).
typedef PutAttributes = Future<List<AttributesResult>> Function(
  String namespace,
  List<({String normalizedUrl, Map<String, Object?> value})> writes,
);

/// How one sync run ended.
enum SyncStatus {
  /// The server has every local change, and the local copy has the server's.
  synced,

  /// The server answered `429`. The queue is kept, and no call goes to the
  /// server before [SyncOutcome.retryAt].
  waits,

  /// The server refused the token.
  refused,

  /// Any other failure. The queue is kept.
  failed,
}

/// The result of [LinkSync.run].
final class SyncOutcome {
  const SyncOutcome.synced({required this.sent, required this.received})
    : status = SyncStatus.synced,
      retryAt = null,
      error = null;

  const SyncOutcome.waits(DateTime this.retryAt)
    : status = SyncStatus.waits,
      sent = 0,
      received = 0,
      error = null;

  const SyncOutcome.failed(String this.error, {bool refused = false})
    : status = refused ? SyncStatus.refused : SyncStatus.failed,
      sent = 0,
      received = 0,
      retryAt = null;

  final SyncStatus status;

  /// How many link states the run sent.
  final int sent;

  /// How many link states the run pulled.
  final int received;

  /// The time of the next try, in UTC, when [status] is [SyncStatus.waits].
  final DateTime? retryAt;

  /// A short reason, when the run failed. It never holds the token or a
  /// server message.
  final String? error;
}

/// A short reason for a failed run. It never repeats the error text, which
/// could hold a server message.
String describeSyncError(Object error) => switch (error) {
  _ServerChanged() => 'the server URL changed during the sync',
  // The text comes from the limit, a number (GH40-AC16).
  LinkQuotaExceeded(:final limit) =>
    'the account is full. The server keeps at most ${_grouped(limit)} '
        '${limit == 1 ? 'link' : 'links'}. Delete links to make room',
  ServerpodClientHttpException(statusCode: 401) =>
    'the server refused the token',
  ServerpodClientHttpException(:final statusCode) when statusCode > 0 =>
    'the server answered with error $statusCode',
  FormatException() => 'the server sent a link that this client cannot read',
  InvalidListRequest() => 'the server did not accept the sync position',
  _ => 'could not reach the server',
};

/// [number] with a comma between each group of three digits: 250,000.
String _grouped(int number) =>
    number.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// Another process gave the profile a new server during a run.
final class _ServerChanged implements Exception {
  const _ServerChanged();
}

/// Keeps the queue of local saves, changes, and deletes, and runs a sync:
/// it pushes the queue as link states and pulls the changes made elsewhere
/// ([sync protocol](../../../../../docs/sync-protocol.md), GH34-AC10 to
/// GH34-AC12).
///
/// It is the sync loop of the Chrome extension without its timers: a caller
/// asks for each run. Each step that reads and then writes the store or the
/// queue runs inside [lock], and no network call does. So a save in another
/// process never waits for the network, and a run never undoes it.
///
/// This folder is pure Dart. It moves to the shared package of #17.
final class LinkSync {
  LinkSync({
    required this.store,
    required this.state,
    StepLock? lock,
    DateTime Function()? clock,
    Random? random,
    Future<void> Function(Duration wait)? delay,
  }) : lock = lock ?? SerialLock(),
       _clock = clock ?? DateTime.now,
       _random = random ?? Random(),
       _delay = delay ?? Future<void>.delayed;

  final KeyedLinkStore store;
  final SyncStateStore state;

  /// Guards each read-then-write step of the store and the queue.
  final StepLock lock;

  final DateTime Function() _clock;
  final Random _random;
  final Future<void> Function(Duration wait) _delay;

  /// The longest wait after a `429`.
  static const maxRetryWait = Duration(minutes: 5);

  /// The limit of the first wait after a `429`. Each `429` in a row doubles
  /// it, up to [maxRetryWait].
  static const firstRetryWait = Duration(seconds: 2);

  /// Stores [link] and queues it for the next run. A link that is already
  /// stored stays as it is, and is not queued again.
  ///
  /// Each local step writes the queue first and the store second. If the
  /// process stops between the two, the queue names work that the store
  /// does not have, and the next sync drops it. The other order would keep
  /// a change that no sync ever sends.
  Future<SaveResult> saveLocal(Link link) => lock.run(() async {
    final key = link.normalizedUrl;
    if (await store.find(key) != null) return store.save(link);
    await _mutate((s) {
      // A new save replaces an unsent delete of the same link: the user
      // wants the link back (M11-AC17).
      final change = s.changes[key];
      final dropDelete = change != null && change.isDelete;
      return s.copyWith(
        pending: s.pending.contains(key) ? null : [...s.pending, key],
        changes: dropDelete
            ? {
                for (final entry in s.changes.entries)
                  if (entry.key != key) entry.key: entry.value,
              }
            : null,
      );
    });
    return store.save(link);
  });

  /// Sets the [atodeNamespace] value of the stored link of [normalizedUrl]
  /// to [value], and queues it for the sync (GH73-AC15, GH73-AC17). The
  /// other namespaces do not change. Returns the new link, or null when no
  /// link is stored for [normalizedUrl].
  ///
  /// Throws [ArgumentError], and changes nothing, when the attributes then
  /// break a GH-41 rule, such as the 64 KiB limit (GH73-AC16).
  Future<Link?> putAttributesLocal(
    String normalizedUrl,
    Map<String, Object?> value,
  ) => lock.run(() async {
    final before = await store.find(normalizedUrl);
    if (before == null) return null;
    final after = before.copyWith(
      customAttributes: {...before.customAttributes, atodeNamespace: value},
    );
    final queued =
        after.customAttributes[atodeNamespace]! as Map<String, Object?>;
    await _mutate(
      (s) => s.copyWith(attributes: {...s.attributes, normalizedUrl: queued}),
    );
    await store.update(after);
    return after;
  });

  /// Replaces the stored link of [normalizedUrl] with what [change] returns
  /// for it, and queues each field that differs with the time [at]. Returns
  /// the new link, or null when no link is stored for [normalizedUrl].
  Future<Link?> changeLocal(
    String normalizedUrl,
    Link Function(Link current) change,
    DateTime at,
  ) => lock.run(() async {
    final before = await store.find(normalizedUrl);
    if (before == null) return null;
    final after = change(before);
    final pending = _changeOf(before, after, at.toUtc());
    if (pending == const PendingChange()) return after;
    await _queueChanges({normalizedUrl: pending});
    await store.update(after);
    return after;
  });

  /// Does [changeLocal] for each of [normalizedUrls], with one write of the
  /// store and one of the queue (GH-126). A key with no stored link is
  /// skipped. Returns the number of links that changed.
  Future<int> changeAllLocal(
    Iterable<String> normalizedUrls,
    Link Function(Link current) change,
    DateTime at,
  ) => lock.run(() async {
    final stored = await store.findAll(normalizedUrls.toSet());
    final changes = <String, PendingChange>{};
    final links = <Link>[];
    for (final before in stored.values) {
      final after = change(before);
      final pending = _changeOf(before, after, at.toUtc());
      if (pending == const PendingChange()) continue;
      changes[before.normalizedUrl] = pending;
      links.add(after);
    }
    if (links.isEmpty) return 0;
    await _queueChanges(changes);
    await store.writeAll(put: links);
    return links.length;
  });

  /// The fields that differ between [before] and [after], with the time
  /// [at].
  static PendingChange _changeOf(Link before, Link after, DateTime at) {
    if (after.normalizedUrl != before.normalizedUrl) {
      throw ArgumentError.value(after, 'change', 'returned another link');
    }
    return PendingChange(
      readChangedAt: before.readAt == after.readAt ? null : at,
      archivedChangedAt: before.archivedAt == after.archivedAt ? null : at,
      tagsChangedAt: _sameTags(before.tags, after.tags) ? null : at,
      favoriteChangedAt: before.favorite == after.favorite ? null : at,
    );
  }

  /// Adds [changes] to the queue, after the earlier change of each link.
  Future<void> _queueChanges(Map<String, PendingChange> changes) => _mutate(
    (s) => s.copyWith(
      changes: {
        ...s.changes,
        for (final MapEntry(:key, :value) in changes.entries)
          key: s.changes[key]?.then(value) ?? value,
      },
    ),
  );

  /// Deletes the stored link of [normalizedUrl] and queues the delete with
  /// the time [at]. Returns false when no link is stored for it.
  Future<bool> deleteLocal(String normalizedUrl, DateTime at) =>
      lock.run(() async {
        final link = await store.find(normalizedUrl);
        if (link == null) return false;
        await _mutate(
          (s) => s.copyWith(
            pending: [
              for (final key in s.pending)
                if (key != normalizedUrl) key,
            ],
            changes: {
              ...s.changes,
              normalizedUrl: PendingChange.deleted(link, at.toUtc()),
            },
          ),
        );
        await store.delete(normalizedUrl);
        return true;
      });

  /// Deletes the stored archived links of [normalizedUrls] with one write
  /// of the store and one of the queue, and queues their deletes with the
  /// time [at] (GH69-AC8). A key of a live link or of no link is skipped.
  /// Returns the deleted links.
  Future<List<Link>> deleteArchivedLocal(
    Iterable<String> normalizedUrls,
    DateTime at,
  ) => lock.run(() async {
    final wanted = normalizedUrls.toSet();
    final stored = await store.findAll(wanted);
    final links = [
      for (final key in wanted)
        if (stored[key] case final link? when link.isArchived) link,
    ];
    if (links.isEmpty) return links;
    final keys = {for (final link in links) link.normalizedUrl};
    await _mutate(
      (s) => s.copyWith(
        pending: [
          for (final key in s.pending)
            if (!keys.contains(key)) key,
        ],
        changes: {
          ...s.changes,
          for (final link in links)
            link.normalizedUrl: PendingChange.deleted(link, at.toUtc()),
        },
      ),
    );
    await store.writeAll(remove: keys);
    return links;
  });

  /// Syncs with the server at [serverUrl] through [backend].
  ///
  /// A `429` keeps the queue. The run then waits and tries again, up to
  /// [tries] tries in all. After the last `429` it stores the time of the
  /// next try. A run that starts before that time makes no call
  /// (GH34-AC12). Never throws for a network or server error.
  Future<SyncOutcome> run({
    required String serverUrl,
    required SyncBackend backend,
    PutAttributes? putAttributes,
    int tries = 3,
  }) async {
    RangeError.checkNotNegative(tries - 1, 'tries');
    final start = await lock.run(() => _resetFor(serverUrl));
    final planned = start.retryAt;
    final now = _clock();
    // A planned try more than maxRetryWait ahead cannot come from a 429 of
    // this clock: the clock moved back, or the value is not valid. It does
    // not block the sync.
    if (planned != null &&
        now.isBefore(planned) &&
        planned.difference(now) <= maxRetryWait) {
      return SyncOutcome.waits(planned);
    }
    for (var attempt = 1; ; attempt++) {
      try {
        return await _once(serverUrl, backend, putAttributes);
      } on Object catch (error) {
        if (error is! ServerpodClientHttpException || error.statusCode != 429) {
          // Not a 429: the error shows, and the 429 count starts again.
          final reason = describeSyncError(error);
          await lock.run(
            () => _mutate(
              (s) => s.serverUrl == serverUrl
                  ? s.copyWith(error: reason, clearRetry: true)
                  : s,
            ),
          );
          return SyncOutcome.failed(
            reason,
            refused:
                error is ServerpodClientHttpException &&
                error.statusCode == 401,
          );
        }
        // The exe.dev proxy or the M9 guard: wait, and keep every change.
        final last = attempt >= tries;
        var wait = Duration.zero;
        DateTime? retryAt;
        await lock.run(
          () => _mutate((s) {
            if (s.serverUrl != serverUrl) return s;
            wait = retryWait(s.retries, _random);
            retryAt = last ? _clock().toUtc().add(wait) : null;
            return s.copyWith(
              clearError: true,
              retries: s.retries + 1,
              retryAt: retryAt,
            );
          }),
        );
        if (last) return SyncOutcome.waits(retryAt ?? _clock().toUtc());
        await _delay(wait);
      }
    }
  }

  /// One push and one pull.
  Future<SyncOutcome> _once(
    String serverUrl,
    SyncBackend backend,
    PutAttributes? putAttributes,
  ) async {
    SyncState ours(SyncState s) =>
        s.serverUrl == serverUrl ? s : throw const _ServerChanged();

    late final SyncState snapshot;
    // The local link of each key that this run sends, or null for none.
    final sentLinks = <String, Link?>{};
    final outgoing = await lock.run(() async {
      snapshot = ours(await state.read());
      // Only the links of the queue, never the library (GH77-AC51).
      final links = await store.findAll({
        ...snapshot.pending,
        ...snapshot.changes.keys,
      });
      // Tombstones go first. A delete that makes room in a full account
      // then reaches the server before, or with, the links that need the
      // room (GH40-AC17).
      final deletes = <LinkState>[];
      final live = <LinkState>[];
      for (final key in {...snapshot.pending, ...snapshot.changes.keys}) {
        final mine = _localState(snapshot.changes[key], links[key]);
        if (mine == null) continue;
        sentLinks[key] = links[key];
        (mine.isDeleted ? deletes : live).add(mine);
      }
      return [...deletes, ...live];
    });

    final merged = outgoing.isEmpty
        ? const <LinkState>[]
        : await backend.pushStates(outgoing);

    await lock.run(() async {
      // Sent work is done, unless the user changed the link again meanwhile.
      final sent = snapshot.pending.toSet();
      final next = await _mutate(
        (s) => ours(s).copyWith(
          pending: [
            for (final key in s.pending)
              if (!sent.contains(key)) key,
          ],
          changes: {
            for (final entry in s.changes.entries)
              if (snapshot.changes[entry.key] != entry.value)
                entry.key: entry.value,
          },
        ),
      );
      // Another process can change a link, and sync it, while this run
      // waits for the server. The answer is then older than the local
      // link, so it is not applied; the pull below brings the new state.
      final now = await store.findAll([
        for (final answer in merged) answer.key,
      ]);
      final applied = await _apply([
        for (final answer in merged)
          if (now[answer.key] == sentLinks[answer.key]) answer,
      ], next);
      if (!identical(applied, next)) await state.write(applied);
    });

    final received = await _pull(backend, snapshot.cursor, ours);

    await lock.run(
      () => _mutate(
        (s) => ours(s).copyWith(
          syncedAt: _clock().toUtc(),
          clearError: true,
          clearRetry: true,
        ),
      ),
    );

    // The queue goes after the pull, so each value is the merge of the
    // server value and the local one (GH82-AC6).
    if (putAttributes != null) {
      final wait = await _sendAttributes(putAttributes, ours);
      await lock.run(
        () => _mutate((s) => ours(s).copyWith(attributesWait: wait)),
      );
    }
    return SyncOutcome.synced(sent: outgoing.length, received: received);
  }

  /// Sends the queued [atodeNamespace] values with
  /// [putAttributes], at most [maxAttributesBatch] in one call, and removes
  /// each sent value that did not change meanwhile (GH73-AC18). Each result
  /// ends the write: `notFound` means that the server deleted the link.
  ///
  /// Returns true when the server does not know the call (GH73-AC20): a
  /// server before 0.13.0 answers HTTP 400 with a plain text body. The queue
  /// then stays, and the rest of the run goes on. A typed error, such as
  /// `InvalidAttributesRequest`, is not an `HttpException`, so it fails the
  /// run like any other error.
  Future<bool> _sendAttributes(
    PutAttributes putAttributes,
    SyncState Function(SyncState) ours,
  ) async {
    final queue = await lock.run(() async => ours(await state.read()));
    final queued = queue.attributes.entries.toList();
    for (var start = 0; start < queued.length; start += maxAttributesBatch) {
      final batch = queued.sublist(
        start,
        min(start + maxAttributesBatch, queued.length),
      );
      try {
        await putAttributes(atodeNamespace, [
          for (final entry in batch)
            (normalizedUrl: entry.key, value: entry.value),
        ]);
      } on ServerpodClientHttpException catch (error) {
        if (error.statusCode == 400) return true;
        rethrow;
      }
      final sent = {for (final entry in batch) entry.key: entry.value};
      await lock.run(
        () => _mutate(
          (s) => ours(s).copyWith(
            attributes: {
              for (final entry in s.attributes.entries)
                if (!sent.containsKey(entry.key) ||
                    !sameCustomAttributes(
                      {atodeNamespace: sent[entry.key]},
                      {atodeNamespace: entry.value},
                    ))
                  entry.key: entry.value,
            },
          ),
        ),
      );
    }
    return false;
  }

  /// The most values in one `putAttributes` call (GH-41 Decision 8).
  static const maxAttributesBatch = 100;

  /// The wait after [retries] `429` answers in a row: a random time from 0
  /// to `min(maxRetryWait, firstRetryWait × 2^retries)`, "full jitter"
  /// (GH38-AC8). No client can read `Retry-After`, so every `429` gets it.
  static Duration retryWait(int retries, Random random) {
    final limit = retries >= 8
        ? maxRetryWait
        : firstRetryWait * pow(2, retries).toInt();
    final capped = limit > maxRetryWait ? maxRetryWait : limit;
    return Duration(
      milliseconds: (random.nextDouble() * capped.inMilliseconds).floor(),
    );
  }

  /// Applies merged or pulled [incoming] states to the local store with one
  /// read and one write (M11-AC17). The caller holds [lock] and gives the
  /// [current] queue.
  ///
  /// A key with no unsent local work takes the server's state. A key with
  /// unsent work merges it with the local state, so a later local change
  /// and a save after a delete are kept. A queued atode value merges with
  /// the server's (GH82-AC8). Returns [current] with that queue; the caller
  /// stores it.
  Future<SyncState> _apply(List<LinkState> incoming, SyncState current) async {
    if (incoming.isEmpty) return current;
    final queue = {...current.attributes};
    final links = await store.findAll({
      for (final state in incoming) state.key,
    });
    final pending = current.pending.toSet();
    // The last result of each key: a link to store, or null to remove.
    final results = <String, Link?>{};
    for (final state in incoming) {
      final key = state.key;
      final change = current.changes[key];
      final local = links[key];
      final mine = _localState(change, local);
      final merged = mine == null || (change == null && !pending.contains(key))
          ? state
          : mergeLinkStates(mine, state);
      // An unsent atode value merges with the server's, and the queue
      // takes the result (GH82-AC8).
      final queued = queue[key];
      var result = merged;
      if (queued != null && !merged.isDeleted) {
        final both = mergeAtodeAttributes(atodeValueOf(merged.link), queued);
        try {
          result = merged.copyWith(
            link: merged.link.copyWith(
              customAttributes: {
                ...merged.link.customAttributes,
                atodeNamespace: both,
              },
            ),
          );
          queue[key] = both;
        } on ArgumentError {
          // The merge passes the 64 KiB limit: the local value stays.
          result = merged.copyWith(
            link: merged.link.copyWith(
              customAttributes: {
                ...merged.link.customAttributes,
                atodeNamespace: queued,
              },
            ),
          );
        }
      }
      if (result.isDeleted) {
        if (links.remove(key) != null) results[key] = null;
      } else if (local != result.link) {
        links[key] = result.link;
        results[key] = result.link;
      }
    }
    await store.writeAll(
      put: results.values.whereType<Link>(),
      remove: [
        for (final entry in results.entries)
          if (entry.value == null) entry.key,
      ],
    );
    final changed =
        queue.length != current.attributes.length ||
        queue.entries.any(
          (e) => !identical(e.value, current.attributes[e.key]),
        );
    return changed ? current.copyWith(attributes: queue) : current;
  }

  /// The state of the unsent local work on a link: the tombstone of a
  /// delete, or [local] with its change times. A local link saved after
  /// the delete wins over the delete (M11-AC2). Null when there is
  /// nothing local.
  static LinkState? _localState(PendingChange? change, Link? local) {
    if (change != null && change.isDelete) {
      final savedAgain =
          local != null && local.savedAt.isAfter(change.deletedAt!);
      return savedAgain ? LinkState.created(local) : change.tombstone();
    }
    if (local == null) return null;
    return (change ?? const PendingChange()).stateOf(local);
  }

  /// Pulls the change pages from [cursor], applies each page when it
  /// comes, and saves its cursor with it (GH77-AC52). So a first sync of a
  /// large library does not hold every link, and a stopped sync continues
  /// at its last page. Returns how many different links came.
  ///
  /// When the server refuses the cursor, as after a database reset
  /// (M4-AC11), it pulls everything again one time. Applying a state twice
  /// changes nothing, so this is safe. Throws [StateError] when a page
  /// says that more follow but gives a cursor that this pull already saw.
  Future<int> _pull(
    SyncBackend backend,
    String? cursor,
    SyncState Function(SyncState) ours,
  ) async {
    final keys = <String>{};
    var seen = <String?>{cursor};
    var again = cursor != null;
    var at = cursor;
    while (true) {
      final StatePage page;
      try {
        page = await backend.pullChanges(at);
      } on InvalidListRequest {
        if (!again) rethrow;
        again = false;
        at = null;
        seen = {null};
        continue;
      }
      if (page.hasMore && !seen.add(page.cursor)) {
        throw StateError(
          'The server says more pages follow, but it returned cursor '
          '${page.cursor} again.',
        );
      }
      await lock.run(() async {
        final applied = await _apply(page.states, ours(await state.read()));
        await state.write(applied.copyWith(cursor: page.cursor));
      });
      keys.addAll([for (final state in page.states) state.key]);
      at = page.cursor;
      if (!page.hasMore) return keys.length;
    }
  }

  /// When the state belongs to another server, starts over: every local
  /// link is to push, and the cursor is gone (M5-AC4). Unsent changes and
  /// deletes stay, so the new server gets them too (M11-AC18). The caller
  /// holds [lock].
  Future<SyncState> _resetFor(String serverUrl) async {
    final current = await state.read();
    if (current.serverUrl == serverUrl) return current;
    final links = await store.list(includeArchived: true);
    final next = SyncState(
      serverUrl: serverUrl,
      pending: [for (final link in links.reversed) link.normalizedUrl],
      changes: current.changes,
    );
    await state.write(next);
    return next;
  }

  /// Forgets the position of the last pull, and a wait after a `429`, so
  /// the next run pulls every link again. Unsent work stays. Use it after
  /// a sign-in: the new credentials can belong to another account on the
  /// same server, and its cursor is not ours. The caller holds [lock].
  Future<void> pullAgain() => _mutate(
    (s) => s.copyWith(clearCursor: true, clearRetry: true, clearError: true),
  );

  /// Reads, changes, and writes the queue. The caller holds [lock].
  Future<SyncState> _mutate(SyncState Function(SyncState) change) async {
    final next = change(await state.read());
    await state.write(next);
    return next;
  }
}

bool _sameTags(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
