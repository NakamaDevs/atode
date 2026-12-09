import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'token_vault.dart';

/// Keeps tokens in the login Keychain of macOS as generic passwords, with
/// the service [service] and the profile as the account (GH34-AC6).
///
/// It calls `Security.framework` over `dart:ffi`. It does not run
/// `/usr/bin/security add-generic-password -w <token>`: that puts the token
/// in the arguments of a process, which `ps` shows.
///
/// The `atode` binary is not signed with a Developer ID. macOS ties an entry
/// to the program that wrote it, so it can ask for the login password when
/// a new build reads an entry of an older build.
final class MacKeychainVault implements TokenVault {
  MacKeychainVault({this.service = vaultService});

  final String service;

  @override
  String get description => 'the macOS Keychain';

  static const _success = 0;
  static const _itemNotFound = -25300;

  static _Keychain? _loaded;
  static _Keychain get _keychain => _loaded ??= _Keychain();

  @override
  Future<String?> read(String profile) async {
    final api = _keychain;
    final scope = _Scope(api);
    try {
      final query = scope.dictionary({
        api.kSecClass: api.kSecClassGenericPassword,
        api.kSecAttrService: scope.string(service),
        api.kSecAttrAccount: scope.string(profile),
        api.kSecReturnData: api.kCFBooleanTrue,
        api.kSecMatchLimit: api.kSecMatchLimitOne,
      });
      final result = calloc<Pointer<Void>>();
      try {
        final status = api.secItemCopyMatching(query, result);
        if (status == _itemNotFound) return null;
        _check(status, 'read');
        final data = result.value;
        if (data == nullptr) return null;
        try {
          final length = api.cfDataGetLength(data);
          final bytes = api.cfDataGetBytePtr(data).asTypedList(length);
          return utf8.decode(bytes);
        } finally {
          api.cfRelease(data);
        }
      } finally {
        calloc.free(result);
      }
    } finally {
      scope.release();
    }
  }

  @override
  Future<void> write(String profile, String token) async {
    final api = _keychain;
    final scope = _Scope(api);
    try {
      final secret = scope.data(utf8.encode(token));
      final query = {
        api.kSecClass: api.kSecClassGenericPassword,
        api.kSecAttrService: scope.string(service),
        api.kSecAttrAccount: scope.string(profile),
      };
      final update = api.secItemUpdate(
        scope.dictionary(query),
        scope.dictionary({api.kSecValueData: secret}),
      );
      if (update == _success) return;
      if (update != _itemNotFound) _check(update, 'replace');
      final add = api.secItemAdd(
        scope.dictionary({
          ...query,
          api.kSecAttrLabel: scope.string('Atode CLI ($profile)'),
          api.kSecValueData: secret,
        }),
        nullptr,
      );
      _check(add, 'store');
    } finally {
      scope.release();
    }
  }

  @override
  Future<bool> delete(String profile) async {
    final api = _keychain;
    final scope = _Scope(api);
    try {
      final status = api.secItemDelete(
        scope.dictionary({
          api.kSecClass: api.kSecClassGenericPassword,
          api.kSecAttrService: scope.string(service),
          api.kSecAttrAccount: scope.string(profile),
        }),
      );
      if (status == _itemNotFound) return false;
      _check(status, 'delete');
      return true;
    } finally {
      scope.release();
    }
  }

  /// Throws for any [status] but success. The message holds the number
  /// only, which is safe to show.
  static void _check(int status, String action) {
    if (status == _success) return;
    throw VaultException(
      'The macOS Keychain did not $action the token (OSStatus $status). '
      'Unlock the login keychain and try again.',
    );
  }
}

/// CoreFoundation objects that one call made, released together.
final class _Scope {
  _Scope(this._api);

  final _Keychain _api;
  final _owned = <Pointer<Void>>[];

  Pointer<Void> _own(Pointer<Void> object) {
    if (object == nullptr) {
      throw const VaultException('macOS could not make a Keychain value.');
    }
    _owned.add(object);
    return object;
  }

  Pointer<Void> string(String text) {
    final native = text.toNativeUtf8();
    try {
      return _own(
        _api.cfStringCreateWithCString(nullptr, native, _Keychain.utf8Encoding),
      );
    } finally {
      malloc.free(native);
    }
  }

