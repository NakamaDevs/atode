import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

void main() {
  group('GH99-AC14: attributesJson, one rule for the web and desktop apps', () {
    test('a JSON value that is not an object or a list keeps its type', () {
      expect(
        attributesJson('goodlinks.fields.wordCount', '1200'),
        '{"goodlinks":{"fields":{"wordCount":1200}}}',
      );
      expect(attributesJson('a.b', 'true'), '{"a":{"b":true}}');
      expect(attributesJson('a', 'null'), '{"a":null}');
      expect(attributesJson('a', '"1200"'), '{"a":"1200"}');
    });

    test('any other value is a string', () {
      expect(
        attributesJson('goodlinks.fields.author', 'Ada'),
        '{"goodlinks":{"fields":{"author":"Ada"}}}',
      );
      expect(attributesJson('a', '[1, 2]'), '{"a":"[1, 2]"}');
      expect(attributesJson('a', '{"b": 1}'), '{"a":"{\\"b\\": 1}"}');
    });

    test('an empty path gives null, and an empty key is refused', () {
      expect(attributesJson('', 'x'), isNull);
      expect(attributesJson('  ', 'x'), isNull);
      expect(() => attributesJson('a..b', 'x'), throwsFormatException);
      expect(() => attributesJson('.a', 'x'), throwsFormatException);
    });
  });
}
