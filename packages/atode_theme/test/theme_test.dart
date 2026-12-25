import 'dart:io';

import 'package:atode_theme/atode_theme.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shad/shad.dart';

/// Counts each HTTP client that code under test makes through dart:io.
final class _CountingOverrides extends HttpOverrides {
  var clients = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    clients++;
    return super.createHttpClient(context);
  }
}

/// The SHA-256 of each Inter file in google_fonts 9.0.0
/// (lib/src/google_fonts_parts/part_i.dart).
const _interFiles = {
  'Inter-Regular.ttf':
      '15b294b67f2f8bbc04d990023ef4aec66502b87dc9040d84abe5f896ccb693de',
  'Inter-Medium.ttf':
      '36a36ff7ac46dc2aeceac3a80a87a67e7b844b8fc936699259aac8fba9bcf734',
  'Inter-SemiBold.ttf':
      '334bb2c51aeba5f566abac8d03a7e75ab3234d6926b52e92a85dc704129258b5',
  'Inter-Bold.ttf':
      '76121a34a606cc8a0e1ef5a47d2b9ba9678c41f5c852d63eb28f62069373bfad',
  'Inter-ExtraBold.ttf':
      '6af943899936fd3fd15a5889db4a384cec311c9bfe33d74bcfd3e0ae56f1b1d1',
  'Inter-Italic.ttf':
      '0e6e7a16caca2f42fb4966bf550abe48a84dc8de32d326797c8c03e6357c0133',
};

