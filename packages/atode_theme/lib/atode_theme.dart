/// The Atode theme for the Flutter apps (#60): the light and the dark shad
/// theme, and the Inter font from the assets of this package.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shad/shad.dart';

import 'navigation_tokens.dart';

export 'navigation_tokens.dart';

ShadThemeData _theme(Brightness brightness) => ShadThemeData(
  brightness: brightness,
  colorScheme: switch (brightness) {
    Brightness.light => const ShadZincColorScheme.light().applyAccentScheme(
      ShadAccentScheme.cyanLight,
    ),
    Brightness.dark => const ShadZincColorScheme.dark().applyAccentScheme(
      ShadAccentScheme.cyanDark,
    ),
  },
  radius: BorderRadius.circular(AtodeNavigationTokens.radius),
  textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
  style: ShadStyleTokens.luma,
);

/// The light theme (GH60-AC2).
final ShadThemeData atodeLightTheme = _theme(Brightness.light);

/// The dark theme (GH60-AC3).
final ShadThemeData atodeDarkTheme = _theme(Brightness.dark);

/// The asset key of the license of Inter in an app that uses this package
/// (GH60-AC6).
const interLicenseAsset = 'packages/atode_theme/fonts/OFL.txt';

/// The key of the same file in the tests of this package, where the
/// package is the root.
const _ownLicenseAsset = 'fonts/OFL.txt';

var _licenseAdded = false;

/// Makes google_fonts take Inter from the assets of this package only
/// (GH60-AC4, GH60-AC5), and adds the license of Inter to the license list
/// (GH60-AC6). Call it before `runApp`.
///
/// google_fonts looks in the assets first. After this call, it does not
/// try the network for a font that is not there, and its HTTP client
/// refuses every request.
void useBundledFonts() {
  GoogleFonts.config
    ..allowRuntimeFetching = false
    ..httpClient = _NoNetworkClient();
  if (_licenseAdded) return;
  _licenseAdded = true;
  LicenseRegistry.addLicense(() async* {
    String text;
    try {
      text = await rootBundle.loadString(interLicenseAsset);
    } on FlutterError {
      text = await rootBundle.loadString(_ownLicenseAsset);
    }
    yield LicenseEntryWithLineBreaks(const ['Inter'], text);
  });
}

/// Refuses each request, so that a font can never come from the network.
final class _NoNetworkClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw StateError('Atode does not download fonts: ${request.url.host}.');
}
