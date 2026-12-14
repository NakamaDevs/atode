import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:atode_sync/atode_sync.dart' show LinkState;
import 'package:test/test.dart';

final saved = DateTime.utc(2026, 12, 7);

Link link({Map<String, Object?> attributes = const {}}) => Link.capture(
  url: 'https://example.com/a',
  title: 'Synthetic link 000001',
  savedAt: saved,
  source: LinkSource.goodLinks,
).copyWith(customAttributes: attributes);

const attributes = {
  'goodlinks': {
    'fields': {'id': 'g1', 'wordCount': 1200},
  },
};

void main() {
  test('GH41-AC15: a link carries customAttributes both ways', () {
    final data = link(attributes: attributes).toData();
    expect(
      data.customAttributes,
      link(attributes: attributes).customAttributesJson,
    );
    expect(data.toLink(), link(attributes: attributes));
  });

  test('GH41-AC15: a link of an older server has none', () {
    final data = link().toData()..customAttributes = null;
    expect(data.toLink().customAttributes, isEmpty);
  });

  test('GH41-AC15: wire text that is not valid is a FormatException', () {
    for (final text in ['not json', '[]', '{"Bad":{}}', '{"a":1}']) {
      final data = link().toData()..customAttributes = text;
      expect(data.toLink, throwsFormatException, reason: text);
    }
  });

  test('GH41-AC15: a state carries the attributes clock both ways', () {
    final state = LinkState.created(link(attributes: attributes))
        .copyWith(attributesChangedAt: DateTime.utc(2026, 12, 9));
    final data = state.toData();
    expect(data.attributesChangedAt, DateTime.utc(2026, 12, 9));
    expect(data.toState(), state);

    final old = state.toData()..attributesChangedAt = null;
    expect(old.toState().attributesChangedAt, saved);
  });
}
