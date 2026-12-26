# GH-121 spec: swipe a mobile link row to open, share, or copy the link

Issue: [#121](https://github.com/NakamaDevs/atode/issues/121).
Milestone: Mobile app v1. Component: mobile.
Builds on: [#85](https://github.com/NakamaDevs/atode/issues/85) (a tap on a
link opens the default browser).

History:

- 2026-12-18: the owner asked for swipe actions on the link row, with
  Safari, Chrome, and Brave on iOS and Chrome first on Android. The owner
  asked whether Dia has a mobile app.
- 2026-12-18: the owner asked not to label a plain `http` open as Safari,
  because iOS can send it to another default browser. Atode must not
  change `http` to `https`.
- 2026-12-21: the issue and this spec were written after the code. The
  owner then made a rule: no work without an issue and a spec.
- 2026-12-26: the change moved onto the Sessions view and the session label
  of [#126](https://github.com/NakamaDevs/atode/issues/126). Decisions 9 and
  10, GH121-AC8, and GH121-AC9 are new.
- 2026-12-26: [#136](https://github.com/NakamaDevs/atode/issues/136) adds the
  swipe to the rows in a session. See "Swipe on a row in a session" in
  [gh-133-global-navigation.md](gh-133-global-navigation.md#2-flutter-mobile).

## Goal

From the link list, a person opens a link in the browser of their choice,
shares it, or copies it, with one swipe and one tap. The app never says
that a link opens in a browser when the system can send it somewhere else.

## What exists today

Read on `main` at `f989dc32` on 2026-12-18.

- A tap on a row opens the default browser through Pigeon
  `LinkHost.openExternal` (#85).
- `onLongPress` on the row does nothing.
- The app has no share or copy action on a row, and no browser choice.

## Scope and non-goals

In scope: the swipe actions on the mobile link row on iOS and Android,
the native browser list, the open in one browser, the share sheet, and
copy to the clipboard.

Not in scope:

- A swipe action that archives or deletes a link (#69 owns those).
- A setting to change the default browser in Atode.
- A swipe on a row in the archive.
- Dia. It has no iOS or Android app.
- An in-app browser.

## Decisions

1. **Swipe right shows browsers, swipe left shows Share and Copy link.**
   Only one row is open at a time. A tap on an open row closes it and does
   not open the link.
2. **Only installed browsers show.** iOS checks Safari, Chrome, and Brave
   with `canOpenURL`. The schemes are in `LSApplicationQueriesSchemes`.
   Android lists every app that answers a `VIEW` `BROWSABLE` `https`
   intent, through a `<queries>` entry. The list is read again when the
   app comes back to the foreground.
3. **Order.** iOS: Safari, Chrome, Brave. Android: Chrome first, then the
   other browsers by name.
4. **iOS URL forms.**
   - Safari: `x-safari-https://` for an `https` link.
   - Chrome: `googlechromes://` or `googlechrome://`, from the
     [Chromium documentation](https://chromium.googlesource.com/chromium/src/+show/main/docs/ios/opening_links.md).
   - Brave: `brave://open-url?url=<percent-encoded URL>`. This form comes
     from community reports, not Brave documentation.
5. **Safari opens only `https` links.** iOS has no `x-safari-http` scheme
   (it refuses it with error 115). A plain `http` open goes to the default
   browser, which can be another app. So the Safari button on an `http`
   link opens nothing. It shows "Safari opens only https links from
   Atode" and tells the user to tap the link to open it in the default
   browser. `WebBrowser.opensHttp` carries this limit from the native side.
6. **Atode never changes a URL.** `http` stays `http` and `https` stays
   `https` for every browser.
7. **The long press stays as it is.**
8. **Accessibility.** Every swipe action is also a custom semantics action
   on the row. Each visible button is a semantics button with an
   identifier `swipe-action-<id>`.
9. **The buttons scroll when they do not fit.** Android can list many
   browsers. At least 48 px of an open row stay on the screen, so the
   person can always close it.
10. **The session label of #126 moves with its row.** A swipe can start on
    the label. A tap on the label of an open row only closes the row.

## Acceptance criteria

```gherkin
Scenario: GH121-AC1 A swipe right opens the link in an installed browser
  Given a link row and the installed browsers that the platform reports
  When the person swipes the row to the right and taps a browser
  Then the row shows only the installed browsers, in the order of decision 3
  And the app asks the platform to open the unchanged URL in that browser
```

Proof: widget tests and iOS simulator steps 10 and 11.

```gherkin
Scenario: GH121-AC2 A swipe left shares or copies the link
  Given a link row
  When the person swipes the row to the left and taps Share or Copy link
  Then Share opens the system share sheet with the URL
  And Copy link puts the URL on the clipboard and shows "Link copied"
```

Proof: widget tests. Not verified on a device.

```gherkin
Scenario: GH121-AC3 Safari refuses an http link and says why
  Given a link with an http URL
  When the person taps Safari on its row
  Then the app shows "Safari opens only https links from Atode"
  And the app makes no platform call and sends no request
  And Chrome and Brave get the http URL unchanged
```

Proof: unit and widget tests, Swift tests, and iOS simulator step 10.

```gherkin
Scenario: GH121-AC4 Safari opens an https link unchanged
  Given a link with an https URL
  When the person taps Safari on its row
  Then Safari opens the same https URL
```

Proof: Swift tests and iOS simulator step 11.

```gherkin
Scenario: GH121-AC5 Only one row is open, and other gestures do not open one
  Given a row with its buttons open
  When the person makes a short swipe, swipes the other way, taps the row, or swipes another row
  Then the open row closes, and a tap on it does not open the link
  And a long press or a pull to sync opens no buttons
```

Proof: widget tests.

```gherkin
Scenario: GH121-AC6 A screen reader user runs every action without a swipe
  Given a screen reader on the link row
  When the person picks an action from the row's actions
  Then the app runs the same action as the swipe button
```

Proof: widget tests.

```gherkin
Scenario: GH121-AC7 A failed open or share shows an error
  Given the platform fails to open or to share the link
  When the person taps the browser or Share
  Then the app shows an error message
```

Proof: unit and widget tests.

```gherkin
Scenario: GH121-AC8 Each browser can be reached when many are installed
  Given a phone with more browsers than fit beside the row
  When the person swipes the row to the right and scrolls the buttons
  Then the person can tap the last browser
  And a part of the row stays on the screen to close the buttons
```

Proof: a widget test with eight browsers on a screen 360 px wide.

```gherkin
Scenario: GH121-AC9 A row with a session label swipes as the other rows do
  Given a link row with a session label
  When the person swipes the row, also from the label
  Then the buttons show, and a tap on the label only closes the row
  And a tap on the label of a closed row opens the session
```

Proof: a widget test.

## Tests

- Dart unit and widget tests: `apps/mobile/test/swipe_link_actions_test.dart`,
  with fake link actions. They cover AC1 to AC9.
- Swift tests: `ExternalLinksTests` in
  `apps/mobile/ios/RunnerTests/RunnerTests.swift`. They cover the URL forms
  of decision 4, the refusals, and the browser list on the simulator.
- iOS simulator end to end: steps 10 and 11 of `scripts/mobile_ios_e2e.py`,
  with Maestro flows `ios_swipe_show_browsers.yaml`,
  `ios_safari_http_refused.yaml`, and `ios_safari_https_opened.yaml`. Step
  10 checks that an `http` link makes no request. Step 11 opens an `https`
  link to a local server with a self-signed certificate. Safari shows its
  certificate warning, which proves that Safari got the `https` URL.
- Android: `mise run mobile:package` builds the APK. No test runs on a
  device.

## Not verified before release

- A real iPhone with Chrome and Brave installed. The simulator has only
  Safari.
- The Brave URL form on a device.
- Android browser list, open, and share at runtime.
- Share and Copy link on a device.

## Evidence

`evidence/mobile-gh85-swipe-link-actions-2026-12-18/`. The folder name
uses #85 because the work started under that issue.
