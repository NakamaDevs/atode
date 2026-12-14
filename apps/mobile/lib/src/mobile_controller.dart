import 'dart:async';

import 'package:atode_core/atode_core.dart';
import 'package:atode_local/atode_local.dart';
import 'package:atode_sync/atode_sync.dart';
import 'package:flutter/foundation.dart';

import 'pigeon/share_api.g.dart';
import 'share_text.dart';

/// The state of the app: the saved links and the status line.
///
/// Version 0.1.0 has no sign-in and no sync (#20). A new link is still
/// recorded as a link to push in the extension's `SyncState`, so #20 pushes
/// it with no migration (V2-AC8, GH18-AC4).
final class MobileController extends ChangeNotifier {
  MobileController._(this._store, this._saver);

  /// A controller on [area].
  factory MobileController.open(
    StorageArea area, {
    DateTime Function()? clock,
  }) {
    final store = StorageAreaLinkStore(area);
    final syncer = LinkSyncer(
      store: store,
      settings: const _NoSettings(),
      state: SyncStateStore(area),
      open: (_) => throw StateError('This version does not sync.'),
      clock: clock,
      timer: (_, _) => _NoTimer(),
    );
    final saver = LinkSaver(
      store,
      // No source names the phone yet: see the GH-18 spec, decision 1.
      source: LinkSource.manual,
      clock: clock,
      onCreated: (link) => unawaited(syncer.linkCreated(link.normalizedUrl)),
    );
    return MobileController._(store, saver);
  }

  final LinkStore _store;
  final LinkSaver _saver;

  /// The saved links, newest first.
  List<Link> links = const [];

  /// The result of the last share, or null before the first one.
  String? status;

  /// Reads the saved links.
  Future<void> load() async {
    links = await _store.list(includeArchived: true);
    notifyListeners();
  }

  /// Saves the link of a share and sets [status] (V2-AC7).
  ///
  /// Returns false only when the save failed, so the iOS inbox keeps the
  /// file for the next try (GH19-AC6).
  Future<bool> receive(SharedItem item) async {
    final found = linkFromShare(item);
    var handled = true;
    if (found == null) {
      status = 'No link to save';
    } else {
      final outcome = await _saver.save(url: found.url, title: found.title);
      handled = outcome != SaveOutcome.failed;
      status = switch (outcome) {
        SaveOutcome.created => 'Saved',
        SaveOutcome.duplicate => 'Already saved',
        SaveOutcome.refused => 'No link to save',
        SaveOutcome.failed => 'The link was not saved.',
      };
    }
    try {
      links = await _store.list(includeArchived: true);
    } on Object {
      // Keep the list that the screen shows.
    }
    notifyListeners();
    return handled;
  }
}

/// No server and no token in this version.
final class _NoSettings implements SyncSettingsStore {
  const _NoSettings();

  @override
  Future<SyncSettings?> read() async => null;

  @override
  Future<void> write(SyncSettings settings) async {}

  @override
  Future<void> clear() async {}
}

/// The sync timer of [LinkSyncer] never fires in this version.
final class _NoTimer implements Timer {
  @override
  void cancel() {}

  @override
  bool get isActive => false;

  @override
  int get tick => 0;
}
