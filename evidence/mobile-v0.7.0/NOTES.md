## Evidence

The app keeps a library of 150,000 links
([#77](https://github.com/NakamaDevs/atode/issues/77), spec
`docs/specs/gh-77-scale.md`; the sync part comes from
[#76](https://github.com/NakamaDevs/atode/issues/76)).

- Each link lives in one of 256 small files (`KeyedLinkStore` on
  `BucketFileStorageArea`, package `atode_local_io`). A save writes one
  small file. Before, each save and each link of a sync wrote the full
  library again.
- The first start after the update moves the links of the old single
  file, `atode.links.v1.json`.
- A sync applies each page of 500 links when it comes and saves its
  place, so a stopped sync continues.
- The app sends its build, `mobile/0.7.0`, with each sync pull and with
  the server check. A server with a minimum client version refuses a pull
  with no build.

| Check | Result | File |
|---|---|---|
| `mise run mobile:check` with version 0.7.0: Pigeon output, analyze, and the app tests, with GH77-AC24 (the store and the move of the old file) and GH77-AC27 (the build) | 82 passed, 8 skipped | `mobile-check-output.txt` |
| The store tests of `atode_local_io` (GH77-AC15 to AC23, AC25, AC26) and of `atode_local` (GH-76) | passed in `mise run verify` | not kept |
| `dart run tool/store_scale.dart --keyed 150000` on a MacBook: the store time of a first sync of 150,000 links with about 1 KiB of attributes each, then one save, one find, and one list of every link | 19 s for all pages, one save under 1 ms | `store-scale-output.txt` |

The columns of `store-scale-output.txt` are: links, folder MB, seconds
for all pages, milliseconds for the last page, for one save, for one
find, and for a list of every link. The last line is the run with no
attributes.

**The list of every link is still slow with a large library.** The list
screen reads every link: about 4 s for 150,000 links with attributes on
a MacBook. A phone is slower. The split that keeps only the base fields
on the phone is later work of #77.

Not checked:

- The app on a phone or a simulator with a large library. All numbers
  are from a MacBook.
- A first sync of 150,000 links through the app. The store test stores
  pages of 500 links with no network.
- The update on a real phone with links in the old file. A unit test
  moves one link.
- The app against a server with `ATODE_MIN_CLIENT_VERSIONS` set.
