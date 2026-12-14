/// The backup format of Atode (#71). It has no dart:io, so each client can
/// use it. A backup is one folder with `links.json` and `manifest.json`.
/// See `docs/specs/gh-71-cloud-backup.md`.
library;

export 'src/backup_format.dart';
