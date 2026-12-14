import 'dart:convert';
import 'dart:typed_data';

import 'package:cbor/cbor.dart';
import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// The server side of WebAuthn Level 3 for passkeys (GH-53): the checks of
/// section 7.1 (registration) and section 7.2 (sign-in) that apply with
/// `none` attestation.
///
/// The code has no state and reads no clock. The caller makes the
/// challenge, uses it one time, and stores the credential.
///
/// https://www.w3.org/TR/webauthn-3/#sctn-rp-operations

/// The COSE algorithm of ECDSA with P-256 and SHA-256.
const coseEs256 = -7;

/// The COSE algorithm of RSASSA-PKCS1-v1_5 with SHA-256.
const coseRs256 = -257;

/// The algorithms that the server offers and accepts, in the order of
/// `pubKeyCredParams`.
const passkeyAlgorithms = [coseEs256, coseRs256];

/// The longest credential ID that section 7.1 allows.
const maxCredentialIdLength = 1023;

/// The smallest RSA modulus that the server accepts, in bits.
const minRsaBits = 2048;

/// An answer of an authenticator that the server refuses.
///
/// [reason] is a fixed text from this file. It never holds a value from
/// the request, so it is safe to log.
final class WebAuthnRefused implements Exception {
  const WebAuthnRefused(this.reason);

  final String reason;

  @override
  String toString() => 'WebAuthnRefused: $reason';
}

/// Who the server is in a ceremony: the relying party ID and the origins
/// that may call it (section 13.4.9).
final class RelyingParty {
  RelyingParty({required this.id, required Iterable<String> origins})
    : origins = Set.unmodifiable(origins);

  /// The relying party ID, such as `atode.nakamadevs.com`.
  final String id;

  /// The exact origins of `clientDataJSON` that the server accepts.
  final Set<String> origins;
}

/// A credential after a registration that passed every check.
final class NewCredential {
  const NewCredential({
    required this.credentialId,
    required this.publicKey,
    required this.algorithm,
    required this.signCount,
    required this.backupEligible,
    required this.backupState,
  });

  final Uint8List credentialId;

  /// The COSE key, encoded again from the fields that the server read.
  final Uint8List publicKey;

  /// [coseEs256] or [coseRs256].
  final int algorithm;
  final int signCount;

  /// The BE flag: the passkey can be synced. It never changes.
  final bool backupEligible;

  /// The BS flag: the passkey is synced now.
  final bool backupState;
}

/// What a sign-in that passed every check changes in the stored credential.
typedef AssertionResult = ({int signCount, bool backupState});

/// Returns the `challenge` member of [clientDataJson], so the caller can
/// find the challenge that it issued.
///
/// Throws [WebAuthnRefused] when [clientDataJson] is not a JSON object with
/// a `challenge` string.
String clientDataChallenge(List<int> clientDataJson) {
  final challenge = _clientData(clientDataJson)['challenge'];
  if (challenge is! String || challenge.isEmpty) {
    throw const WebAuthnRefused('client data has no challenge');
  }
  return challenge;
}

/// Returns the `origin` of [clientDataJson], or null when it has none.
///
/// Throws [WebAuthnRefused] when [clientDataJson] is not a JSON object.
String? clientDataOrigin(List<int> clientDataJson) {
  final origin = _clientData(clientDataJson)['origin'];
  return origin is String ? origin : null;
}

/// Checks the answer of `navigator.credentials.create()` (section 7.1).
///
/// [challenge] is the base64url text of the challenge that the server
/// issued for this registration. The caller must also refuse a credential
/// ID that it has already.
///
/// Throws [WebAuthnRefused] at the first check that fails.
NewCredential verifyRegistration({
  required RelyingParty relyingParty,
  required String challenge,
  required List<int> clientDataJson,
  required List<int> attestationObject,
}) {
  _checkClientData(
    clientDataJson,
    type: 'webauthn.create',
    challenge: challenge,
    relyingParty: relyingParty,
  );

  final CborValue decoded;
  try {
    // One item only: the decoder refuses bytes after it.
    decoded = cbor.decode(attestationObject);
  } on Object {
    throw const WebAuthnRefused('attestation object is not one CBOR item');
  }
  if (decoded is! CborMap || decoded.length != 3) {
    throw const WebAuthnRefused('attestation object is not a map of three');
  }
  final fmt = decoded[CborString('fmt')];
  final attStmt = decoded[CborString('attStmt')];
  final authDataValue = decoded[CborString('authData')];
  if (fmt is! CborString ||
      attStmt is! CborMap ||
      authDataValue is! CborBytes) {
    throw const WebAuthnRefused('attestation object has a wrong member');
  }
  if (fmt.toString() != 'none' || attStmt.isNotEmpty) {
    throw const WebAuthnRefused('attestation format is not none');
  }

  final authData = Uint8List.fromList(authDataValue.bytes);
  final flags = _checkAuthData(authData, relyingParty);
  if (!flags.attested) {
    throw const WebAuthnRefused('no attested credential data');
  }
  // rpIdHash 32, flags 1, signCount 4, aaguid 16, credential ID length 2.
  if (authData.length < 55) {
    throw const WebAuthnRefused('attested credential data is too short');
  }
  final idLength = (authData[53] << 8) | authData[54];
  if (idLength == 0 || idLength > maxCredentialIdLength) {
    throw const WebAuthnRefused('credential ID length is out of range');
  }
  if (authData.length < 55 + idLength + 1) {
    throw const WebAuthnRefused('attested credential data is too short');
  }
  final credentialId = Uint8List.sublistView(authData, 55, 55 + idLength);
  final key = _readKeyItem(
    Uint8List.sublistView(authData, 55 + idLength),
    extensions: flags.extensions,
  );

  return NewCredential(
    credentialId: Uint8List.fromList(credentialId),
    publicKey: key.encode(),
    algorithm: key.algorithm,
    signCount: _signCount(authData),
    backupEligible: flags.backupEligible,
    backupState: flags.backupState,
  );
}

