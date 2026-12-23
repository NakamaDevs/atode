import 'dart:convert';
import 'dart:typed_data';

import 'package:atode_local/atode_local.dart';

/// Checks a [LinkMatch] on the bytes of a stored line (GH-95).
///
/// A line is `["atode.link/<normalized url>",{"url":"...",...}]`. The scan
/// walks the fields of the link and stops when it has the texts that the
/// match needs. `Link.toJson` writes them first, so the scan does not touch
/// the attributes, which are most of the line.
final class LineScan {
  LineScan(this.match)
    : _words = switch (match) {
        WordsMatch(:final words) => [for (final word in words) _Word(word)],
        UrlMatch() || TagMatch() => const [],
      };

  final LinkMatch match;
  final List<_Word> _words;

  static final _prefix = ascii.encode('["${KeyedLinkStore.keyPrefix}');
  static const _quote = 0x22;
  static const _escape = 0x5c;
  static const _comma = 0x2c;

  /// Whether the link in [bytes] from [start] to [stop] matches. Null when
  /// the line is not a link with a key that [isKey] accepts, or has a form
  /// that `jsonEncode` does not write: the caller then decodes it.
  /// [isKey] gets the normalized url of the key as UTF-8.
  bool? accepts(
    Uint8List bytes,
    int start,
    int stop,
    bool Function(Uint8List key) isKey,
  ) {
    var at = start + _prefix.length;
    if (at >= stop || bytes[stop - 1] != 0x5d) return null;
    for (var i = 0; i < _prefix.length; i++) {
      if (bytes[start + i] != _prefix[i]) return null;
    }
    final keyStart = at;
    at = _endOfString(bytes, at, stop);
    // A key with an escape needs a decode. The normalized url has none.
    if (at < 0 || !_plain) return null;
    if (!isKey(Uint8List.sublistView(bytes, keyStart, at))) return null;
    if (at + 2 >= stop || bytes[at + 1] != _comma || bytes[at + 2] != 0x7b) {
      return null;
    }
    at += 3;

    final match = this.match;
    var titleStart = -1, titleEnd = 0, urlStart = -1, urlEnd = 0;
    var titlePlain = true, urlPlain = true;
    while (true) {
      if (at >= stop || bytes[at] != _quote) return null;
      final nameStart = at + 1;
      final nameEnd = _endOfString(bytes, nameStart, stop);
      if (nameEnd < 0 || nameEnd + 1 >= stop || bytes[nameEnd + 1] != 0x3a) {
        return null;
      }
      at = nameEnd + 2;
      if (at >= stop) return null;
      if (bytes[at] == _quote) {
        final valueStart = at + 1;
        final valueEnd = _endOfString(bytes, valueStart, stop);
        if (valueEnd < 0) return null;
        final plain = _plain && _ascii;
        if (match is UrlMatch) {
          if (_isName(bytes, nameStart, nameEnd, _normalizedUrl)) {
            return match.test(_text(bytes, valueStart, valueEnd, plain));
          }
        } else if (match is TagMatch) {
          // Only the tags count.
        } else if (_isName(bytes, nameStart, nameEnd, _url)) {
          urlStart = valueStart;
          urlEnd = valueEnd;
          urlPlain = plain;
        } else if (_isName(bytes, nameStart, nameEnd, _title)) {
          titleStart = valueStart;
          titleEnd = valueEnd;
          titlePlain = plain;
        }
        if (titleStart >= 0 && urlStart >= 0) break;
        at = valueEnd + 1;
      } else {
        final valueStart = at;
        at = _endOfValue(bytes, at, stop);
        if (at < 0) return null;
        if (match is TagMatch && _isName(bytes, nameStart, nameEnd, _tags)) {
          return _anyText(bytes, valueStart, at, match.test);
        }
      }
      if (at >= stop || bytes[at] != _comma) return null;
      at++;
    }

    final title = titlePlain
        ? null
        : _text(bytes, titleStart, titleEnd, false).toLowerCase();
    final url = urlPlain
        ? null
        : _text(bytes, urlStart, urlEnd, false).toLowerCase();
    for (final word in _words) {
      final inTitle = title == null
          ? word.isIn(bytes, titleStart, titleEnd)
          : title.contains(word.text);
      if (inTitle) continue;
      final inUrl = url == null
          ? word.isIn(bytes, urlStart, urlEnd)
          : url.contains(word.text);
      if (!inUrl) return false;
    }
    return true;
  }

