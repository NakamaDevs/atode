import 'dart:convert';

import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

Link _link({Map<String, Object?> customAttributes = const {}}) => Link(
  url: 'https://example.com/a',
  normalizedUrl: 'https://example.com/a',
  title: 'Synthetic link 000001',
  savedAt: DateTime.utc(2026, 12, 14, 9),
  source: LinkSource.goodLinks,
  customAttributes: customAttributes,
);

/// A namespace whose canonical encoding makes the whole map exactly
/// [bytes] long.
Map<String, Object?> _ofSize(int bytes) {
  // {"a":{"b":"…"}} is 14 bytes around the string.
  return {
    'a': {'b': 'x' * (bytes - 14)},
  };
}

void main() {
  group('customAttributes on Link', () {
    test('GH41-AC1: is empty by default and unmodifiable', () {
      final link = _link();
      expect(link.customAttributes, isEmpty);
      expect(() => link.customAttributes['x'] = {}, throwsUnsupportedError);
    });

    test('GH41-AC1: toJson writes it and fromJson reads it', () {
      final link = _link(
        customAttributes: {
          'goodlinks': {
            'fields': {'id': 'abc', 'wordCount': 1200, 'summary': null},
            'highlights': <Object?>[],
          },
        },
      );
      final json =
          jsonDecode(jsonEncode(link.toJson())) as Map<String, Object?>;
      expect(json['customAttributes'], {
        'goodlinks': {
          'fields': {'id': 'abc', 'summary': null, 'wordCount': 1200},
          'highlights': <Object?>[],
        },
      });
      expect(Link.fromJson(json), link);
    });

    test('GH41-AC1: toJson leaves out an empty map', () {
      expect(_link().toJson().containsKey('customAttributes'), isFalse);
    });

    test('GH41-AC1: an old local copy with no key reads as empty', () {
      final json = _link().toJson()..remove('customAttributes');
      expect(Link.fromJson(json).customAttributes, isEmpty);
    });

    test('GH41-AC1: fromJson refuses a customAttributes that is not a map', () {
      final json = _link().toJson()..['customAttributes'] = 'text';
      expect(() => Link.fromJson(json), throwsFormatException);
    });

    test('GH41-AC4: copyWith keeps or replaces it; markRead keeps it', () {
      final link = _link(
        customAttributes: {
          'a': {'b': 1},
        },
      );
      expect(link.copyWith(title: 'x').customAttributes, {
        'a': {'b': 1},
      });
      expect(
        link
            .copyWith(
              customAttributes: {
                'c': {'d': true},
              },
            )
            .customAttributes,
        {
          'c': {'d': true},
        },
      );
      final now = DateTime.utc(2026, 12, 15);
      for (final changed in [
        link.markRead(now),
        link.markUnread(),
        link.archive(now),
        link.unarchive(),
      ]) {
        expect(changed.customAttributes, link.customAttributes);
      }
    });
  });

  group('validation', () {
    void refuses(Map<String, Object?> value, String why) {
      expect(
        () => _link(customAttributes: value),
        throwsArgumentError,
        reason: why,
      );
      final json = _link().toJson()..['customAttributes'] = value;
      expect(() => Link.fromJson(json), throwsFormatException, reason: why);
    }

    test('GH41-AC2: refuses a bad namespace name', () {
      for (final name in ['', 'A', '1a', 'a b', 'a.b', 'ä', 'a' * 65]) {
        refuses({name: <String, Object?>{}}, 'name "$name"');
      }
      expect(
        _link(customAttributes: {'a' * 64: {}}).customAttributes,
        hasLength(1),
      );
      expect(
        _link(customAttributes: {'good-links_2': {}}).customAttributes,
        hasLength(1),
      );
    });

    test('GH41-AC2: refuses more than 32 namespaces', () {
      final ok = {for (var i = 0; i < 32; i++) 'n$i': <String, Object?>{}};
      expect(_link(customAttributes: ok).customAttributes, hasLength(32));
      refuses({...ok, 'n32': <String, Object?>{}}, '33 namespaces');
    });

    test('GH41-AC2: refuses a namespace value that is not an object', () {
      for (final value in [null, 1, 'x', true, <Object?>[]]) {
        refuses({'a': value}, 'value $value');
      }
    });

    test('GH41-AC2: refuses depth over 16', () {
      Object? nest(int depth) => depth == 0 ? 1 : {'k': nest(depth - 1)};
      // The top map is depth 1, so 15 more levels of maps are allowed.
      final ok = {'a': nest(15)};
      expect(_link(customAttributes: ok).customAttributes, isNotEmpty);
      refuses({'a': nest(16)}, 'depth 17');
      Object? nestList(int depth) => depth == 0 ? 1 : [nestList(depth - 1)];
      refuses({
        'a': {'l': nestList(15)},
      }, 'list depth 17');
    });

    test('GH41-AC2: refuses values that are not JSON', () {
      refuses({
        'a': {'n': double.nan},
      }, 'NaN');
      refuses({
        'a': {'n': double.infinity},
      }, 'infinity');
      refuses({
        'a': {'d': DateTime.utc(2026)},
      }, 'a DateTime');
      refuses({
        'a': {1: 'x'},
      }, 'a key that is not a string');
      refuses({
        'a': {'s': 'nul\u0000'},
      }, 'a NUL character (jsonb)');
      refuses({
        'a': {'nul\u0000': 1},
      }, 'a NUL in a key');
      refuses({
        'a': {'s': '\ud800'},
      }, 'a lone surrogate');
      refuses({
        'a': {'n': 9007199254740992},
      }, 'an int above 2^53 - 1');
    });

    test(
      'GH41-AC2: refuses more than 65,536 bytes, and takes exactly that',
      () {
        final exact = _ofSize(65536);
        expect(utf8.encode(encodeCustomAttributes(exact)).length, 65536);
        expect(_link(customAttributes: exact).customAttributes, isNotEmpty);
        refuses(_ofSize(65537), '65,537 bytes');
      },
    );
  });

  group('canonical form', () {
    test('GH41-AC3: sorts keys at every level and has no spaces', () {
      expect(
        encodeCustomAttributes({
          'b': {
            'z': 1,
            'a': [
              3,
              {'y': 2, 'x': 1},
            ],
          },
          'a': <String, Object?>{},
        }),
        '{"a":{},"b":{"a":[3,{"x":1,"y":2}],"z":1}}',
      );
    });

    test('GH41-AC3: writes an integral double as an integer', () {
      expect(
        encodeCustomAttributes({
          'a': {'n': 2.0, 'm': 2.5},
        }),
        '{"a":{"m":2.5,"n":2}}',
      );
    });

    test('GH41-AC3: key order does not change equality or hash', () {
      final one = _link(
        customAttributes: {
          'a': {'x': 1, 'y': 2},
          'b': {},
        },
      );
      final two = _link(
        customAttributes: {
          'b': {},
          'a': {'y': 2, 'x': 1},
        },
      );
      expect(one, two);
      expect(one.hashCode, two.hashCode);
      expect(
        one,
        isNot(
          _link(
            customAttributes: {
              'a': {'x': 1},
            },
          ),
        ),
      );
    });

    test('GH41-AC3: decode reads canonical text and Postgres jsonb text', () {
      expect(decodeCustomAttributes('{"a": {"y": 2, "x": 1}}'), {
        'a': {'x': 1, 'y': 2},
      });
      expect(() => decodeCustomAttributes('[]'), throwsFormatException);
      expect(() => decodeCustomAttributes('{'), throwsFormatException);
      expect(() => decodeCustomAttributes('{"A":{}}'), throwsFormatException);
    });

    test('GH41-AC12: same ignores key order, also inside a namespace', () {
      final a = <String, Object?>{
        'z': 1,
        'source': 'x',
        'a': {'q': 1, 'b': 2},
      };
      final b = <String, Object?>{
        'a': {'b': 2, 'q': 1},
        'source': 'x',
        'z': 1,
      };
      expect(sameCustomAttributes(a, b), isTrue);
      expect(sameCustomAttributes(a, {...b, 'z': 2}), isFalse);
      expect(compareCustomAttributes(a, b), 0);
    });

    test('GH41-AC6: compare orders by length, then by code unit', () {
      expect(compareCustomAttributes(const {}, {'a': {}}), lessThan(0));
      expect(compareCustomAttributes({'b': {}}, {'a': {}}), greaterThan(0));
      expect(compareCustomAttributes({'a': {}}, {'a': {}}), 0);
    });
  });
}
