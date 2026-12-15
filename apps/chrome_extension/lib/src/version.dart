/// The version of the extension. A test keeps it equal to `version` in
/// `pubspec.yaml`, which the built extension cannot read.
const extensionVersion = '0.11.0';

/// The build that the extension sends with each pull (GH77-AC27). A server
/// with a minimum client version refuses a pull with no build.
const clientBuild = 'chrome-extension/$extensionVersion';
