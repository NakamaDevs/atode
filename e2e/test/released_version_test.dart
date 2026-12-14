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

  test('GH66-AC8: a released version is the version of the newest tag', () {
    final tags = ['mobile-v0.2.0', 'mobile-v0.10.0', 'mobile-v0.4.0'];
    expect(releasedVersion(mobile, '0.10.0', git(tags)), '0.10.0');
  });

  test('GH66-AC8: a version that is not released yet names the last '
      'release, when the screens are the same', () {
    final tags = ['mobile-v0.3.0', 'mobile-v0.4.0'];
    expect(releasedVersion(mobile, '0.5.0', git(tags)), '0.4.0');
  });

  test('GH66-AC8: screens that changed since the release stop the capture', () {
    final tags = ['mobile-v0.3.0', 'mobile-v0.4.0'];
    final changed = git(tags, changedSince: {'mobile-v0.4.0'});
    expect(
      () => releasedVersion(mobile, '0.5.0', changed),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('mobile-v0.4.0'), contains('release the component')),
        ),
      ),
    );
    expect(() => releasedVersion(mobile, '0.4.0', changed), throwsStateError);
  });

  test('GH66-AC8: the diff reads the screen paths at the tag', () {
    final calls = <List<String>>[];
    releasedVersion(mobile, '0.4.0', (arguments) {
      calls.add(arguments);
      return (exitCode: 0, stdout: 'mobile-v0.4.0\n');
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

  test('GH66-AC8: no release tag, or an older pubspec, is an error', () {
    expect(() => releasedVersion(mobile, '0.4.0', git([])), throwsStateError);
    expect(
      () => releasedVersion(mobile, '0.4.0', git(['desktop-v0.3.0-rc'])),
      throwsStateError,
    );
    expect(
      () => releasedVersion(mobile, '0.3.0', git(['mobile-v0.4.0'])),
      throwsStateError,
    );
  });

  test('GH66-AC8: the six components are the six of the gallery page', () {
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
