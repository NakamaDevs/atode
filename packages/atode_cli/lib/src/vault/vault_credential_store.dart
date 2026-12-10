import 'dart:io';

import 'package:atode_client/atode_client.dart';
import 'package:path/path.dart' as p;

import '../store/file_storage_area.dart' show ensurePrivateFolder, setMode;
import '../sync/storage_area.dart' show SerialLock;
import 'token_vault.dart';

/// The [CredentialStore] of one profile: the entry of the profile in the
/// secret store of the operating system (GH54-AC32).
///
/// The entry holds the refresh token and the access token of the device
/// session. A command is a new process, so an access token in memory would
/// make each command rotate the refresh token. The secret store protects
/// both the same way.
///
/// With the token in `ATODE_TOKEN` the store only reads, so the token is
/// sent as it is and never traded (GH54-AC35).
final class VaultCredentialStore implements CredentialStore {
  VaultCredentialStore(this.vault, this.profile, {this.folder});

  final TokenVault vault;
  final String profile;

  /// The folder of the profile, for the lock file. Null means no lock, as
  /// in a test.
  final Directory? folder;

  /// The name of the lock file. It is not the `lock` file of the links: a
  /// refresh runs inside a sync, which holds that one.
  static const lockName = 'auth.lock';

  /// The system ties a file lock to the process, so this keeps two calls
  /// of one process apart.
  final _serial = SerialLock();

  @override
  bool get canWrite {
    final vault = this.vault;
    return !(vault is EnvironmentVault && vault.fromEnvironment);
  }

  @override
  Future<DeviceCredential?> read() async =>
      DeviceCredential.decode(await vault.read(profile));

  @override
  Future<void> write(DeviceCredential credential) =>
      vault.write(profile, credential.encode());

  /// Holds a lock on the file [lockName] of the profile folder, so two
  /// `atode` processes never refresh at the same time (GH54-AC34): the
  /// second one reads the pair that the first one stored.
  @override
  Future<T> locked<T>(Future<T> Function() body) => _serial.run(() async {
    final folder = this.folder;
    if (folder == null) return body();
    await ensurePrivateFolder(folder);
    final path = p.join(folder.path, lockName);
    final isNew = !File(path).existsSync();
    final file = await File(path).open(mode: FileMode.append);
    try {
      if (isNew) setMode(path, 0x180);
      await file.lock(FileLock.blockingExclusive);
      try {
        return await body();
      } finally {
        await file.unlock();
      }
    } finally {
      await file.close();
    }
  });
}
