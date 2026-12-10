part of 'runner.dart';

/// The most items of one `alfred search` (GH28-AC3).
const alfredSearchLimit = 30;

/// A search starts a sync when the last one started longer ago (GH28-AC6).
const alfredSyncAge = Duration(minutes: 10);

/// Where `alfred sync` keeps the start time of its last run, in the
/// storage area of the profile.
const _alfredKey = 'atode.alfred.v1';

void _alfredOptions(ArgParser parser) => parser.addOption(
  'front-tab',
  valueHelp: 'json',
  help:
      'For "save": the frontmost browser tab as JSON with "url" and '
      '"title". A typed URL wins.',
);

/// The commands that the Alfred workflow calls (#28). The workflow gives
/// the words after `--`, so a word that starts with `-` is not an option.
extension _Alfred on _Run {
  Future<int> alfred() async {
    final rest = args.rest;
    final words = rest.skip(1).toList();
    switch (rest.isEmpty ? null : rest.first) {
      case 'search':
        return _alfredSearch(words.join(' ').trim());
      case 'save' when words.length <= 1:
        return _alfredSave(words.isEmpty ? '' : words.single.trim());
      case 'sync' when words.isEmpty:
        return _alfredSync();
      default:
        throw _usage(
          'atode alfred takes one action: search [words], save [url], or '
          'sync.',
        );
    }
  }

  /// Prints the Script Filter JSON of Alfred. It always exits with 0 and
  /// prints one document: Alfred shows nothing for an error.
  Future<int> _alfredSearch(String query) async {
    List<Map<String, Object?>> items;
    try {
      if (!await service.hasCredentials()) {
        items = [
          {
            'title': 'Sign in to Atode',
            'subtitle': 'Press Enter, then paste the token of a client.',
            'arg': '',
            'valid': true,
            'variables': {'action': 'login'},
          },
        ];
      } else {
        final links = query.isEmpty
            ? await service.list(limit: alfredSearchLimit)
            : await service.search(query, limit: alfredSearchLimit);
        items = links.isEmpty
            ? [
                _alfredNote(
                  query.isEmpty ? 'No links yet' : 'No links match',
                  query.isEmpty
                      ? 'Save one with the save keyword.'
                      : 'Atode searches the title and the URL.',
                ),
              ]
            : links.map(_alfredItem).toList();
      }
    } on VaultException {
      items = [
        _alfredNote(
          'Atode cannot read its token',
          'Unlock the Keychain, or sign in again.',
        ),
      ];
    } on Object catch (error) {
      // The text of an unknown error could hold anything.
      items = [
        _alfredNote(
          'Atode failed',
          'The error is ${error.runtimeType}. Run "atode sync" in a terminal.',
        ),
      ];
    }
    // skipknowledge keeps the order: newest first.
    io.out.writeln(_json({'skipknowledge': true, 'items': items}));
    return ExitCodes.success;
  }

  Map<String, Object?> _alfredNote(String title, String subtitle) => {
    'title': title,
    'subtitle': subtitle,
    'valid': false,
  };

  Map<String, Object?> _alfredItem(Link link) {
    final url = link.url;
    Map<String, Object?> mod(String subtitle, String action) => {
      'subtitle': subtitle,
      'arg': url,
      'valid': true,
      'variables': {'action': action},
    };
    return {
      'title': _title(link),
      'subtitle': _clean(url),
      'arg': url,
      'quicklookurl': url,
      'valid': true,
      'text': {'copy': url, 'largetype': url},
      'variables': {'action': 'open'},
      'mods': {
        'cmd': mod('Mark as read', 'read'),
        'alt': mod('Archive', 'archive'),
      },
    };
  }

  /// Saves [typed], or the tab of `--front-tab`, and prints the text of
  /// the notification (GH28-AC8). It exits with 0 for each result that the
  /// text explains.
  Future<int> _alfredSave(String typed) async {
    var url = typed;
    var title = '';
    if (url.isEmpty) {
      final tab = _frontTab(args.option('front-tab'));
      url = tab.url;
      title = tab.title;
    }
    if (url.isEmpty) {
      io.out.writeln('No link to save');
      return ExitCodes.success;
    }
    try {
      normalizeUrl(url);
    } on FormatException {
      io.out.writeln('Atode saves only http and https links');
      return ExitCodes.success;
    }
    final result = await service.save(url, title: title);
    if (!result.created) {
      io.out.writeln('Already saved');
      return ExitCodes.success;
    }
    final outcome = await _syncAfterWrite();
    io.out.writeln(switch (outcome?.status) {
      SyncStatus.synced => 'Saved',
      null => 'Saved; run atode-login to sync',
      _ => 'Saved; will sync later',
    });
    return ExitCodes.success;
  }

  /// The URL and the title in the output of `front_tab.js` (GH28-AC7).
  /// Text that is not that JSON gives no URL.
  ({String url, String title}) _frontTab(String? text) {
    const none = (url: '', title: '');
    if (text == null || text.trim().isEmpty) return none;
    final Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException {
      return none;
    }
    if (value is! Map) return none;
    final url = value['url'];
    final title = value['title'];
    if (url is! String) return none;
    return (url: url.trim(), title: title is String ? title.trim() : '');
  }

  /// Syncs when the last run of this command started more than
  /// [alfredSyncAge] ago (GH28-AC6). The workflow starts it after each
  /// search, so it prints nothing and it is fast when it has no work.
  ///
  /// The start time is written before the sync. So a second search in the
  /// same minutes starts no second sync, also when the first one runs or
  /// failed. The read and the write are one step under the lock of the
  /// profile, so two processes that start together do not both sync.
  Future<int> _alfredSync() async {
    try {
      if (!await service.hasCredentials()) return ExitCodes.success;
      final area = service.settings.area;
      final now = io.clock().toUtc();
      final due = await service.links.lock.run(() async {
        final stored = await area.get(_alfredKey);
        final text = stored is Map ? stored['syncStartedAt'] : null;
        final last = text is String ? DateTime.tryParse(text) : null;
        if (last != null) {
          final age = now.difference(last);
          // A time in the future is a changed clock: sync.
          if (!age.isNegative && age <= alfredSyncAge) return false;
        }
        await area.set(_alfredKey, {'syncStartedAt': now.toIso8601String()});
        return true;
      });
      if (due) await service.sync(tries: 1);
    } on Object {
      // Nobody reads the output of a background run. The next search
      // shows the state.
    }
    return ExitCodes.success;
  }
}
