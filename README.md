# Atode

Atode (後で, "later") is a read-later app. It replaces Pocket and GoodLinks.
You capture a link, and you read it later on any device.

## Plan

- Capture: a Chrome extension first, then the share sheet on iOS and Android.
- List: a Flutter app for mobile and desktop, and a Jaspr web app.
- Import: a GoodLinks importer that sends batches and can resume.
- Storage: local-first on each client, with sync through CloudKit or a
  multi-tenant Serverpod backend.

Everything is Dart. Shared code lives in pure-Dart packages under `packages/`.
The apps under `apps/` use them.

## Work

- Linear: project Atode (P-APP-63) in team APP.
- Delivery route: `solo`. See `AGENTS.md`.
- Run `mise run git-hooks:install` once, then `mise run verify` before you push.
