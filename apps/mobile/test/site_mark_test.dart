import 'package:atode_mobile/src/navigation.dart';
import 'package:atode_mobile/src/ui/site_mark.dart';
import 'package:atode_theme/navigation_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GH136-AC10 the marker has the color that the web app gives', () {
    // The rule of apps/web/lib/src/navigation_icons.dart: a hash of the
    // host without "www.", modulo 8.
    const tokens = AtodeNavigationTokens(Brightness.light);
    // 't' is 116 and 116 % 8 is 4. 'a' is 97 and 97 % 8 is 1.
    expect(siteHue('t', tokens), tokens.rose);
    expect(siteHue('www.a', tokens), tokens.blue);
  });

  test('GH136-AC6 and AC7 the tabs need 800 pixels at the usual text size', () {
    NavigationLayout of(double width, double scale) =>
        NavigationLayout.of(width, TextScaler.linear(scale));
    expect(of(799, 1), NavigationLayout.drawer);
    expect(of(800, 1), NavigationLayout.tabs);
    expect(of(900, 2), NavigationLayout.drawer);
    expect(of(1600, 2), NavigationLayout.tabs);
  });
}
