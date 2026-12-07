# M1 spec: `atode_core`

Issue: [#1](https://github.com/NakamaDevs/atode/issues/1). Plan:
[M1](../plans/2026-12-07-chrome-extension.md#m1-atode_core).

`atode_core` is the pure Dart domain model that every client and the server
share. It has no `dart:io`, `dart:html`, or Flutter imports. Its tests run on
the VM and in Chrome.

Each criterion has a test whose name starts with the criterion ID. M1-AC23 is
the exception: the `mise run verify` output proves it.

The `Link` entity (M1-AC1 to M1-AC10) was built before the spec rule existed.
Its tests were written first, but they were not committed red before the code.

## `Link`

**M1-AC1.** Given a link built with only url, normalized url, title, savedAt,
and source, when we read it, then it is unread, not archived, not a favorite,
and has no tags.

**M1-AC2.** Given a link built with every field, when we read it, then each
field has the value it was given.

**M1-AC3.** Given local times for savedAt, readAt, or archivedAt, when the link
stores them, then they are in UTC and mean the same instant.

**M1-AC4.** Given tags with spaces, blanks, and repeats, when the link stores
them, then it keeps each trimmed, non-empty tag once, in the given order.

**M1-AC5.** Given a link, when someone changes the tag list they passed in or
tries to add to `link.tags`, then the link's tags do not change.

**M1-AC6.** Given a link, when we call `markRead(at)`, then `readAt` is `at`.
When we then call `markUnread()`, then `readAt` is null.

**M1-AC7.** Given a link, when we call `archive(at)`, then `archivedAt` is `at`.
When we then call `unarchive()`, then `archivedAt` is null.

**M1-AC8.** Given a link, when we call `copyWith` with some fields, then only
those fields change.

**M1-AC9.** Given two links with the same fields, when we compare them, then
they are equal and have the same hash code. Given one different field, then
they are not equal.

**M1-AC10.** Given an empty or blank url or normalized url, when we build a
link, then it throws `ArgumentError`.

## URL normalization and the duplicate key

`normalizeUrl(String url)` returns the duplicate key. Two URLs with the same key
are the same saved item.

**M1-AC11.** Given a URL with upper-case letters in the scheme or host, when we
normalize it, then the scheme and host are lower case and the path keeps its
case. A Unicode host is lower-cased too: `BÜCHER.de` and `bücher.de` give one
key.

**M1-AC12.** Given `http://` with port 80 or `https://` with port 443, when we
normalize it, then the port is gone. Any other port stays.

**M1-AC13.** Given a URL with a fragment, when we normalize it, then the
fragment is gone.

**M1-AC14.** Given a URL with tracking parameters (any `utm_*`, `fbclid`,
`gclid`, `dclid`, `gbraid`, `wbraid`, `msclkid`, `mc_cid`, `mc_eid`, `igshid`,
`yclid`, `_hsenc`, `_hsmi`), when we normalize it, then those parameters are
gone and the other parameters stay. A parameter name that is not valid UTF-8
(such as `a%FF`) stays as it is.

**M1-AC15.** Given the same query parameters in a different order, when we
normalize both URLs, then they give the same key. Parameters are sorted by
name, and repeated names keep their original order.

**M1-AC16.** Given a URL whose query is empty after cleaning, when we normalize
it, then the key has no `?`. Given an empty path, then the path is `/`.

**M1-AC17.** Given surrounding spaces, when we normalize the URL, then they are
ignored.

**M1-AC18.** Given a string that is not an absolute `http` or `https` URL, when
we normalize it, then it throws `FormatException`.

**M1-AC19.** Given a URL, a title, a time, and a source, when we call
`Link.capture`, then the link's `url` is the trimmed input and its
`normalizedUrl` is `normalizeUrl(url)`.

**M1-AC24.** Given a url or normalized url that is not an absolute `http` or
`https` URL (for example `javascript:alert(1)`), when we build a link, call
`copyWith`, or decode one from JSON, then it fails: `ArgumentError` from the
constructor and `copyWith`, and `FormatException` from `Link.fromJson`. The
link does not check that the normalized url equals `normalizeUrl(url)`, so a
later change to the normalization rules does not break stored links.

## JSON

**M1-AC20.** Given any link, when we encode it with `toJson` and decode the
result with `Link.fromJson`, then we get an equal link. This holds after a
round trip through a JSON string too. Years outside 0000 to 9999 round-trip as
well (Dart writes them with a sign and six digits, for example `+010000`).

**M1-AC21.** Given a link, when we encode it, then times are ISO 8601 strings
in UTC, the source is its name (for example `chromeExtension`), and unset
`readAt` and `archivedAt` are null.

**M1-AC22.** Given JSON with a missing or wrongly typed field, an unknown
source, or a bad time, when we decode it, then it throws `FormatException`.
Every field is required, including `readAt` and `archivedAt`, which may be
null.

## Platforms

**M1-AC23.** Given the `atode_core` tests, when `mise run verify` runs, then
they pass on the VM and in Chrome (dart2js).
