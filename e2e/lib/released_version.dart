/// Which released version of a component the gallery images show (GH-66).
library;

/// Runs `git` with [arguments] in the repository and gives its exit code
/// and its standard output.
typedef Git = ({int exitCode, String stdout}) Function(List<String> arguments);

/// A component of the gallery: the prefix of its release tags, the file
/// with its version, and the paths that draw its screens.
final class Released {
  const Released(this.name, this.tagPrefix, this.pubspec, this.screenPaths);

  final String name;
  final String tagPrefix;
  final String pubspec;
  final List<String> screenPaths;
}

/// The components that the "Made from" block names, in its order.
const releasedComponents = [
  Released(
    'Chrome extension',
    'chrome-extension-v',
    'apps/chrome_extension/pubspec.yaml',
    [
      'apps/chrome_extension/lib',
      'apps/chrome_extension/web',
      'packages/atode_web_theme',
    ],
  ),
  Released('Web app', 'web-v', 'apps/web/pubspec.yaml', [
    'apps/web/lib',
    'apps/web/web',
    'packages/atode_web_theme',
  ]),
  Released('Admin app', 'admin-v', 'apps/admin/pubspec.yaml', [
    'apps/admin/lib',
    'apps/admin/web',
    'packages/atode_web_theme',
  ]),
  Released('Server', 'server-v', 'packages/atode_server/pubspec.yaml', [
    'packages/atode_server/lib',
    'packages/atode_server/web',
  ]),
  Released('Desktop app', 'desktop-v', 'apps/desktop/pubspec.yaml', [
    'apps/desktop/lib',
    'packages/atode_theme',
  ]),
  Released('Mobile app', 'mobile-v', 'apps/mobile/pubspec.yaml', [
    'apps/mobile/lib',
    'packages/atode_theme',
  ]),
];

List<int> _numbers(String version) => [
  for (final part in version.split('.')) int.tryParse(part) ?? -1,
];

int _compare(String a, String b) {
  final x = _numbers(a);
  final y = _numbers(b);
  for (var i = 0; i < 3; i++) {
    final left = i < x.length ? x[i] : 0;
    final right = i < y.length ? y[i] : 0;
    if (left != right) return left.compareTo(right);
  }
  return 0;
}

/// The released version of [component] that the checkout shows (GH66-AC8).
///
/// It is the newest release tag of the component. [pubspecVersion] can be
/// newer than that tag: a version that is not released yet. In each case
/// the files of [Released.screenPaths] must be the same as at the tag, so
/// that the images show the screens of that release. Throws [StateError]
/// when the component has no release tag, or when those files differ.
String releasedVersion(Released component, String pubspecVersion, Git git) {
  final listed = git(['tag', '--list', '${component.tagPrefix}*']);
  final versions = [
    for (final tag in listed.stdout.split('\n'))
      if (RegExp(r'^\d+\.\d+\.\d+$')
          .hasMatch(tag.trim().replaceFirst(component.tagPrefix, '')))
        tag.trim().replaceFirst(component.tagPrefix, ''),
  ]..sort(_compare);
  if (listed.exitCode != 0 || versions.isEmpty) {
    throw StateError(
      '${component.name} has no release tag ${component.tagPrefix}*. '
      'Run `git fetch --tags`.',
    );
  }
  final newest = versions.last;
  if (_compare(pubspecVersion, newest) < 0) {
    throw StateError(
      '${component.name} is $pubspecVersion in ${component.pubspec}, which '
      'is older than the release $newest.',
    );
  }
  final tag = '${component.tagPrefix}$newest';
  final diff = git([
    'diff',
    '--quiet',
    tag,
    'HEAD',
    '--',
    ...component.screenPaths,
  ]);
  if (diff.exitCode != 0) {
    throw StateError(
      'The screens of ${component.name} changed since $tag '
      '(${component.screenPaths.join(', ')}). The gallery shows released '
      'versions only: release the component first.',
    );
  }
  return newest;
}