  static final _url = ascii.encode('url');
  static final _title = ascii.encode('title');
  static final _normalizedUrl = ascii.encode('normalizedUrl');
  static final _tags = ascii.encode('tags');

  /// Whether a string of the JSON list from [start] to [end] passes [test].
  /// Null when the value is not a list of strings.
  bool? _anyText(
    Uint8List bytes,
    int start,
    int end,
    bool Function(String text) test,
  ) {
    if (bytes[start] != 0x5b) return null;
    var at = start + 1;
    while (bytes[at] == _quote) {
      final textEnd = _endOfString(bytes, at + 1, end);
      if (textEnd < 0) return null;
      if (test(_text(bytes, at + 1, textEnd, _plain && _ascii))) return true;
      at = textEnd + 1;
      if (at < end && bytes[at] == _comma) at++;
    }
    return bytes[at] == 0x5d ? false : null;
  }

  static bool _isName(Uint8List bytes, int start, int end, Uint8List name) {
    if (end - start != name.length) return false;
    for (var i = 0; i < name.length; i++) {
      if (bytes[start + i] != name[i]) return false;
    }
    return true;
  }

  /// Whether the last string of [_endOfString] has no escape.
  var _plain = true;

  /// Whether the last string of [_endOfString] has only ASCII bytes.
  var _ascii = true;

  /// The place of the quote that ends the string whose text starts at [at],
  /// or -1.
  int _endOfString(Uint8List bytes, int at, int stop) {
    _plain = true;
    var all = 0;
    while (at < stop) {
      final byte = bytes[at];
      if (byte == _quote) {
        _ascii = all < 0x80;
        return at;
      }
      all |= byte;
      if (byte == _escape) {
        _plain = false;
        at++;
      }
      at++;
    }
    return -1;
  }

  /// The place after the value that starts at [at] and is not a string, or
  /// -1.
  int _endOfValue(Uint8List bytes, int at, int stop) {
    var depth = 0;
    while (at < stop) {
      final byte = bytes[at];
      if (byte == _quote) {
        at = _endOfString(bytes, at + 1, stop);
        if (at < 0) return -1;
      } else if (byte == 0x5b || byte == 0x7b) {
        depth++;
      } else if (byte == 0x5d || byte == 0x7d) {
        // The end of the link itself: a field is missing.
        if (depth == 0) return at;
        depth--;
      } else if (byte == _comma && depth == 0) {
        return at;
      }
      at++;
    }
    return -1;
  }

  static String _text(Uint8List bytes, int start, int end, bool plain) => plain
      ? String.fromCharCodes(bytes, start, end)
      : jsonDecode(
          utf8.decode(
            Uint8List.sublistView(bytes, start - 1, end + 1),
            allowMalformed: true,
          ),
        ) as String;
}

/// One lowercase word to find in ASCII text with any case.
final class _Word {
  _Word(this.text) : _bytes = _asciiOf(text);

  final String text;

  /// Null when the word has a character outside ASCII, so no ASCII text has
  /// it.
  final Uint8List? _bytes;

  static Uint8List? _asciiOf(String text) =>
      text.codeUnits.every((unit) => unit < 0x80)
      ? Uint8List.fromList(text.codeUnits)
      : null;

  static final _lower = Uint8List.fromList([
    for (var byte = 0; byte < 256; byte++)
      byte >= 0x41 && byte <= 0x5a ? byte + 32 : byte,
  ]);

  bool isIn(Uint8List bytes, int start, int end) {
    final word = _bytes;
    if (word == null) return false;
    if (word.isEmpty) return true;
    final lower = _lower;
    final first = word[0];
    final last = end - word.length;
    for (var at = start; at <= last; at++) {
      if (lower[bytes[at]] != first) continue;
      var i = 1;
      while (i < word.length && lower[bytes[at + i]] == word[i]) {
        i++;
      }
      if (i == word.length) return true;
    }
    return false;
  }
}
