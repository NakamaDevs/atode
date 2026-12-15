/// The backup format of Atode (#71). It has no dart:io, so each client can
/// use it. A backup is one folder with `links.json` and `manifest.json`.
/// It also plans and applies a restore (#72). See
/// `docs/specs/gh-71-cloud-backup.md` and `docs/specs/gh-72-restore.md`.
library;

export 'src/article_store.dart';
export 'src/backup_format.dart';
export 'src/restore.dart';
