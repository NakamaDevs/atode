import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// A software passkey authenticator for the tests (GH-53).
///
/// It makes real keys and real signatures, so the server code checks what
/// a browser would send. Each field of a ceremony can be changed, to make
/// the answers that the server must refuse.
final class SoftAuthenticator {
  SoftAuthenticator({
    this.rpId = 'atode.test',
    this.origin = 'https://atode.test',
    this.rsa = false,
    this.backupEligible = true,
    this.backupState = true,
    int seed = 1,
  }) : _random = _seeded(seed);

  final String rpId;
  final String origin;

  /// Makes RS256 keys, as Windows Hello does, and not ES256 keys.
  final bool rsa;
  final bool backupEligible;
  bool backupState;

  final SecureRandom _random;

  /// The counter of the next answer. Synced passkeys send 0.
  int signCount = 0;

  late Uint8List credentialId;
  late Uint8List userHandle;
  ECPrivateKey? _ecPrivate;
  ECPublicKey? _ecPublic;
  RSAPrivateKey? _rsaPrivate;
  RSAPublicKey? _rsaPublic;

  /// Answers `navigator.credentials.create()` for [challenge], the
  /// base64url text from the server's options.
  ///
  /// [flags] replaces the flags byte. [coseKey] replaces the key map.
  SoftRegistration create(
    String challenge, {
    required List<int> userHandle,
    String type = 'webauthn.create',
    String? origin,
    Object? crossOrigin = false,
    String? topOrigin,
    String? rpId,
    int? flags,
    String fmt = 'none',
    Map<CborValue, CborValue>? attStmt,
    List<int>? credentialId,
    CborValue? coseKey,
    List<int> afterKey = const [],
    List<int> afterObject = const [],
    Map<String, CborValue> extraMembers = const {},
  }) {
    this.userHandle = Uint8List.fromList(userHandle);
    this.credentialId = Uint8List.fromList(
      credentialId ?? _random.nextBytes(32),
    );
    _makeKey();
    final clientData = _clientData(
      type,
      challenge,
      origin ?? this.origin,
      crossOrigin,
      topOrigin,
    );
    final authData = BytesBuilder()
      ..add(sha256.convert(utf8.encode(rpId ?? this.rpId)).bytes)
      ..addByte(flags ?? _flags(attested: true))
      ..add(_uint32(signCount))
      ..add(Uint8List(16))
      ..add([this.credentialId.length >> 8, this.credentialId.length & 0xff])
      ..add(this.credentialId)
      ..add(cbor.encode(coseKey ?? CborMap(publicKeyMap())))
      ..add(afterKey);
    final object = cbor.encode(
      CborMap({
        CborString('fmt'): CborString(fmt),
        CborString('attStmt'): CborMap(attStmt ?? {}),
        CborString('authData'): CborBytes(authData.toBytes()),
        for (final entry in extraMembers.entries)
          CborString(entry.key): entry.value,
      }),
    );
    return (
      credentialId: this.credentialId,
      clientDataJson: clientData,
      attestationObject: Uint8List.fromList([...object, ...afterObject]),
    );
  }

  /// Answers `navigator.credentials.get()` for [challenge].
  ///
  /// [tamper] changes the signed bytes after the signature was made.
  SoftAssertion get(
    String challenge, {
    String type = 'webauthn.get',
    String? origin,
    Object? crossOrigin = false,
    String? rpId,
    int? flags,
    List<int> afterAuthData = const [],
    bool tamper = false,
  }) {
    final clientData = _clientData(
      type,
      challenge,
      origin ?? this.origin,
      crossOrigin,
      null,
    );
    final authData = Uint8List.fromList([
      ...sha256.convert(utf8.encode(rpId ?? this.rpId)).bytes,
      flags ?? _flags(attested: false),
      ..._uint32(signCount),
      ...afterAuthData,
    ]);
    final signed = Uint8List.fromList([
      ...authData,
      ...sha256.convert(clientData).bytes,
    ]);
    final signature = _sign(signed);
    if (tamper) signature[signature.length - 1] ^= 0x01;
    return (
      credentialId: credentialId,
      userHandle: userHandle,
      clientDataJson: clientData,
      authenticatorData: authData,
      signature: signature,
    );
  }

