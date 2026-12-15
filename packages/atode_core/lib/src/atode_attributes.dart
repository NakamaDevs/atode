import 'dart:convert';
import 'dart:math';

import 'link.dart';

/// The namespace of `customAttributes` that Atode itself writes: the note
/// of a link and the highlights of the person (GH-73, GH-82).
const atodeNamespace = 'atode';

/// The most characters of a note, after trim (GH-73).
const maxNoteLength = 4000;

/// The most characters of a highlight, after trim (GH-73).
const maxHighlightLength = 2000;

/// A write drops a tombstone older than this (GH82-AC5).
const tombstoneLife = Duration(days: 90);

/// A write keeps at most this many tombstones, the newest (GH82-AC5).
const maxTombstones = 200;

/// The keys that the server adds to a namespace (GH-41 Decision 8).
const _serverKeys = {'source', 'importedAt'};

/// A note with more than [maxNoteLength] characters.
final class NoteTooLong implements Exception {
  const NoteTooLong();
}

/// A highlight that is empty or has more than [maxHighlightLength]
/// characters.
final class HighlightNotValid implements Exception {
  const HighlightNotValid();
}

/// The [atodeNamespace] value of [link] as the apps write it: without the
/// `source` and the `importedAt` that the server adds.
Map<String, Object?> atodeValueOf(Link link) {
  final raw = link.customAttributes[atodeNamespace];
  if (raw is! Map) return {};
  return {
    for (final entry in raw.entries)
      if (!_serverKeys.contains(entry.key)) '${entry.key}': entry.value,
  };
}

/// A new highlight id: `h` and 16 random hexadecimal digits.
String newHighlightId(Random random) {
  final digits = StringBuffer('h');
  for (var i = 0; i < 16; i++) {
    digits.write(random.nextInt(16).toRadixString(16));
  }
  return digits.toString();
}

/// [value] with the note [text], trimmed, written [at] (GH82-AC1). An
/// empty note removes `note` and keeps `noteChangedAt`. Throws
/// [NoteTooLong] over [maxNoteLength] characters.
Map<String, Object?> withNote(
  Map<String, Object?> value,
  String text, {
  required DateTime at,
}) {
  final note = _checkedNote(text);
  return _finish(
    {
      for (final entry in value.entries)
        if (entry.key != 'note' && entry.key != 'noteChangedAt')
          entry.key: entry.value,
      'note': ?note,
      'noteChangedAt': _iso(at),
    },
    _itemsOf(value),
    at,
  );
}

/// [value] with a new highlight of [text], trimmed, made [at]
/// (GH82-AC1). Throws [HighlightNotValid] for an empty text or more than
/// [maxHighlightLength] characters.
Map<String, Object?> withHighlight(
  Map<String, Object?> value,
  String text, {
  required String id,
  required DateTime at,
}) {
  final content = text.trim();
  if (content.isEmpty || content.length > maxHighlightLength) {
    throw const HighlightNotValid();
  }
  return _finish(value, [
    ..._itemsOf(value),
    {'id': id, 'content': content, 'createdAt': _iso(at)},
  ], at);
}

/// [value] with the note [text] on the highlight [id], written [at]
/// (GH82-AC1). An empty note removes the note of the highlight.
Map<String, Object?> withHighlightNote(
  Map<String, Object?> value,
  String id,
  String text, {
  required DateTime at,
}) {
  final note = _checkedNote(text);
  return _finish(value, [
    for (final item in _itemsOf(value))
      if (item['id'] == id && !item.containsKey('deletedAt'))
        {
          for (final entry in item.entries)
            if (entry.key != 'note' && entry.key != 'updatedAt')
              entry.key: entry.value,
          'note': ?note,
          'updatedAt': _iso(at),
        }
      else
        item,
  ], at);
}

/// [value] with a tombstone in place of the highlight [id], deleted [at]
/// (GH82-AC1). The tombstone has the id and `deletedAt` only.
Map<String, Object?> withoutHighlight(
  Map<String, Object?> value,
  String id, {
  required DateTime at,
}) => _finish(value, [
  for (final item in _itemsOf(value))
    if (item['id'] == id) {'id': id, 'deletedAt': _iso(at)} else item,
], at);

/// One value from two values of the [atodeNamespace] (GH82-AC2 to AC4).
/// The result is the same in both orders, and a merge with itself gives
/// the same value. `source` and `importedAt` are left out.
///
/// The note of the later `noteChangedAt` wins. Highlights join by `id`,
/// and the later version of each wins: `deletedAt`, else `updatedAt`,
/// else `createdAt`. A missing time is older than any time. Equal times
/// go to the longer note, to the tombstone, then to the larger JSON.
Map<String, Object?> mergeAtodeAttributes(
  Map<String, Object?> a,
  Map<String, Object?> b,
) {
  final merged = <String, Object?>{};
  final keys = {...a.keys, ...b.keys}
    ..removeAll(_serverKeys)
    ..removeAll(const {'note', 'noteChangedAt', 'highlights'});
  for (final key in keys) {
    if (!a.containsKey(key)) {
      merged[key] = b[key];
    } else if (!b.containsKey(key)) {
      merged[key] = a[key];
    } else {
      merged[key] = _larger(a[key], b[key]);
    }
  }

  final note = _laterNote(a, b);
  if (note['note'] case final String text) merged['note'] = text;
  if (note['noteChangedAt'] case final String time) {
    merged['noteChangedAt'] = time;
  }

  final byId = <String, Map<String, Object?>>{};
  for (final item in [..._itemsOf(a), ..._itemsOf(b)]) {
    final id = item['id']! as String;
    final other = byId[id];
    byId[id] = other == null ? item : _laterItem(other, item);
  }
  final highlights = _ordered(byId.values);
  if (highlights.isNotEmpty) merged['highlights'] = highlights;
  return merged;
}

