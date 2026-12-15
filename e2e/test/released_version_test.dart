import 'package:atode_e2e/released_version.dart';
import 'package:test/test.dart';

void main() {
  const mobile = Released(
    'Mobile app',
    'mobile-v',
    'apps/mobile/pubspec.yaml',
    ['apps/mobile/lib', 'packages/atode_theme'],
  );

  /// A git with [tags], where the screens differ from the tags in
  /// [changedSince].
  Git git(List<String> tags, {Set<String> changedSince = const {}}) =>
      (arguments) => switch (arguments.first) {
        'tag' => (exitCode: 0, stdout: tags.join('\n')),
        'diff' => (
          exitCode: changedSince.contains(arguments[2]) ? 1 : 0,
          stdout: '',
        ),
        _ => throw ArgumentError.value(arguments, 'arguments'),
      };

  test('GH90-AC2: a version with its tag and the same screens is released', () {
    final tags = ['mobile-v0.2.0', 'mobile-v0.10.0', 'mobile-v0.4.0'];
    expect(galleryVersion(mobile, '0.10.0', git(tags)), '0.10.0, released');
  });

  test('GH90-AC1: screens that changed since the tag of the version do not '
      'stop the capture', () {
    final tags = ['mobile-v0.3.0', 'mobile-v0.4.0'];
    final changed = git(tags, changedSince: {'mobile-v0.4.0'});
    expect(
      galleryVersion(mobile, '0.4.0', changed),
      '0.4.0, with changes after the release',
    );
  });

  test('GH90-AC3: a version with no tag is not released yet', () {
    final tags = ['mobile-v0.3.0', 'mobile-v0.4.0'];
    expect(
      galleryVersion(mobile, '0.5.0', git(tags)),
      '0.5.0, not released yet',
    );
    expect(
      galleryVersion(mobile, '0.1.0', git(const [])),
      '0.1.0, not released yet',
    );
  });

  test('GH90-AC2: the diff reads the screen paths at the tag of the pubspec '
      'version', () {
    final calls = <List<String>>[];
    galleryVersion(mobile, '0.4.0', (arguments) {
      calls.add(arguments);
      return (exitCode: 0, stdout: 'mobile-v0.4.0\nmobile-v0.3.0\n');
    });
    expect(calls.last, [
      'diff',
      '--quiet',
      'mobile-v0.4.0',
      'HEAD',
      '--',
      'apps/mobile/lib',
      'packages/atode_theme',
    ]);
  });

  test(
    'GH90-AC4: a pubspec older than the newest release stops the capture',
    () {
      expect(
        () => galleryVersion(mobile, '0.3.0', git(['mobile-v0.4.0'])),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('Mobile app'), contains('0.3.0'), contains('0.4.0')),
          ),
        ),
      );
    },
  );

  test('GH90-AC4: git that fails stops the capture', () {
    expect(
      () => galleryVersion(
        mobile,
        '0.4.0',
        (arguments) => (exitCode: 128, stdout: ''),
      ),
      throwsStateError,
    );
  });

  test('GH90: the six components are the six of the gallery page', () {
    expect(
      [for (final c in releasedComponents) c.name],
      [
        'Chrome extension',
        'Web app',
        'Admin app',
        'Server',
        'Desktop app',
        'Mobile app',
      ],
    );
  });
}