  /// The COSE key of the current credential.
  Map<CborValue, CborValue> publicKeyMap() {
    if (rsa) {
      return {
        const CborSmallInt(1): const CborSmallInt(3),
        const CborSmallInt(3): const CborSmallInt(-257),
        const CborSmallInt(-1): CborBytes(_bytes(_rsaPublic!.modulus!)),
        const CborSmallInt(-2): CborBytes(_bytes(_rsaPublic!.exponent!)),
      };
    }
    return {
      const CborSmallInt(1): const CborSmallInt(2),
      const CborSmallInt(3): const CborSmallInt(-7),
      const CborSmallInt(-1): const CborSmallInt(1),
      const CborSmallInt(-2): CborBytes(
        _bytes(_ecPublic!.Q!.x!.toBigInteger()!, length: 32),
      ),
      const CborSmallInt(-3): CborBytes(
        _bytes(_ecPublic!.Q!.y!.toBigInteger()!, length: 32),
      ),
    };
  }

  void _makeKey() {
    if (rsa) {
      final generator = RSAKeyGenerator()
        ..init(
          ParametersWithRandom(
            RSAKeyGeneratorParameters(BigInt.from(65537), 2048, 16),
            _random,
          ),
        );
      final pair = generator.generateKeyPair();
      _rsaPrivate = pair.privateKey;
      _rsaPublic = pair.publicKey;
    } else {
      final generator = ECKeyGenerator()
        ..init(
          ParametersWithRandom(
            ECKeyGeneratorParameters(ECCurve_secp256r1()),
            _random,
          ),
        );
      final pair = generator.generateKeyPair();
      _ecPrivate = pair.privateKey;
      _ecPublic = pair.publicKey;
    }
  }

  Uint8List _sign(Uint8List message) {
    if (rsa) {
      final signer = RSASigner(SHA256Digest(), '0609608648016503040201')
        ..init(true, PrivateKeyParameter<RSAPrivateKey>(_rsaPrivate!));
      return Uint8List.fromList(signer.generateSignature(message).bytes);
    }
    final signer = ECDSASigner(SHA256Digest())
      ..init(
        true,
        ParametersWithRandom(
          PrivateKeyParameter<ECPrivateKey>(_ecPrivate!),
          _random,
        ),
      );
    final signature = signer.generateSignature(message) as ECSignature;
    return derSignature(signature.r, signature.s);
  }

  int _flags({required bool attested}) =>
      0x01 | // user present
      0x04 | // user verified
      (backupEligible ? 0x08 : 0) |
      (backupEligible && backupState ? 0x10 : 0) |
      (attested ? 0x40 : 0);

  Uint8List _clientData(
    String type,
    String challenge,
    String origin,
    Object? crossOrigin,
    String? topOrigin,
  ) => utf8.encode(
    jsonEncode({
      'type': type,
      'challenge': challenge,
      'origin': origin,
      'crossOrigin': ?crossOrigin,
      'topOrigin': ?topOrigin,
    }),
  );
}

typedef SoftRegistration = ({
  Uint8List credentialId,
  Uint8List clientDataJson,
  Uint8List attestationObject,
});

typedef SoftAssertion = ({
  Uint8List credentialId,
  Uint8List userHandle,
  Uint8List clientDataJson,
  Uint8List authenticatorData,
  Uint8List signature,
});

/// An ECDSA signature as ASN.1 DER.
Uint8List derSignature(BigInt r, BigInt s) {
  List<int> integer(BigInt value) {
    var bytes = _bytes(value);
    if (bytes[0] & 0x80 != 0) bytes = Uint8List.fromList([0, ...bytes]);
    return [0x02, bytes.length, ...bytes];
  }

  final body = [...integer(r), ...integer(s)];
  return Uint8List.fromList([0x30, body.length, ...body]);
}

Uint8List _bytes(BigInt value, {int? length}) {
  var hex = value.toRadixString(16);
  if (hex.length.isOdd) hex = '0$hex';
  final bytes = [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  if (length == null) return Uint8List.fromList(bytes);
  return Uint8List.fromList([
    ...List.filled(length - bytes.length, 0),
    ...bytes,
  ]);
}

List<int> _uint32(int value) => [
  (value >> 24) & 0xff,
  (value >> 16) & 0xff,
  (value >> 8) & 0xff,
  value & 0xff,
];

SecureRandom _seeded(int seed) {
  final source = Random(seed);
  return FortunaRandom()..seed(
    KeyParameter(
      Uint8List.fromList([for (var i = 0; i < 32; i++) source.nextInt(256)]),
    ),
  );
}
