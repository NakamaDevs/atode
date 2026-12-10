import 'dart:convert';
import 'dart:typed_data';

import 'package:atode_server/src/passkeys/webauthn.dart';
import 'package:cbor/cbor.dart';
import 'package:test/test.dart';

import 'test_tools/soft_authenticator.dart';

const _challenge = 'Y2hhbGxlbmdlLWNoYWxsZW5nZS1jaGFsbGVuZ2UtMTIzNA';
final _rp = RelyingParty(id: 'atode.test', origins: ['https://atode.test']);
final _handle = List.filled(32, 7);

NewCredential _register(SoftRegistration answer, {String? challenge}) =>
    verifyRegistration(
      relyingParty: _rp,
      challenge: challenge ?? _challenge,
      clientDataJson: answer.clientDataJson,
      attestationObject: answer.attestationObject,
    );

AssertionResult _signIn(
  SoftAssertion answer,
  NewCredential stored, {
  int? signCount,
  bool? backupEligible,
}) => verifyAssertion(
  relyingParty: _rp,
  challenge: _challenge,
  clientDataJson: answer.clientDataJson,
  authenticatorData: answer.authenticatorData,
  signature: answer.signature,
  publicKey: stored.publicKey,
  signCount: signCount ?? stored.signCount,
  backupEligible: backupEligible ?? stored.backupEligible,
);

Matcher _refuses(String reason) =>
    throwsA(isA<WebAuthnRefused>().having((e) => e.reason, 'reason', reason));

