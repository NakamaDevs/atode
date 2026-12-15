/// The file store of the Atode clients that have files: the phone app,
/// the CLI, and the desktop app (GH-77).
///
/// It needs `dart:io`. `atode_local` stays pure Dart (GH17-AC1), so a
/// browser client imports only that package.
library;

export 'src/bucket_file_storage_area.dart';