/// Checks the answer of `navigator.credentials.get()` (section 7.2).
///
/// [challenge] is the base64url text of the challenge that the server
/// issued for this sign-in. [publicKey], [signCount], and [backupEligible]
/// come from the stored credential. The caller must find that credential
/// by its ID, and must check the user handle.
///
/// Throws [WebAuthnRefused] at the first check that fails.
AssertionResult verifyAssertion({
  required RelyingParty relyingParty,
  required String challenge,
  required List<int> clientDataJson,
  required List<int> authenticatorData,
  required List<int> signature,
  required List<int> publicKey,
  required int signCount,
  required bool backupEligible,
}) {
  _checkClientData(
    clientDataJson,
    type: 'webauthn.get',
    challenge: challenge,
    relyingParty: relyingParty,
  );
  final authData = Uint8List.fromList(authenticatorData);
  final flags = _checkAuthData(authData, relyingParty);
  if (flags.attested) {
    throw const WebAuthnRefused('a sign-in has attested credential data');
  }
  if (!flags.extensions && authData.length != 37) {
    throw const WebAuthnRefused('bytes follow the authenticator data');
  }
  if (flags.backupEligible != backupEligible) {
    throw const WebAuthnRefused('backup eligibility changed');
  }

  final _CoseKey key;
  try {
    key = _readKeyItem(Uint8List.fromList(publicKey), extensions: false);
  } on WebAuthnRefused {
    throw const WebAuthnRefused('the stored key is not usable');
  }
  final signed = Uint8List.fromList([
    ...authData,
    ...sha256.convert(clientDataJson).bytes,
  ]);
  if (!key.verify(signed, Uint8List.fromList(signature))) {
    throw const WebAuthnRefused('signature does not match');
  }

  // After the signature, so only the real authenticator moves the counter.
  final count = _signCount(authData);
  if ((count != 0 || signCount != 0) && count <= signCount) {
    throw const WebAuthnRefused('signature counter did not grow');
  }
  return (signCount: count, backupState: flags.backupState);
}

Map<String, Object?> _clientData(List<int> clientDataJson) {
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(clientDataJson));
  } on FormatException {
    throw const WebAuthnRefused('client data is not JSON');
  }
  if (json is! Map<String, Object?>) {
    throw const WebAuthnRefused('client data is not a JSON object');
  }
  return json;
}

void _checkClientData(
  List<int> clientDataJson, {
  required String type,
  required String challenge,
  required RelyingParty relyingParty,
}) {
  final data = _clientData(clientDataJson);
  if (data['type'] != type) {
    throw const WebAuthnRefused('wrong client data type');
  }
  final sent = data['challenge'];
  if (sent is! String || challenge.isEmpty || !_sameText(sent, challenge)) {
    throw const WebAuthnRefused('wrong challenge');
  }
  final origin = data['origin'];
  if (origin is! String || !relyingParty.origins.contains(origin)) {
    throw const WebAuthnRefused('origin is not allowed');
  }
  // The server never expects a call from inside a frame of another site.
  final crossOrigin = data['crossOrigin'];
  if (crossOrigin != null && crossOrigin != false) {
    throw const WebAuthnRefused('cross-origin call');
  }
  if (data.containsKey('topOrigin')) {
    throw const WebAuthnRefused('cross-origin call');
  }
}

typedef _Flags = ({
  bool attested,
  bool extensions,
  bool backupEligible,
  bool backupState,
});

