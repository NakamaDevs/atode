/// The parts of atode_local that need `dart:io`: the file store of the
/// phone and desktop clients (GH-77). A browser client must not import
/// this library.
library;

export 'src/bucket_file_storage_area.dart';
