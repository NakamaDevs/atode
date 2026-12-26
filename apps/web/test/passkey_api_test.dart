@TestOn('vm')
library;

import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/passkey_api.dart';
import 'package:test/test.dart';

class FakeAuthenticator implements Authenticator {
  @override
  bool supported = true;
  Object? error;
  final created = <Map<String, Object?>>[];
  final asked = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>> create(Map<String, Object?> options) async {
    created.add(options);
    if (error != null) throw error!;
    return {'clientDataJSON': 'client', 'attestationObject': 'attestation'};
  }

  @override
  Future<Map<String, Object?>> get(Map<String, Object?> options) async {
    asked.add(options);
    if (error != null) throw error!;
    return {
      'id': 'credential',
      'clientDataJSON': 'client',
      'authenticatorData': 'data',
      'signature': 'signature',
      'userHandle': 'handle',
    };
  }
}

void main() {
  late FakeAuthenticator authenticator;
  late List<(String, Map<String, Object?>)> posts;
  late Map<String, PostAnswer> answers;
  late PasskeyFlow flow;

  setUp(() {
    authenticator = FakeAuthenticator();
    posts = [];
    answers = {
      '/auth/passkey/options': (status: 200, body: {'challenge': 'c'}),
      '/auth/passkey/register': (status: 200, body: {'ok': true}),
      '/auth/passkey/sign-in': (status: 200, body: {'ok': true}),
    };
    flow = PasskeyFlow(authenticator, (path, body) async {
      posts.add((path, body));
      return answers[path]!;
    });
  });

  Matcher failed(String text) => throwsA(
    isA<PasskeyFailed>().having((e) => e.message, 'message', contains(text)),
  );

  group('GH53-AC14 sign-in', () {
    test('asks the server, the authenticator, then the server', () async {
      await flow.signIn();
      expect(posts.first.$1, '/auth/passkey/options');
      expect(posts.first.$2, {'purpose': 'sign-in'});
      expect(authenticator.asked.single, {'challenge': 'c'});
      expect(posts.last.$1, '/auth/passkey/sign-in');
      expect(posts.last.$2, {
        'id': 'credential',
        'clientDataJSON': 'client',
        'authenticatorData': 'data',
        'signature': 'signature',
        'userHandle': 'handle',
      });
    });

    test('a refused passkey has a plain message', () async {
      answers['/auth/passkey/sign-in'] = (
        status: 403,
        body: {'error': 'refused'},
      );
      await expectLater(flow.signIn(), failed('did not work'));
    });

    test('a closed prompt is not a failure of the server', () async {
      authenticator.error = const PasskeyCanceled();
      await expectLater(flow.signIn(), throwsA(isA<PasskeyCanceled>()));
      expect(posts, hasLength(1));
    });

    test('429 tells the person to wait', () async {
      answers['/auth/passkey/options'] = (status: 429, body: const {});
      await expectLater(flow.signIn(), failed('Wait'));
      expect(authenticator.asked, isEmpty);
    });

    test('a browser with no passkeys does not call the server', () async {
      authenticator.supported = false;
      await expectLater(flow.signIn(), failed('does not have passkeys'));
      expect(posts, isEmpty);
    });
  });

  group('GH53-AC11 registration', () {
    test('an invite sends the code and the name, and returns the recovery '
        'code', () async {
      answers['/auth/passkey/register'] = (
        status: 200,
        body: {'ok': true, 'recoveryCode': 'AAAAA-BBBBB-CCCCC-DDDDD'},
      );
      final code = await flow.register(invite: 'invite', displayName: 'Ada');
      expect(code, 'AAAAA-BBBBB-CCCCC-DDDDD');
      expect(posts.first.$1, '/auth/passkey/options');
      expect(posts.first.$2, {
        'purpose': 'register',
        'invite': 'invite',
        'displayName': 'Ada',
      });
      expect(posts.last.$1, '/auth/passkey/register');
      expect(posts.last.$2, {
        'clientDataJSON': 'client',
        'attestationObject': 'attestation',
      });
    });

    test('GH53-AC17 a recovery code sends the code only', () async {
      await flow.register(recoveryCode: 'AAAAA-BBBBB-CCCCC-DDDDD');
      expect(posts.first.$2, {
        'purpose': 'register',
        'recoveryCode': 'AAAAA-BBBBB-CCCCC-DDDDD',
      });
    });

    test('GH53-AC15 a signed-in person sends no grant and gets no '
        'code', () async {
      expect(await flow.register(), isNull);
      expect(posts.first.$2, {'purpose': 'register'});
    });

    test('each refusal of the server has its own message', () async {
      for (final (error, text) in [
        ('invite_invalid', 'This invite does not work'),
        ('recovery_invalid', 'This recovery code does not work'),
        ('bad_name', 'name'),
        ('too_many_passkeys', 'Delete one'),
        ('refused', 'was not saved'),
      ]) {
        answers['/auth/passkey/options'] = (
          status: 403,
          body: {'error': error},
        );
        await expectLater(flow.register(invite: 'x'), failed(text));
      }
      expect(authenticator.created, isEmpty);
    });

    test('401 is the end of the session', () async {
      answers['/auth/passkey/options'] = (
        status: 401,
        body: {'error': 'signed_out'},
      );
      await expectLater(flow.register(), throwsA(isA<SessionEnded>()));
    });
  });
}
