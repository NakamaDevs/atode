@TestOn('vm')
library;

import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/app_controller.dart';
import 'package:atode_web/src/email_api.dart';
import 'package:atode_web/src/passkey_api.dart';
import 'package:test/test.dart';

import 'passkey_controller_test.dart' show FakeAccount, FakePasskeys;

class FakeEmail implements EmailApi {
  final calls = <String>[];
  Object? error;
  EmailStatus current = (available: true, email: null, pending: null);

  T _answer<T>(String call, T Function() body) {
    calls.add(call);
    final failure = error;
    if (failure != null) {
      error = null;
      throw failure;
    }
    return body();
  }

  @override
  Future<EmailStatus> status() async => current;

  @override
  Future<void> set(String email) async => _answer('set($email)', () {
    current = (available: true, email: current.email, pending: email);
  });

  @override
  Future<void> remove() async => _answer('remove', () {
    current = (available: true, email: null, pending: null);
  });

  @override
  Future<void> verify(String code) async => _answer('verify($code)', () {});

  @override
  Future<void> recover(String email) async => _answer('recover($email)', () {});
}

void main() {
  group('ServerEmailApi', () {
    ServerEmailApi api(
      PostAnswer Function(String path, Map<String, Object?> body) answer,
    ) => ServerEmailApi((path, body) async => answer(path, body));

    test('GH55-AC6 status reads the three values', () async {
      final status = await api((path, body) {
        expect(path, '/auth/email/status');
        return (
          status: 200,
          body: {'available': true, 'email': 'a@b.test', 'pending': null},
        );
      }).status();
      expect(status, (available: true, email: 'a@b.test', pending: null));
    });

    test('each call posts to its route', () async {
      final seen = <String>[];
      final email = api((path, body) {
        seen.add('$path $body');
        return (status: 200, body: {'ok': true});
      });
      await email.set('a@b.test');
      await email.remove();
      await email.verify('CODE');
      await email.recover('a@b.test');
      expect(seen, [
        '/auth/email/set {email: a@b.test}',
        '/auth/email/remove {}',
        '/auth/email/verify {code: CODE}',
        '/auth/email/recover {email: a@b.test}',
      ]);
    });

    test('a refusal becomes a text for the person', () async {
      Future<void> refused(int status, String error, Object message) =>
          expectLater(
            api((path, body) => (status: status, body: {'error': error}))
                .set('x'),
            throwsA(
              isA<ApiRefused>().having((e) => e.message, 'message', message),
            ),
          );
      await refused(400, 'bad_email', 'Enter one email address.');
      await refused(
        429,
        'too_many_emails',
        'Too many tries. Wait an hour, then try again.',
      );
      await refused(503, 'email_off', 'This server sends no email.');
      await refused(403, 'email_invalid', contains('does not work'));
      await expectLater(
        api((path, body) => (status: 401, body: {})).status(),
        throwsA(isA<SessionEnded>()),
      );
    });
  });

  group('AppController', () {
    late FakeAccount account;
    late FakePasskeys passkeys;
    late FakeEmail email;
    late List<String> went;
    late AppController app;

    setUp(() {
      account = FakeAccount();
      passkeys = FakePasskeys(account);
      email = FakeEmail();
      went = [];
      app = AppController(
        account,
        passkeys: passkeys,
        email: email,
        go: went.add,
      );
    });

    test('GH55-AC17 the account page loads the address', () async {
      account.signedIn = true;
      email.current = (available: true, email: 'a@b.test', pending: 'c@d.test');
      await app.start(fragment: '#settings');
      expect(app.emailAvailable, isTrue);
      expect(app.email, 'a@b.test');
      expect(app.pendingEmail, 'c@d.test');
    });

    test('GH55-AC17 save and remove', () async {
      account.signedIn = true;
      await app.start(fragment: '#settings');
      await app.saveEmail('  ');
      expect(app.notice, 'Enter your email address.');
      expect(email.calls, isEmpty);

      await app.saveEmail(' a@b.test ');
      expect(email.calls, ['set(a@b.test)']);
      expect(app.pendingEmail, 'a@b.test');
      expect(app.notice, contains('Open the link'));

      await app.removeEmail();
      expect(email.calls.last, 'remove');
      expect(app.pendingEmail, isNull);

      email.error = const ApiRefused('Enter one email address.');
      await app.saveEmail('bad');
      expect(app.notice, 'Enter one email address.');
    });

    test('GH55-AC18 the same text for every address', () async {
      await app.start(path: '/recover');
      expect(app.phase, Phase.recover);
      expect(app.recoverySent, isFalse);
      await app.sendRecoveryLink(' a@b.test ');
      expect(email.calls, ['recover(a@b.test)']);
      expect(app.recoverySent, isTrue);
      expect(app.notice, isNull);
    });

    test('GH55-AC18 too many tries', () async {
      await app.start(path: '/recover');
      email.error = const ApiRefused(
        'Too many tries. Wait an hour, then try again.',
      );
      await app.sendRecoveryLink('a@b.test');
      expect(app.recoverySent, isFalse);
      expect(app.notice, 'Too many tries. Wait an hour, then try again.');
    });

    test('GH55-AC19 the check link, signed in', () async {
      account.signedIn = true;
      await app.start(path: '/verify-email', fragment: '#CODE');
      expect(email.calls, ['verify(CODE)']);
      expect(went, ['/verify-email', '/']);
      expect(app.phase, Phase.signedIn);
      expect(app.notice, 'Your recovery email is set.');
    });

    test('GH55-AC19 the check link, signed out, and a bad code', () async {
      email.error = const ApiRefused(
        'This link does not work. Set the address again on the account page.',
      );
      await app.start(path: '/verify-email', fragment: '#CODE');
      expect(app.phase, Phase.signedOut);
      expect(app.notice, contains('does not work'));

      await app.start(path: '/verify-email');
      expect(app.notice, contains('does not work'));

      email.error = const SessionEnded();
      await app.start(path: '/verify-email', fragment: '#CODE');
      expect(app.phase, Phase.signedOut);
      expect(app.notice, 'Sign in, then open the link in the message again.');
    });

    test('GH55-AC19 the recovery link makes a passkey', () async {
      await app.start(path: '/recover-email', fragment: '#CODE');
      expect(app.phase, Phase.recoverEmail);
      expect(went, ['/recover-email']);
      await app.recoverByEmail();
      expect(passkeys.calls, [
        'register(invite: CODE, name: null, code: null)',
      ]);
      expect(went.last, '/#settings');
      expect(app.phase, Phase.signedIn);
      expect(app.notice, contains('remove each passkey and device'));
      expect(app.passkeys, hasLength(1));
      // The link gives no new recovery code.
      expect(app.shownRecoveryCode, isNull);
    });

    test('GH55-AC19 a used recovery link', () async {
      await app.start(path: '/recover-email', fragment: '#CODE');
      passkeys.error = const PasskeyFailed('This invite does not work.');
      await app.recoverByEmail();
      expect(app.phase, Phase.recoverEmail);
      expect(app.notice, 'This link does not work. Ask for a new one.');

      await app.start(path: '/recover-email');
      expect(app.phase, Phase.signedOut);
      expect(app.notice, 'This link does not work. Ask for a new one.');
    });
  });
}
