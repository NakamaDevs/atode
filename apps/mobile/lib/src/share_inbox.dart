import 'dart:convert';
import 'dart:io';

import 'pigeon/share_api.g.dart';

/// A source of shares that the app reads on start and on resume.
abstract interface class ShareInboxReader {
  /// Gives each waiting share to [receive], once. [receive] returns false
  /// when the save failed, and the share then waits for the next call.
  Future<void> drain(Future<bool> Function(SharedItem item) receive);
}

/// The App Group inbox of the iOS Share Extension (V2-AC13, GH-19 spec).
///
/// The extension writes one `<UUID>.json` file for each share. This reader
/// gives each valid file to the app, then deletes it. A file that is not
/// valid moves to `rejected/` and is not saved. Names that start with a dot,
/// such as the extension's `.tmp/` folder, are left alone.
final class ShareInbox implements ShareInboxReader {
  ShareInbox(this.folder);

  /// The inbox folder in the App Group container.
  final String folder;

  /// The largest file that the reader accepts.
  static const maxBytes = 64 * 1024;

  static final _name = RegExp(r'^[A-Za-z0-9-]+\.json$');

  @override
  Future<void> drain(Future<bool> Function(SharedItem item) receive) async {
    final inbox = Directory(folder);
    if (!await inbox.exists()) return;
    final waiting = <({File file, String name, SharedItem item, String at})>[];
    await for (final entry in inbox.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (name.startsWith('.')) continue;
      final parsed = _name.hasMatch(name) ? await _read(entry) : null;
      if (parsed == null) {
        await _reject(entry, name);
      } else {
        waiting.add((
          file: entry,
          name: name,
          item: parsed.item,
          at: parsed.at,
        ));
      }
    }
    waiting.sort((a, b) {
      final byAt = a.at.compareTo(b.at);
      return byAt != 0 ? byAt : a.name.compareTo(b.name);
    });
    for (final share in waiting) {
      bool handled;
      try {
        handled = await receive(share.item);
      } on Object {
        handled = false;
      }
      if (handled) await share.file.delete();
    }
  }

  /// The share in [file], or null when the file is not a valid share.
  static Future<({SharedItem item, String at})?> _read(File file) async {
    try {
      if (await file.length() > maxBytes) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, Object?> || json['v'] != 1) return null;
      final url = json['url'];
      final text = json['text'];
      final subject = json['subject'];
      final at = json['at'];
      if (url is! String? || text is! String? || subject is! String?) {
        return null;
      }
      if (at is! String) return null;
      return (item: SharedItem(url: url, text: text, subject: subject), at: at);
    } on Object {
      return null;
    }
  }

  Future<void> _reject(File file, String name) async {
    final rejected = Directory('$folder/rejected');
    await rejected.create(recursive: true);
    await file.rename('${rejected.path}/$name');
  }
}