  /// A CFData copy of [bytes]. The buffer that held them here is set to
  /// zero before it is freed.
  Pointer<Void> data(List<int> bytes) {
    final buffer = malloc<Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      buffer.asTypedList(bytes.length).setAll(0, bytes);
      return _own(_api.cfDataCreate(nullptr, buffer, bytes.length));
    } finally {
      buffer.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
      malloc.free(buffer);
    }
  }

  Pointer<Void> dictionary(Map<Pointer<Void>, Pointer<Void>> entries) {
    final keys = malloc<Pointer<Void>>(entries.length);
    final values = malloc<Pointer<Void>>(entries.length);
    try {
      var index = 0;
      for (final entry in entries.entries) {
        keys[index] = entry.key;
        values[index] = entry.value;
        index++;
      }
      return _own(
        _api.cfDictionaryCreate(
          nullptr,
          keys,
          values,
          entries.length,
          _api.keyCallBacks,
          _api.valueCallBacks,
        ),
      );
    } finally {
      malloc.free(keys);
      malloc.free(values);
    }
  }

  void release() {
    for (final object in _owned.reversed) {
      _api.cfRelease(object);
    }
    _owned.clear();
  }
}

/// The functions and constants of CoreFoundation and Security that the
/// vault uses.
final class _Keychain {
  _Keychain()
    : _core = DynamicLibrary.open(
        '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation',
      ),
      _security = DynamicLibrary.open(
        '/System/Library/Frameworks/Security.framework/Security',
      );

  final DynamicLibrary _core;
  final DynamicLibrary _security;

  /// `kCFStringEncodingUTF8`.
  static const utf8Encoding = 0x08000100;

  late final cfStringCreateWithCString = _core
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Uint32),
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, int)
      >('CFStringCreateWithCString');

  late final cfDataCreate = _core
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Uint8>, IntPtr),
        Pointer<Void> Function(Pointer<Void>, Pointer<Uint8>, int)
      >('CFDataCreate');

  late final cfDataGetLength = _core
      .lookupFunction<
        IntPtr Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('CFDataGetLength');

  late final cfDataGetBytePtr = _core
      .lookupFunction<
        Pointer<Uint8> Function(Pointer<Void>),
        Pointer<Uint8> Function(Pointer<Void>)
      >('CFDataGetBytePtr');

  late final cfDictionaryCreate = _core
      .lookupFunction<
        Pointer<Void> Function(
          Pointer<Void>,
          Pointer<Pointer<Void>>,
          Pointer<Pointer<Void>>,
          IntPtr,
          Pointer<Void>,
          Pointer<Void>,
        ),
        Pointer<Void> Function(
          Pointer<Void>,
          Pointer<Pointer<Void>>,
          Pointer<Pointer<Void>>,
          int,
          Pointer<Void>,
          Pointer<Void>,
        )
      >('CFDictionaryCreate');

  late final cfRelease = _core
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('CFRelease');

  late final secItemAdd = _security
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Pointer<Void>>),
        int Function(Pointer<Void>, Pointer<Pointer<Void>>)
      >('SecItemAdd');

  late final secItemUpdate = _security
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Void>),
        int Function(Pointer<Void>, Pointer<Void>)
      >('SecItemUpdate');

  late final secItemCopyMatching = _security
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Pointer<Void>>),
        int Function(Pointer<Void>, Pointer<Pointer<Void>>)
      >('SecItemCopyMatching');

  late final secItemDelete = _security
      .lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('SecItemDelete');

  /// The callback structures are data symbols; their address is the value.
  late final Pointer<Void> keyCallBacks = _core.lookup<Void>(
    'kCFTypeDictionaryKeyCallBacks',
  );
  late final Pointer<Void> valueCallBacks = _core.lookup<Void>(
    'kCFTypeDictionaryValueCallBacks',
  );

  /// A constant that is a pointer to a CoreFoundation object.
  Pointer<Void> _constant(DynamicLibrary library, String name) =>
      library.lookup<Pointer<Void>>(name).value;

  late final kCFBooleanTrue = _constant(_core, 'kCFBooleanTrue');
  late final kSecClass = _constant(_security, 'kSecClass');
  late final kSecClassGenericPassword = _constant(
    _security,
    'kSecClassGenericPassword',
  );
  late final kSecAttrService = _constant(_security, 'kSecAttrService');
  late final kSecAttrAccount = _constant(_security, 'kSecAttrAccount');
  late final kSecAttrLabel = _constant(_security, 'kSecAttrLabel');
  late final kSecValueData = _constant(_security, 'kSecValueData');
  late final kSecReturnData = _constant(_security, 'kSecReturnData');
  late final kSecMatchLimit = _constant(_security, 'kSecMatchLimit');
  late final kSecMatchLimitOne = _constant(_security, 'kSecMatchLimitOne');
}
