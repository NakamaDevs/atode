# Changelog

All notable changes to the Atode server are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the server uses
[Semantic Versioning](https://semver.org/). Issue #15 adds the history of the
earlier releases.

## [Unreleased]

### Added

- Rate limits for each client IP (600 in 60 s) and each token (300 in 60 s),
  and a stricter limit for failed authentication (10 in 600 s for each client
  IP). The server answers `429` with `Retry-After` (M9, #10).
- The client IP comes from the rightmost `X-Forwarded-For` entry, and only
  when the request comes from a trusted proxy address (M9, #10).
- A bot score for each client IP. It logs at 10 points and blocks with `403`
  at 50 points. A token that authenticated in the last 10 minutes passes the
  block and the failed authentication limit (M9, #10).
- Docker rotates the server log at 10 MB and keeps 3 files (M9, #10).