void main() {
  /// Draws [child] in the light theme and returns what google_fonts
  /// printed while its fonts loaded.
  Future<List<String>> draw(WidgetTester tester, Widget child) async {
    final printed = <String>[];
    final before = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
    addTearDown(() => debugPrint = before);
    await tester.pumpWidget(
      ShadApp(theme: atodeLightTheme, darkTheme: atodeDarkTheme, home: child),
    );
    // The loads start in the fake clock of the test, and they read the
    // assets in real time. So give them both until no load is left. A font
    // that is not in the assets completes with an error, and google_fonts
    // prints it.
    for (var round = 0; round < 2; round++) {
      var done = false;
      void finish([Object? _]) => done = true;
      GoogleFonts.pendingFonts().then(finish, onError: finish);
      for (var i = 0; i < 400 && !done; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(done, isTrue, reason: 'the font loads did not end');
    }
    debugPrint = before;
    return printed;
  }

  test('GH133-AC15 the design tokens match the active shad theme', () {
    for (final theme in [atodeLightTheme, atodeDarkTheme]) {
      final tokens = AtodeNavigationTokens(theme.brightness);
      expect(tokens.page, theme.colorScheme.background);
      expect(tokens.ink, theme.colorScheme.foreground);
      expect(tokens.primary, theme.colorScheme.primary);
      expect(theme.radius, BorderRadius.circular(AtodeNavigationTokens.radius));
      expect(tokens.active, isNot(equals(tokens.selected)));
    }
    expect(AtodeNavigationTokens.wide, 800);
    expect(AtodeNavigationTokens.target, greaterThanOrEqualTo(44));
  });

  test('GH60-AC2 the light theme is the theme of the owner', () {
    final expected = ShadThemeData(
      brightness: Brightness.light,
      colorScheme: const ShadZincColorScheme.light().applyAccentScheme(
        ShadAccentScheme.cyanLight,
      ),
      radius: BorderRadius.circular(5.8),
      textTheme: ShadTextTheme.fromGoogleFont(GoogleFonts.inter),
      style: ShadStyleTokens.luma,
    );
    expect(atodeLightTheme.brightness, Brightness.light);
    expect(atodeLightTheme.colorScheme, expected.colorScheme);
    expect(
      atodeLightTheme.colorScheme.primary,
      ShadAccentScheme.cyanLight.primary,
    );
    expect(atodeLightTheme.radius, BorderRadius.circular(5.8));
    expect(atodeLightTheme.style, ShadStyleTokens.luma);
    expect(atodeLightTheme.textTheme.googleFontBuilder, GoogleFonts.inter);
    expect(atodeLightTheme, expected);
  });

  test('GH60-AC3 the dark theme matches the light theme', () {
    expect(atodeDarkTheme.brightness, Brightness.dark);
    expect(
      atodeDarkTheme.colorScheme,
      const ShadZincColorScheme.dark().applyAccentScheme(
        ShadAccentScheme.cyanDark,
      ),
    );
    expect(atodeDarkTheme.radius, atodeLightTheme.radius);
    expect(atodeDarkTheme.style, atodeLightTheme.style);
    expect(atodeDarkTheme.textTheme.googleFontBuilder, GoogleFonts.inter);
  });

  test('GH60-AC4 each bundled Inter file is the file that google_fonts '
      '9.0.0 names', () {
    final found = {
      for (final file in Directory('fonts').listSync().whereType<File>())
        if (file.path.endsWith('.ttf'))
          file.uri.pathSegments.last: sha256
              .convert(file.readAsBytesSync())
              .toString(),
    };
    expect(found, _interFiles);
  });

  testWidgets('GH60-AC4 each text style of the theme loads Inter from the '
      'assets', (tester) async {
    useBundledFonts();
    final printed = await draw(
      tester,
      Builder(
        builder: (context) {
          final text = ShadTheme.of(context).textTheme;
          return ListView(
            children: [
              for (final style in [
                text.h1Large,
                text.h1,
                text.h2,
                text.h3,
                text.h4,
                text.p,
                text.blockquote,
                text.table,
                text.list,
                text.lead,
                text.large,
                text.small,
                text.muted,
              ])
                Text('Atode', style: style),
              for (final weight in [
                FontWeight.w400,
                FontWeight.w500,
                FontWeight.w600,
                FontWeight.w700,
                FontWeight.w800,
              ])
                Text('Atode', style: GoogleFonts.inter(fontWeight: weight)),
              const ShadButton(child: Text('Atode')),
              const ShadInput(placeholder: Text('Atode')),
            ],
          );
        },
      ),
    );
    expect(printed.where((line) => line.contains('google_fonts')), isEmpty);
    final style = GoogleFonts.inter();
    expect(style.fontFamily, startsWith('Inter'));
  });

  testWidgets('GH60-AC5 no request starts, also for a weight that is not in '
      'the package', (tester) async {
    final overrides = _CountingOverrides();
    final before = HttpOverrides.current;
    HttpOverrides.global = overrides;
    addTearDown(() => HttpOverrides.global = before);
    useBundledFonts();
    final printed = await draw(
      tester,
      Text('Atode', style: GoogleFonts.inter(fontWeight: FontWeight.w200)),
    );
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
    expect(overrides.clients, 0);
    expect(
      printed.join('\n'),
      contains('GoogleFonts.config.allowRuntimeFetching is false'),
    );
    final refused = await tester.runAsync(() async {
      try {
        await GoogleFonts.config.httpClient!.get(
          Uri.parse('https://atode.example/'),
        );
        return false;
      } on StateError {
        return true;
      }
    });
    expect(refused, isTrue);
    expect(overrides.clients, 0);
  });

  test(
    'GH60-AC6 the license of Inter is an asset and a license entry',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      useBundledFonts();
      final asset = await rootBundle.loadString(
        interLicenseAsset.split('/').skip(2).join('/'),
      );
      expect(asset, contains('SIL OPEN FONT LICENSE Version 1.1'));
      expect(asset, contains('The Inter Project Authors'));
      final entries = await LicenseRegistry.licenses
          .where((entry) => entry.packages.contains('Inter'))
          .toList();
      expect(entries, hasLength(1));
      final text = entries.single.paragraphs.map((p) => p.text).join('\n');
      expect(text, contains('SIL OPEN FONT LICENSE Version 1.1'));
      expect(interLicenseAsset, 'packages/atode_theme/fonts/OFL.txt');
    },
  );
}
