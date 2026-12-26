import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

/// The corner of a tile: `--radius-2xl` of the web app.
const tileRadius = AtodeNavigationTokens.radius * 1.8;

String _bare(String host) => host.replaceFirst(RegExp(r'^www\.'), '');

/// The color of [host]. The web app has the same rule, so a site has one
/// color in each app (GH136-AC10). The desktop app has a copy of this file.
Color siteHue(String host, AtodeNavigationTokens tokens) {
  final hues = [
    tokens.violet,
    tokens.blue,
    tokens.amber,
    tokens.teal,
    tokens.rose,
    tokens.green,
    tokens.indigo,
    tokens.brown,
  ];
  final seed = _bare(host).codeUnits.fold(0, (h, c) => (31 * h + c) % 997);
  return hues[seed % hues.length];
}

/// The first letter of a site on its color. No request goes to the site.
class SiteMark extends StatelessWidget {
  const SiteMark(this.host, {super.key});

  final String host;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final tokens = AtodeNavigationTokens(theme.brightness);
    final hue = siteHue(host, tokens);
    final letter = Color.lerp(theme.colorScheme.foreground, hue, 0.76)!;
    final name = _bare(host);
    return ExcludeSemantics(
      child: Container(
        key: const ValueKey('site-mark'),
        width: AtodeNavigationTokens.compactTile,
        height: AtodeNavigationTokens.compactTile,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color.lerp(theme.colorScheme.background, hue, 0.13),
          borderRadius: BorderRadius.circular(tileRadius),
        ),
        child: name.isEmpty
            ? Icon(
                LucideIcons.bookmark,
                size: AtodeNavigationTokens.icon,
                color: letter,
              )
            : Text(
                String.fromCharCode(name.runes.first).toUpperCase(),
                // The tile does not grow with the text of the system.
                textScaler: TextScaler.noScaling,
                style: theme.textTheme.large.copyWith(
                  color: letter,
                  fontSize: 15,
                  height: 1,
                ),
              ),
      ),
    );
  }
}