/// The checks of the authenticator data that registration and sign-in
/// share: the length, the relying party hash, and the flags.
_Flags _checkAuthData(Uint8List authData, RelyingParty relyingParty) {
  if (authData.length < 37) {
    throw const WebAuthnRefused('authenticator data is too short');
  }
  final expected = sha256.convert(utf8.encode(relyingParty.id)).bytes;
  var difference = 0;
  for (var i = 0; i < 32; i++) {
    difference |= authData[i] ^ expected[i];
  }
  if (difference != 0) {
    throw const WebAuthnRefused('wrong relying party hash');
  }
  final flags = authData[32];
  if (flags & 0x01 == 0) {
    throw const WebAuthnRefused('user presence flag is not set');
  }
  if (flags & 0x04 == 0) {
    throw const WebAuthnRefused('user verification flag is not set');
  }
  final backupEligible = flags & 0x08 != 0;
  final backupState = flags & 0x10 != 0;
  if (backupState && !backupEligible) {
    throw const WebAuthnRefused('backup state without backup eligibility');
  }
  return (
    attested: flags & 0x40 != 0,
    extensions: flags & 0x80 != 0,
    backupEligible: backupEligible,
    backupState: backupState,
  );
}

int _signCount(Uint8List authData) =>
    ByteData.sublistView(authData, 33, 37).getUint32(0);

/// Reads the COSE key at the start of [bytes]. With [extensions], one more
/// CBOR map follows it. Any other byte after the key is refused.
_CoseKey _readKeyItem(Uint8List bytes, {required bool extensions}) {
  final items = <CborValue>[];
  try {
    cbor.decoder.startChunkedConversion(_Collect(items))
      ..add(bytes)
      ..close();
  } on Object {
    throw const WebAuthnRefused('credential public key is not CBOR');
  }
  if (items.length != (extensions ? 2 : 1)) {
    throw const WebAuthnRefused('bytes follow the credential public key');
  }
  if (extensions && items[1] is! CborMap) {
    throw const WebAuthnRefused('extensions are not a map');
  }
  final key = items[0];
  if (key is! CborMap) {
    throw const WebAuthnRefused('credential public key is not a map');
  }
  return _CoseKey.read(key);
}

final class _Collect implements Sink<CborValue> {
  _Collect(this._items);

  final List<CborValue> _items;

  @override
  void add(CborValue data) => _items.add(data);

  @override
  void close() {}
}

/// A COSE public key that the server can use: EC2 with P-256 for ES256, or
/// RSA for RS256. Every other key is refused.
sealed class _CoseKey {
  const _CoseKey();

  factory _CoseKey.read(CborMap map) {
    int? integer(int label) {
      final value = map[CborSmallInt(label)];
      return value is CborSmallInt ? value.value : null;
    }

    Uint8List? bytes(int label) {
      final value = map[CborSmallInt(label)];
      // A CborBigInt is a tagged byte string: not a plain one.
      if (value is! CborBytes || value is CborBigInt) return null;
      return Uint8List.fromList(value.bytes);
    }

    final type = integer(1);
    final algorithm = integer(3);
    if (type == 2) {
      final x = bytes(-2);
      final y = bytes(-3);
      if (algorithm != coseEs256 || integer(-1) != 1 || map.length != 5) {
        throw const WebAuthnRefused('EC key is not ES256 with P-256');
      }
      if (x == null || y == null || x.length != 32 || y.length != 32) {
        throw const WebAuthnRefused('EC key has wrong coordinates');
      }
      return _EcKey(x, y);
    }
    if (type == 3) {
      final n = bytes(-1);
      final e = bytes(-2);
      if (algorithm != coseRs256 || map.length != 4) {
        throw const WebAuthnRefused('RSA key is not RS256');
      }
      if (n == null || e == null || e.isEmpty || e.length > 4) {
        throw const WebAuthnRefused('RSA key has wrong numbers');
      }
      return _RsaKey(n, e);
    }
    throw const WebAuthnRefused('key type is not offered');
  }

  int get algorithm;

  /// The COSE key as CBOR, with only the fields that the server read.
  Uint8List encode();

  /// Whether [signature] is this key's signature over [message].
  bool verify(Uint8List message, Uint8List signature);
}

final class _EcKey extends _CoseKey {
  _EcKey(this._x, this._y) {
    final x = _unsigned(_x);
    final y = _unsigned(_y);
    // The point must be on the curve: y^2 = x^3 + ax + b (mod p).
    if (x >= _p ||
        y >= _p ||
        (y * y - (x * x * x + _a * x + _b)) % _p != _zero) {
      throw const WebAuthnRefused('EC point is not on P-256');
    }
  }

  final Uint8List _x;
  final Uint8List _y;

