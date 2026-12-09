# Atode

Atode (後で, "later") is a read-later app. It replaces Pocket and GoodLinks.
You capture a link, and you read it later on any device.

[![The Atode architecture map](docs/images/architecture-map.png)](https://www.celesketch.com/p/e76zdv232fptivur7a2d2d6c61a6704e)

Select the image to open the 3D map. [docs/architecture.md](docs/architecture.md)
describes each part and has flow diagrams for a save, a sync, and a sign-in.

## Plan

- Capture: a Chrome extension first, then the share sheet on iOS and Android.
- List: a Flutter app for mobile and desktop, and a Jaspr web app.
- Import: a GoodLinks importer that sends batches and can resume.
- Storage: local-first on each client, with sync through CloudKit or a
  multi-tenant Serverpod backend.

Everything is Dart. Shared code lives in pure-Dart packages under `packages/`.
The apps under `apps/` use them.

## Contributing

Atode is open source under the MIT license. Work is tracked in
[GitHub issues](https://github.com/NakamaDevs/atode/issues).
The [project board](https://github.com/orgs/NakamaDevs/projects/5) shows
the status of each issue. [docs/project-board.md](docs/project-board.md) says
how it is set up and how to keep it current.

Run `mise run git-hooks:install` once, then `mise run verify` before you push.

`mise run dev` starts Postgres, the server, and the web app on your machine,
with one dashboard for their logs. [docs/development.md](docs/development.md)
says how to use it.
