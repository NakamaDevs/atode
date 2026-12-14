import 'dart:convert';

import 'package:atode_local/atode_local.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A [StorageArea] in `flutter_secure_storage`: the Keychain on iOS, and
/// values that a Keystore key encrypts on Android (V2-AC15, GH-20 spec).
///
/// It holds the sync settings, with the token, and the access token of the
/// device session. Nothing else. Each value is stored as JSON text.
final class SecureStorageArea implements StorageArea {
  SecureStorageArea([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // Only this app, and only after the first unlock: the app
            // syncs on start, which can come before the next unlock.
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<Object?> get(String key) async {
    final text = await _storage.read(key: key);
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> set(String key, Object? value) =>
      _storage.write(key: key, value: jsonEncode(value));

  @override
  Future<void> remove(String key) => _storage.delete(key: key);
}
