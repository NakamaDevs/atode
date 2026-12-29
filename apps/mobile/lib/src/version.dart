/// The version of the app. A test keeps it equal to `version` in
/// `pubspec.yaml`.
const mobileVersion = '0.10.0';

/// The build that the app sends with each pull (GH77-AC27). A server with
/// a minimum client version refuses a pull with no build.
const clientBuild = 'mobile/$mobileVersion';
