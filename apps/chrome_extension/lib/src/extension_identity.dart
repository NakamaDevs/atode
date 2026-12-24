/// The name and the tooltip of this build, from its manifest (GH-131).
///
/// A local build has the name "Atode Dev", and the two release ZIPs have
/// "Atode". `scripts/extension_build.py` and `scripts/extension_store.py`
/// write the manifests.
final class ExtensionIdentity {
  const ExtensionIdentity({required this.name, required this.title});

  factory ExtensionIdentity.fromManifest(Map<String, Object?> manifest) =>
      ExtensionIdentity(
        name: manifest['name']! as String,
        title: (manifest['action']! as Map)['default_title']! as String,
      );

  final String name;

  /// The tooltip of the toolbar button when there is no warning.
  final String title;

  bool get isDev => name.endsWith(' Dev');

  /// The tooltip of the toolbar button, with the [warning] when it has one.
  String tooltip(String? warning) =>
      warning == null ? title : '$name: $warning';
}
