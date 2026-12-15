/// The version and the release state of each component of the gallery
/// (GH-66, GH-90).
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

/// The version of [component] in the checkout, with its release state, as
/// the "Made from" block names it (GH-90). It is one of:
///
/// - `<version>, released`
/// - `<version>, with changes after the release`
/// - `<version>, not released yet`
///
/// [pubspecVersion] is the version in the pubspec of the component. The
/// state compares the files of [Released.screenPaths] with the tag of that
/// version. Throws [StateError] when git fails, or when the pubspec version
/// is older than the newest release tag (GH90-AC4).
String galleryVersion(Released component, String pubspecVersion, Git git) {
  final listed = git(['tag', '--list', '${component.tagPrefix}*']);
  if (listed.exitCode != 0) {
    throw StateError(
      'git cannot list the tags ${component.tagPrefix}* of '
      '${component.name}.',
    );
  }
  final versions = [
    for (final tag in listed.stdout.split('\n'))
      if (RegExp(r'^\d+\.\d+\.\d+$')
          .hasMatch(tag.trim().replaceFirst(component.tagPrefix, '')))
        tag.trim().replaceFirst(component.tagPrefix, ''),
  ]..sort(_compare);
  if (versions.isNotEmpty && _compare(pubspecVersion, versions.last) < 0) {
    throw StateError(
      '${component.name} is $pubspecVersion in ${component.pubspec}, which '
      'is older than the release ${versions.last}. Run the capture on a '
      'checkout of main.',
    );
  }
  if (!versions.contains(pubspecVersion)) {
    return '$pubspecVersion, not released yet';
  }
  final diff = git([
    'diff',
    '--quiet',
    '${component.tagPrefix}$pubspecVersion',
    'HEAD',
    '--',
    ...component.screenPaths,
  ]);
  return switch (diff.exitCode) {
    0 => '$pubspecVersion, released',
    1 => '$pubspecVersion, with changes after the release',
    _ => throw StateError(
      'git cannot compare the screens of ${component.name} with '
      '${component.tagPrefix}$pubspecVersion.',
    ),
  };
}
