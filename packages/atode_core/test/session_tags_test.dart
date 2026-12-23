// The session rules that the desktop and mobile apps share (GH-126).
import 'package:atode_core/atode_core.dart';
import 'package:test/test.dart';

final noon = DateTime.utc(2026, 12, 22, 12);

Link link(String path, {int minutes = 0, List<String> tags = const []}) =>
    Link.capture(
      url: 'https://example.com/$path',
      title: path,
      savedAt: noon.add(Duration(minutes: minutes)),
      source: LinkSource.chromeExtension,
    ).copyWith(tags: tags);

void main() {
  test('GH126-AC1: a session has a name, a date, and a link count, newest '
      'first', () {
    final sessions = sessionsOf([
      link('a', tags: ['session:Work', 'dart']),
      link('b', minutes: 5, tags: ['session:Work']).archive(noon),
      link('c', minutes: 9, tags: ['session:Trip', 'session:Work']),
      link('d', minutes: 7, tags: ['session:Old']),
      link('e', minutes: 99, tags: ['dart', 'session:', 'my session:x']),
    ]);
    expect(
      [for (final s in sessions) (s.name, s.links, s.savedAt)],
      [
        ('Trip', 1, noon.add(const Duration(minutes: 9))),
        ('Work', 3, noon.add(const Duration(minutes: 9))),
        ('Old', 1, noon.add(const Duration(minutes: 7))),
      ],
    );
    expect(sessions.first.tag, 'session:Trip');
  });

  test('GH126-AC3: the session of a link is its last session tag', () {
    expect(
      sessionTagOf(link('a', tags: ['x', 'session:1', 'session:2'])),
      'session:2',
    );
    expect(sessionTagOf(link('a', tags: ['x', 'session:'])), isNull);
    expect(sessionNameOf('session:Taxes 2026'), 'Taxes 2026');
  });

  test('GH126-AC2: a name has 1 to 100 characters after the trim', () {
    expect(sessionTagFor('  Taxes 2026 '), 'session:Taxes 2026');
    expect(sessionTagFor('x' * 100), 'session:${'x' * 100}');
    for (final name in ['', '   ', 'x' * 101]) {
      expect(
        () => sessionTagFor(name),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'A name needs 1 to 100 characters.',
          ),
        ),
      );
    }
  });

  test('GH126-AC2: a tag change keeps the place and the other tags', () {
    final before = link('a', tags: ['x', 'session:Old', 'y']);
    expect(replaceTag(before, 'session:Old', 'session:New').tags, [
      'x',
      'session:New',
      'y',
    ]);
    expect(replaceTag(before, 'session:Old', null).tags, ['x', 'y']);
    expect(replaceTag(before, 'session:None', 'session:New'), before);
  });
}
