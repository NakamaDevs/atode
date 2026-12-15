import 'package:atode_local/atode_local.dart';
import 'package:atode_local_io/atode_local_io.dart';

/// Opens the file store of the app in [folder] (V2-AC6, GH77-AC24).
///
/// Each link lives in a bucket file, so a save writes one small file and
/// the app stays fast with a large library. Every other key is one file,
/// `<key>.json`. On Android, [folder] is in the app's private `filesDir`,
/// which no other app can read.
KeyedStorageArea openLinkFiles(String folder) =>
    BucketFileStorageArea(folder, bucketPrefix: KeyedLinkStore.keyPrefix);
