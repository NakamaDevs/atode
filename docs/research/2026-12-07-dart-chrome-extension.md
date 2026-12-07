# Building the Chrome extension in Dart

Date: 2026-12-07. Question: can we write a Manifest V3 extension entirely in
Dart, with a Jaspr popup? Short answer: yes. Google ships one, and there's a
maintained package for the `chrome.*` APIs.

## What we found

- **Google's own Dart Debug Extension is MV3 and written in Dart.** It lives in
  `webdev/dwds/debug_extension_mv3` and is built with dart2js. That's the
  strongest evidence the approach works, service worker included.
- **`chrome_extension` gives typed bindings for the `chrome.*` APIs.** It's
  built on `dart:js_interop` static interop, one library per API (for example
  `package:chrome_extension/tabs.dart`). The latest version is 0.6.0, published
  2026-11-02, with `sdk: ^3.6.0`. Source: `xvrh/chrome_extension.dart`.
- **Flutter extensions exist too** (`flutter_chrome`, `extension_enabler`, and
  several write-ups). They build with `flutter build web --csp
  --no-web-resources-cdn`. We don't need that path for the popup, but it's
  useful later if we want to reuse Flutter widgets.
- **Jaspr has a client-only mode** (`jaspr: mode: client`, or `--no-ssr`) that
  writes static files to `build/jaspr`. Nobody we found documents a Jaspr
  extension specifically, so that part is our own experiment.

## MV3 rules that shape the build

- The service worker is registered in `background.service_worker`. A dart2js
  bundle loads as a classic worker, so we don't need `"type": "module"`.
- Dynamic `import()` doesn't work in the service worker. dart2js deferred
  loading uses it, so we avoid deferred imports there.
- No remotely hosted code. Everything ships in the zip.
- The worker shuts down when idle and restarts on events. Listeners must be
  registered synchronously in `main()`, not after an `await`.
- Extension pages allow `script-src 'self' 'wasm-unsafe-eval'`, so dart2wasm
  could work later. It's also accepted by the Chrome Web Store. We start with
  dart2js because it's the proven path.

## Plan for issue #1

1. `apps/chrome_extension/web/background.dart`: compiled with dart2js to
   `background.dart.js`. Registers the action click and a context menu, and
   saves the tab through `atode_client`.
2. `apps/chrome_extension` popup: Jaspr in client mode, built to static files,
   listing recent links.
3. A `mise` task that builds both, copies `manifest.json`, and zips the result
   for a GitHub release.
4. If Jaspr's generated `index.html` has an inline script, MV3's CSP will block
   it. We'd move it to a file.

## Sources

- [chrome_extension on pub.dev](https://pub.dev/packages/chrome_extension)
- [Dart Debug Extension MV3 (webdev)](https://dart.googlesource.com/webdev.git/+/9cc10d4/dwds/debug_extension_mv3/web/chrome_api.dart)
- [Extension service worker basics](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/basics)
- [Migrate to a service worker](https://developer.chrome.com/docs/extensions/migrating/to-service-workers/)
- [MV3 content security policy](https://developer.chrome.com/docs/extensions/mv3/manifest/content_security_policy/)
- [wasm-unsafe-eval on the Chrome Web Store](https://groups.google.com/a/chromium.org/g/chromium-extensions/c/sJiaTnFMLHQ)
- [Jaspr rendering modes](https://docs.jaspr.site/dev/modes)
- [flutter_chrome](https://pub.dev/packages/flutter_chrome), [extension_enabler](https://pub.dev/packages/extension_enabler/versions/1.1.0)
