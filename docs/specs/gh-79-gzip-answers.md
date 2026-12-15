# GH-79 spec: compress server answers with gzip

Issue: [#79](https://github.com/NakamaDevs/atode/issues/79), step 3 of the
plan of [#77](https://github.com/NakamaDevs/atode/issues/77).
Releases: the next `server-v` release. No client changes.

## Goal

After the #41 import, a new client downloads about 245 MB in its first
sync: 300 `link.changes` pages of 500 states, the largest 816 kB
(`docs/research/2026-12-15-load-150k-links.md`). The #77 load tool found
that gzip makes a page much smaller, and that the server sends no gzip.
On 2026-12-15, production sent `main.dart.js` as 392,684 bytes with no
`Content-Encoding`, even for `Accept-Encoding: gzip`.

The server compresses each answer that gains from it, when the client asks
for gzip.

## What exists today

- Serverpod 4.2.0 has no compression setting. Its HTTP server is relic
  with the native adapter, which does not use `dart:io`, so
  `HttpServer.autoCompress` is not available.
- `Server.addMiddleware` adds a relic middleware. `server.dart` adds the
  sign-in, MCP, email, session cookie, and web app middlewares that way.
- The clients ask for gzip and decode it themselves: browsers (web app,
  extension), and `dart:io` `HttpClient` (CLI, desktop, mobile on
  `dart:io`). `cupertino_http` on iOS uses `NSURLSession`, which also
  decodes gzip. No client changes.

## Decisions

1. **gzip only.** Every client decodes gzip. Brotli would need a package,
   and the clients on `dart:io` do not decode it.
2. **One middleware, added first.** It is the outer layer, so it covers the
   API, the web files, the sign-in pages, and MCP.
3. **Only a body in memory.** The middleware compresses a body that has
   its bytes (`Body.bytes`). A streamed body, such as an MCP event stream,
   goes out as it is, so streaming does not change.
4. **Only text types.** `text/*`, `application/json`,
   `application/javascript`, `application/xml`, `image/svg+xml`, and the
   `+json` and `+xml` types. Fonts and images go out as they are.
5. **At least 1,024 bytes.** A smaller body gains little.
6. **Level 6**, the `dart:io` default. If the gzip body is not smaller, the
   answer goes out as it is.
7. **The request decides.** `Accept-Encoding` with `gzip` or `*` and a
   `q` above 0. `gzip;q=0` refuses it. `HEAD`, an answer with a
   `Content-Encoding`, and the statuses 204 and 304 go out as they are.
8. **Caches.** Each answer of a compressible type of at least 1,024 bytes
   gets `Vary: Accept-Encoding`, compressed or not. A compressed answer
   with an `ETag` gets the weak form `W/"..."`. The web files compare
   `If-None-Match` weakly, so a browser still gets `304`.
9. **Measure on the wire.** The load tool sends `Accept-Encoding: gzip`, as
   the clients do. It records the bytes on the wire and the JSON bytes of
   the first sync, and `--check` fails when the pages are not compressed.

## Acceptance criteria

```gherkin
Scenario: GH79-AC1 A sync page goes out with gzip
  Given an account with 200 links
  When a client calls link.changes with Accept-Encoding gzip
  Then the answer has Content-Encoding gzip and Vary Accept-Encoding
  And the decoded body is equal to the answer without gzip
  And the answer is at most half the size of the answer without gzip
```

Proof: integration test.

```gherkin
Scenario: GH79-AC2 No gzip when the client does not ask for it
  Given an account with 200 links
  When a client calls link.changes without Accept-Encoding, or with gzip;q=0
  Then the answer has no Content-Encoding
```

Proof: integration test and unit test.

```gherkin
Scenario: GH79-AC3 A small answer goes out as it is
  Given an answer of less than 1,024 bytes
  When a client asks for gzip
  Then the answer has no Content-Encoding
```

Proof: integration test.

```gherkin
Scenario: GH79-AC4 A web file goes out with gzip and keeps its 304
  Given a web app file of more than 1,024 bytes
  When a browser asks for it with gzip
  Then the answer has Content-Encoding gzip and a weak ETag
  And the same request with that ETag in If-None-Match gets 304
```

Proof: integration test.

```gherkin
Scenario: GH79-AC5 The Serverpod client reads gzip answers
  Given an account with 200 links
  When the Dart client of atode_client pulls every change page
  Then it gets the 200 states
```

Proof: integration test.

```gherkin
Scenario: GH79-AC6 The load tool measures the bytes on the wire
  Given 150,000 synthetic links
  When mise run load:links runs
  Then it reports the bytes on the wire and the JSON bytes of the first sync
  And --check fails when the sync pages are not compressed
```

Proof: script test, and the output in the #77 research table.

## Not covered

- Brotli and zstd.
- The answers of the admin web server port. The middleware covers the API
  port only.
- A cache of compressed web files. Each request compresses the file again.
  `main.dart.js` is about 390 kB; the time is in the measurements.