String? _checkedNote(String text) {
  final note = text.trim();
  if (note.length > maxNoteLength) throw const NoteTooLong();
  return note.isEmpty ? null : note;
}

String _iso(DateTime time) => time.toUtc().toIso8601String();

/// The highlights of [value] that have an `id`, as maps.
List<Map<String, Object?>> _itemsOf(Map<String, Object?> value) {
  final raw = value['highlights'];
  return [
    for (final item in raw is List ? raw : const <Object?>[])
      if (item is Map && item['id'] is String && item['id'] != '')
        {for (final entry in item.entries) '${entry.key}': entry.value},
  ];
}

/// [value] with [items] in order, and old tombstones dropped (GH82-AC5).
Map<String, Object?> _finish(
  Map<String, Object?> value,
  List<Map<String, Object?>> items,
  DateTime now,
) {
  final oldest = now.toUtc().subtract(tombstoneLife);
  final tombstones =
      [
        for (final item in items)
          if (_isTombstone(item) &&
              !(_time(item['deletedAt'])?.isBefore(oldest) ?? true))
            item,
      ]..sort(
        (x, y) => _compareTimes(_time(y['deletedAt']), _time(x['deletedAt'])),
      );
  final kept = {for (final item in tombstones.take(maxTombstones)) item['id']};
  final highlights = _ordered([
    for (final item in items)
      if (!_isTombstone(item) || kept.contains(item['id'])) item,
  ]);
  return {
    for (final entry in value.entries)
      if (entry.key != 'highlights' && !_serverKeys.contains(entry.key))
        entry.key: entry.value,
    if (highlights.isNotEmpty) 'highlights': highlights,
  };
}

bool _isTombstone(Map<String, Object?> item) => item.containsKey('deletedAt');

/// Live highlights by `createdAt` and `id`, then tombstones by `id`.
List<Map<String, Object?>> _ordered(Iterable<Map<String, Object?>> items) {
  final live = [
    for (final item in items)
      if (!_isTombstone(item)) item,
  ];
  final dead = [
    for (final item in items)
      if (_isTombstone(item)) item,
  ];
  String id(Map<String, Object?> item) => item['id']! as String;
  live.sort((x, y) {
    final byTime = _compareTimes(_time(x['createdAt']), _time(y['createdAt']));
    return byTime != 0 ? byTime : id(x).compareTo(id(y));
  });
  dead.sort((x, y) => id(x).compareTo(id(y)));
  return [...live, ...dead];
}

DateTime? _time(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

/// Orders times. A missing time is older than any time.
int _compareTimes(DateTime? x, DateTime? y) {
  if (x == null) return y == null ? 0 : -1;
  if (y == null) return 1;
  return x.compareTo(y);
}

DateTime? _versionOf(Map<String, Object?> item) =>
    _time(item['deletedAt']) ??
    _time(item['updatedAt']) ??
    _time(item['createdAt']);

Map<String, Object?> _laterItem(
  Map<String, Object?> x,
  Map<String, Object?> y,
) {
  final byTime = _compareTimes(_versionOf(x), _versionOf(y));
  if (byTime != 0) return byTime > 0 ? x : y;
  if (_isTombstone(x) != _isTombstone(y)) return _isTombstone(x) ? x : y;
  return _canonical(x).compareTo(_canonical(y)) >= 0 ? x : y;
}

/// The note part, `note` and `noteChangedAt`, of the later write.
Map<String, Object?> _laterNote(
  Map<String, Object?> a,
  Map<String, Object?> b,
) {
  Map<String, Object?> part(Map<String, Object?> value) => {
    if (value['note'] case final String note) 'note': note,
    if (value['noteChangedAt'] case final String time) 'noteChangedAt': time,
  };
  final x = part(a);
  final y = part(b);
  final byTime = _compareTimes(
    _time(x['noteChangedAt']),
    _time(y['noteChangedAt']),
  );
  if (byTime != 0) return byTime > 0 ? x : y;
  final xNote = (x['note'] as String?) ?? '';
  final yNote = (y['note'] as String?) ?? '';
  if (xNote.length != yNote.length) {
    return xNote.length > yNote.length ? x : y;
  }
  return _canonical(x).compareTo(_canonical(y)) >= 0 ? x : y;
}

Object? _larger(Object? x, Object? y) =>
    _canonical(x).compareTo(_canonical(y)) >= 0 ? x : y;

/// JSON text with the keys sorted at every level, for a fixed order.
String _canonical(Object? value) => jsonEncode(_sorted(value));

Object? _sorted(Object? value) => switch (value) {
  final Map<Object?, Object?> map => {
    for (final key in (map.keys.map((k) => '$k').toList()..sort()))
      key: _sorted(map[key]),
  },
  final List<Object?> list => [for (final item in list) _sorted(item)],
  _ => value,
};
