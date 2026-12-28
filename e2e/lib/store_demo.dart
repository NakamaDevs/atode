/// The synthetic account, links, and tabs of the Chrome Web Store images
/// (GH-84) and of the product video (GH-170), and the steps that both
/// captures share.
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart';
import 'package:puppeteer/puppeteer.dart';

import 'atode_server_harness.dart';
import 'extension_harness.dart';

/// The synthetic person, who signs in with the stub GitHub.
const login = 'maya';

/// The width of the popup, from `popup.css`.
const popupWidth = 360;

/// Chrome shows at most 600 px of a popup. This is the part that fits.
const popupHeight = 560;

typedef Fake = ({String url, String title, List<String> sessions, bool read});

Fake link(
  String url,
  String title, {
  List<String> sessions = const [],
  bool read = false,
}) => (url: url, title: title, sessions: sessions, read: read);

/// The saved links, the newest first.
final links = [
  link(
    'https://fieldnotes.example/tide-pools',
    'A field guide to tide pools',
    sessions: ['Reading for Sunday'],
  ),
  link(
    'https://ovenlight.example/sourdough-starter',
    'How a sourdough starter works',
    read: true,
  ),
  link(
    'https://slowrail.example/night-trains',
    'Night trains across Europe: a route map',
  ),
  link(
    'https://skyatlas.example/dark-sky',
    'Why the sky is dark at night',
    sessions: ['Reading for Sunday'],
  ),
  link(
    'https://birdline.example/songs',
    "A beginner's guide to bird songs",
    sessions: ['Reading for Sunday'],
  ),
  for (final (path, title) in [
    ('raised-beds', 'Raised beds for a small garden'),
    ('spring-calendar', 'What to plant in spring, month by month'),
    ('rain-barrel', 'How to install a rain barrel'),
    ('compost', 'Compost with no garden'),
  ])
    link('https://greenplot.example/$path', title, sessions: ['Garden plan']),
  for (final (path, title) in [
    ('small-kitchens', 'Twelve small kitchens with good light'),
    ('counter-height', 'The right height for a counter'),
    ('tile-guide', 'A guide to kitchen tiles'),
    ('quiet-hoods', 'Range hoods that are quiet'),
    ('open-shelves', 'Open shelves: what to know first'),
    ('paint-colors', 'Paint colors that stay clean'),
  ])
    link('https://homebench.example/$path', title, sessions: ['Kitchen ideas']),
  for (final (path, title) in [
    ('first-talk', 'How to plan your first talk'),
    ('clear-slides', 'Slides that people can read'),
  ])
    link('https://stagecraft.example/$path', title, sessions: ['Talk in May']),
];

/// The open tabs that "Save all tabs" saves.
const sessionName = 'Weekend in Lisbon';
const tabs = [
  ('https://slowrail.example/lisbon', 'Lisbon by train'),
  ('https://cityfeet.example/alfama', 'A walk through Alfama'),
  ('https://cityfeet.example/viewpoints', 'Seven viewpoints over Lisbon'),
  ('https://ovenlight.example/custard-tarts', 'Where to eat custard tarts'),
  ('https://dayboat.example/tagus-ferry', 'The ferry across the Tagus'),
];

/// Gives the popup of a tab what the popup of the toolbar button has: a tab
/// to save, and the window [id]. Chrome gives a test no way to take a
/// picture of the toolbar popup at another scale.
const asToolbarPopup = '''(id) => {
  chrome.tabs.getCurrent = async () => undefined;
  if (id !== null) chrome.windows.getCurrent = async () => ({id});
}''';

/// Signs in from the [options] page to the server at [url], through the stub
/// GitHub.
Future<void> signInWithStub(
  ExtensionHarness chrome,
  Page options,
  String url,
) async {
  await options.click('[data-test="server-url"]', clickCount: 3);
  await options.keyboard.press(Key.backspace);
  await options.type('[data-test="server-url"]', url);
  final opened = chrome.browser.onTargetCreated
      .where((target) => target.url.contains('/oauth/authorize'))
      .first
      .timeout(const Duration(seconds: 30));
  await options.click('[data-action="sign-in"]');
  final window = await (await opened).page;
  await window.waitForSelector('#github, #allow', visible: true);
  if (await window.$OrNull('#allow') == null) {
    await Future.wait([
      window.waitForNavigation(wait: Until.networkIdle),
      window.click('#github'),
    ]);
    await window.waitForSelector('#allow', visible: true);
  }
  await window.click('#allow');
}

/// Saves [rows] to the account of [server], the newest first.
Future<void> seedLinks(AtodeServerHarness server, List<Fake> rows) async {
  final now = DateTime.now().toUtc();
  final client = server.client();
  try {
    await client.link.save([
      for (final (index, one) in rows.indexed)
        LinkData(
          url: one.url,
          normalizedUrl: normalizeUrl(one.url),
          title: one.title,
          savedAt: now.subtract(Duration(hours: index + 1)),
          tags: [for (final name in one.sessions) 'session:$name'],
          favorite: false,
          source: 'chromeExtension',
        ),
    ]);
  } finally {
    client.close();
  }
}