  static final _zero = BigInt.zero;
  static final _p = BigInt.parse(
    'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
    radix: 16,
  );
  static final _a = _p - BigInt.from(3);
  static final _b = BigInt.parse(
    '5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b',
    radix: 16,
  );

  @override
  int get algorithm => coseEs256;

  @override
  Uint8List encode() => Uint8List.fromList(
    cbor.encode(
      CborMap({
        const CborSmallInt(1): const CborSmallInt(2),
        const CborSmallInt(3): const CborSmallInt(coseEs256),
        const CborSmallInt(-1): const CborSmallInt(1),
        const CborSmallInt(-2): CborBytes(_x),
        const CborSmallInt(-3): CborBytes(_y),
      }),
    ),
  );

  @override
  bool verify(Uint8List message, Uint8List signature) {
    final rs = _derSignature(signature);
    if (rs == null) return false;
    final domain = ECCurve_secp256r1();
    final point = domain.curve.createPoint(_unsigned(_x), _unsigned(_y));
    final signer = ECDSASigner(
      SHA256Digest(),
    )..init(false, PublicKeyParameter<ECPublicKey>(ECPublicKey(point, domain)));
    try {
      return signer.verifySignature(message, ECSignature(rs.r, rs.s));
    } on Object {
      return false;
    }
  }
}

final class _RsaKey extends _CoseKey {
  _RsaKey(this._n, this._e) {
    final n = _unsigned(_n);
    final e = _unsigned(_e);
    if (n.bitLength < minRsaBits || n.bitLength > 8192) {
      throw const WebAuthnRefused('RSA key size is out of range');
    }
    if (e < BigInt.from(3) || e.isEven || n.isEven) {
      throw const WebAuthnRefused('RSA key has wrong numbers');
    }
  }

  final Uint8List _n;
  final Uint8List _e;

  @override
  int get algorithm => coseRs256;

  @override
  Uint8List encode() => Uint8List.fromList(
    cbor.encode(
      CborMap({
        const CborSmallInt(1): const CborSmallInt(3),
        const CborSmallInt(3): const CborSmallInt(coseRs256),
        const CborSmallInt(-1): CborBytes(_n),
        const CborSmallInt(-2): CborBytes(_e),
      }),
    ),
  );

  @override
  bool verify(Uint8List message, Uint8List signature) {
    // The DER prefix of SHA-256 in a PKCS #1 v1.5 signature.
    final signer = RSASigner(SHA256Digest(), '0609608648016503040201')
      ..init(
        false,
        PublicKeyParameter<RSAPublicKey>(
          RSAPublicKey(_unsigned(_n), _unsigned(_e)),
        ),
      );
    try {
      return signer.verifySignature(message, RSASignature(signature));
    } on Object {
      return false;
    }
  }
}

BigInt _unsigned(List<int> bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

/// Reads an ECDSA signature in ASN.1 DER: a SEQUENCE of two INTEGERs.
/// Returns null when [der] is anything else, or has bytes after it.
({BigInt r, BigInt s})? _derSignature(Uint8List der) {
  // P-256 numbers have at most 33 bytes each, so every length is one byte.
  if (der.length < 8 || der.length > 72) return null;
  if (der[0] != 0x30 || der[1] != der.length - 2) return null;
  var offset = 2;
  BigInt? integer() {
    if (offset + 2 > der.length || der[offset] != 0x02) return null;
    final length = der[offset + 1];
    final start = offset + 2;
    if (length == 0 || length > 33 || start + length > der.length) return null;
    // Positive and in the shortest form.
    if (der[start] & 0x80 != 0) return null;
    if (length > 1 && der[start] == 0 && der[start + 1] & 0x80 == 0) {
      return null;
    }
    offset = start + length;
    return _unsigned(Uint8List.sublistView(der, start, offset));
  }

  final r = integer();
  final s = integer();
  if (r == null || s == null || offset != der.length) return null;
  if (r == BigInt.zero || s == BigInt.zero) return null;
  return (r: r, s: s);
}

/// Compares two strings in time that does not depend on where they differ.
bool _sameText(String a, String b) {
  final x = utf8.encode(a);
  final y = utf8.encode(b);
  var difference = x.length ^ y.length;
  for (var i = 0; i < y.length; i++) {
    difference |= (i < x.length ? x[i] : 0) ^ y[i];
  }
  return difference == 0;
}

/// Encodes [bytes] as base64url without padding, as WebAuthn does.
String base64UrlNoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// Decodes base64url text with or without padding. Returns null when
/// [text] is not base64url.
Uint8List? base64UrlBytes(String text) {
  if (!RegExp(r'^[A-Za-z0-9_-]*={0,2}$').hasMatch(text)) return null;
  try {
    return base64Url.decode(base64Url.normalize(text));
  } on FormatException {
    return null;
  }
}