void main() {
  group('GH53-AC6 registration', () {
    test('GH53-AC6: a correct ES256 answer gives the credential', () {
      final device = SoftAuthenticator();
      final answer = device.create(_challenge, userHandle: _handle);
      final stored = _register(answer);
      expect(stored.credentialId, answer.credentialId);
      expect(stored.algorithm, coseEs256);
      expect(stored.signCount, 0);
      expect(stored.backupEligible, isTrue);
      expect(stored.backupState, isTrue);
    });

    test('GH53-AC6: a correct RS256 answer gives the credential', () {
      final device = SoftAuthenticator(rsa: true, backupEligible: false);
      final stored = _register(device.create(_challenge, userHandle: _handle));
      expect(stored.algorithm, coseRs256);
      expect(stored.backupEligible, isFalse);
    });

    test('GH53-AC6: the type must be webauthn.create', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
        type: 'webauthn.get',
      );
      expect(() => _register(answer), _refuses('wrong client data type'));
    });

    test('GH53-AC6: the challenge must be the issued one', () {
      final answer = SoftAuthenticator().create(
        'another-challenge',
        userHandle: _handle,
      );
      expect(() => _register(answer), _refuses('wrong challenge'));
    });

    test('GH53-AC6: an empty expected challenge never matches', () {
      final answer = SoftAuthenticator().create('', userHandle: _handle);
      expect(
        () => _register(answer, challenge: ''),
        _refuses('wrong challenge'),
      );
    });

    test('GH53-AC6: the origin must be on the list', () {
      for (final origin in [
        'https://evil.example',
        'https://atode.test.evil.example',
        'http://atode.test',
        'https://atode.test:8443',
        'https://atode.test/',
      ]) {
        final answer = SoftAuthenticator().create(
          _challenge,
          userHandle: _handle,
          origin: origin,
        );
        expect(
          () => _register(answer),
          _refuses('origin is not allowed'),
          reason: origin,
        );
      }
    });

    test('GH53-AC6: a cross-origin call is refused', () {
      final device = SoftAuthenticator();
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, crossOrigin: true),
        ),
        _refuses('cross-origin call'),
      );
      expect(
        () => _register(
          device.create(
            _challenge,
            userHandle: _handle,
            topOrigin: 'https://evil.example',
          ),
        ),
        _refuses('cross-origin call'),
      );
    });

    test('GH53-AC6: the relying party hash must match', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
        rpId: 'evil.example',
      );
      expect(() => _register(answer), _refuses('wrong relying party hash'));
    });

    test('GH53-AC6: user presence and user verification must be set', () {
      final device = SoftAuthenticator();
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, flags: 0x44),
        ),
        _refuses('user presence flag is not set'),
      );
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, flags: 0x41),
        ),
        _refuses('user verification flag is not set'),
      );
    });

    test('GH53-AC6: backup state without backup eligibility is refused', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
        flags: 0x40 | 0x10 | 0x05,
      );
      expect(
        () => _register(answer),
        _refuses('backup state without backup eligibility'),
      );
    });

    test('GH53-AC6: the answer must hold a credential', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
        flags: 0x05,
      );
      expect(() => _register(answer), _refuses('no attested credential data'));
    });

    test('GH53-AC6: the algorithm must be ES256 or RS256', () {
      final device = SoftAuthenticator();
      // EdDSA with Ed25519: the server does not offer it.
      final okp = CborMap({
        const CborSmallInt(1): const CborSmallInt(1),
        const CborSmallInt(3): const CborSmallInt(-8),
        const CborSmallInt(-1): const CborSmallInt(6),
        const CborSmallInt(-2): CborBytes(List.filled(32, 1)),
      });
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, coseKey: okp),
        ),
        _refuses('key type is not offered'),
      );
    });

    test('GH53-AC6: the algorithm must match the key', () {
      final device = SoftAuthenticator()
        ..create(_challenge, userHandle: _handle);
      final wrong = CborMap({
        ...device.publicKeyMap(),
        const CborSmallInt(3): const CborSmallInt(-257),
      });
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, coseKey: wrong),
        ),
        _refuses('EC key is not ES256 with P-256'),
      );
    });

    test('GH53-AC6: an EC point that is not on the curve is refused', () {
      final device = SoftAuthenticator()
        ..create(_challenge, userHandle: _handle);
      final wrong = CborMap({
        ...device.publicKeyMap(),
        const CborSmallInt(-3): CborBytes(List.filled(32, 2)),
      });
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, coseKey: wrong),
        ),
        _refuses('EC point is not on P-256'),
      );
    });

    test('GH53-AC6: a short RSA key is refused', () {
      final short = CborMap({
        const CborSmallInt(1): const CborSmallInt(3),
        const CborSmallInt(3): const CborSmallInt(-257),
        const CborSmallInt(-1): CborBytes([0xc1, ...List.filled(127, 0xff)]),
        const CborSmallInt(-2): CborBytes([1, 0, 1]),
      });
      expect(
        () => _register(
          SoftAuthenticator().create(
            _challenge,
            userHandle: _handle,
            coseKey: short,
          ),
        ),
        _refuses('RSA key size is out of range'),
      );
    });

    test('GH53-AC6: the attestation format must be none', () {
      final device = SoftAuthenticator();
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, fmt: 'packed'),
        ),
        _refuses('attestation format is not none'),
      );
      expect(
        () => _register(
          device.create(
            _challenge,
            userHandle: _handle,
            attStmt: {CborString('alg'): const CborSmallInt(-7)},
          ),
        ),
        _refuses('attestation format is not none'),
      );
    });

    test('GH53-AC6: a credential ID over 1023 bytes is refused', () {
      final device = SoftAuthenticator();
      expect(
        () => _register(
          device.create(
            _challenge,
            userHandle: _handle,
            credentialId: List.filled(1024, 1),
          ),
        ),
        _refuses('credential ID length is out of range'),
      );
      expect(
        _register(
          device.create(
            _challenge,
            userHandle: _handle,
            credentialId: List.filled(1023, 1),
          ),
        ).credentialId,
        hasLength(1023),
      );
    });

    test('GH53-AC6: bytes after the CBOR item are refused', () {
      final device = SoftAuthenticator();
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, afterObject: [0]),
        ),
        _refuses('attestation object is not one CBOR item'),
      );
      expect(
        () => _register(
          device.create(_challenge, userHandle: _handle, afterKey: [0xa0]),
        ),
        _refuses('bytes follow the credential public key'),
      );
      expect(
        () => _register(
          device.create(
            _challenge,
            userHandle: _handle,
            extraMembers: {'more': const CborSmallInt(1)},
          ),
        ),
        _refuses('attestation object is not a map of three'),
      );
    });

    test('GH53-AC6: an extension map after the key passes with its flag', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
        flags: 0x80 | 0x40 | 0x05,
        afterKey: [0xa0],
      );
      expect(_register(answer).backupEligible, isFalse);
    });

    test('GH53-AC6: client data that is not JSON is refused', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
      );
      expect(
        () => verifyRegistration(
          relyingParty: _rp,
          challenge: _challenge,
          clientDataJson: [0xff, 0xfe],
          attestationObject: answer.attestationObject,
        ),
        _refuses('client data is not JSON'),
      );
      expect(
        () => clientDataChallenge(utf8.encode('[]')),
        _refuses('client data is not a JSON object'),
      );
    });

    test('GH53-AC6: garbage in place of the object is refused', () {
      final answer = SoftAuthenticator().create(
        _challenge,
        userHandle: _handle,
      );
      for (final object in [
        <int>[],
        [0xa3],
        [0x01],
        List.filled(64, 0xff),
      ]) {
        expect(
          () => verifyRegistration(
            relyingParty: _rp,
            challenge: _challenge,
            clientDataJson: answer.clientDataJson,
            attestationObject: object,
          ),
          throwsA(isA<WebAuthnRefused>()),
        );
      }
    });
  });

  group('GH53-AC7 sign-in', () {
    late SoftAuthenticator device;
    late NewCredential stored;

    setUp(() {
      device = SoftAuthenticator();
      stored = _register(device.create(_challenge, userHandle: _handle));
    });

    test('GH53-AC7: a correct ES256 answer passes', () {
      final result = _signIn(device.get(_challenge), stored);
      expect(result.signCount, 0);
      expect(result.backupState, isTrue);
    });

    test('GH53-AC7: a correct RS256 answer passes', () {
      final hello = SoftAuthenticator(rsa: true, backupEligible: false);
      final key = _register(hello.create(_challenge, userHandle: _handle));
      hello.signCount = 1;
      expect(_signIn(hello.get(_challenge), key).signCount, 1);
    });

    test('GH53-AC7: the type must be webauthn.get', () {
      expect(
        () => _signIn(device.get(_challenge, type: 'webauthn.create'), stored),
        _refuses('wrong client data type'),
      );
    });

    test('GH53-AC7: the challenge must be the issued one', () {
      expect(
        () => _signIn(device.get('another-challenge'), stored),
        _refuses('wrong challenge'),
      );
    });

    test('GH53-AC7: the origin must be on the list', () {
      expect(
        () => _signIn(
          device.get(_challenge, origin: 'https://evil.example'),
          stored,
        ),
        _refuses('origin is not allowed'),
      );
    });

    test('GH53-AC7: a cross-origin call is refused', () {
      expect(
        () => _signIn(device.get(_challenge, crossOrigin: true), stored),
        _refuses('cross-origin call'),
      );
    });

    test('GH53-AC7: the relying party hash must match', () {
      expect(
        () => _signIn(device.get(_challenge, rpId: 'evil.example'), stored),
        _refuses('wrong relying party hash'),
      );
    });

    test('GH53-AC7: user presence and user verification must be set', () {
      expect(
        () => _signIn(device.get(_challenge, flags: 0x04 | 0x18), stored),
        _refuses('user presence flag is not set'),
      );
      expect(
        () => _signIn(device.get(_challenge, flags: 0x01 | 0x18), stored),
        _refuses('user verification flag is not set'),
      );
    });

    test('GH53-AC7: backup state without backup eligibility is refused', () {
      expect(
        () => _signIn(device.get(_challenge, flags: 0x05 | 0x10), stored),
        _refuses('backup state without backup eligibility'),
      );
    });

    test('GH53-AC7: backup eligibility must be the stored value', () {
      expect(
        () => _signIn(device.get(_challenge, flags: 0x05), stored),
        _refuses('backup eligibility changed'),
      );
      expect(
        () => _signIn(device.get(_challenge), stored, backupEligible: false),
        _refuses('backup eligibility changed'),
      );
    });

    test('GH53-AC7: the signature must match the stored key', () {
      expect(
        () => _signIn(device.get(_challenge, tamper: true), stored),
        _refuses('signature does not match'),
      );
      final other = SoftAuthenticator(seed: 2)
        ..create(_challenge, userHandle: _handle);
      expect(
        () => _signIn(other.get(_challenge), stored),
        _refuses('signature does not match'),
      );
    });

    test('GH53-AC7: a signature that is not DER is refused', () {
      final answer = device.get(_challenge);
      for (final signature in [
        <int>[],
        List.filled(64, 1),
        [...answer.signature, 0],
        [0x30, 0x06, 0x02, 0x01, 0x00, 0x02, 0x01, 0x01],
      ]) {
        expect(
          () => verifyAssertion(
            relyingParty: _rp,
            challenge: _challenge,
            clientDataJson: answer.clientDataJson,
            authenticatorData: answer.authenticatorData,
            signature: signature,
            publicKey: stored.publicKey,
            signCount: 0,
            backupEligible: true,
          ),
          _refuses('signature does not match'),
        );
      }
    });

    test('GH53-AC7: bytes after the authenticator data are refused', () {
      expect(
        () => _signIn(device.get(_challenge, afterAuthData: [0xa0]), stored),
        _refuses('bytes follow the authenticator data'),
      );
      expect(
        () => _signIn(
          device.get(_challenge, flags: 0x40 | 0x1d, afterAuthData: [0xa0]),
          stored,
        ),
        _refuses('a sign-in has attested credential data'),
      );
    });

    test('GH53-AC7: a stored key that is not a key is refused', () {
      final answer = device.get(_challenge);
      expect(
        () => verifyAssertion(
          relyingParty: _rp,
          challenge: _challenge,
          clientDataJson: answer.clientDataJson,
          authenticatorData: answer.authenticatorData,
          signature: answer.signature,
          publicKey: Uint8List(3),
          signCount: 0,
          backupEligible: true,
        ),
        _refuses('the stored key is not usable'),
      );
    });
  });

  group('GH53-AC8 counter', () {
    late SoftAuthenticator device;
    late NewCredential stored;

    setUp(() {
      device = SoftAuthenticator(backupEligible: false);
      stored = _register(device.create(_challenge, userHandle: _handle));
    });

    test('GH53-AC8: both counters at 0 pass', () {
      expect(_signIn(device.get(_challenge), stored).signCount, 0);
    });

    test('GH53-AC8: a higher counter passes and is returned', () {
      device.signCount = 6;
      expect(
        _signIn(device.get(_challenge), stored, signCount: 5).signCount,
        6,
      );
    });

    test('GH53-AC8: a counter that is not higher is refused', () {
      device.signCount = 5;
      expect(
        () => _signIn(device.get(_challenge), stored, signCount: 5),
        _refuses('signature counter did not grow'),
      );
      device.signCount = 0;
      expect(
        () => _signIn(device.get(_challenge), stored, signCount: 5),
        _refuses('signature counter did not grow'),
      );
    });
  });

  test('base64url text decodes with and without padding', () {
    expect(base64UrlBytes('AQID'), [1, 2, 3]);
    expect(base64UrlBytes('AQI'), [1, 2]);
    expect(base64UrlBytes('AQI='), [1, 2]);
    expect(base64UrlBytes('AQ+/'), isNull);
    expect(base64UrlBytes('A'), isNull);
    expect(base64UrlNoPad([1, 2]), 'AQI');
  });
}
