@TestOn('vm')
library;

import 'dart:async';

import 'package:atode_client/atode_client.dart';
import 'package:atode_web/src/account_api.dart';
import 'package:atode_web/src/account_data_api.dart';
import 'package:atode_web/src/account_data_controller.dart';
import 'package:atode_web/src/passkey_api.dart';
import 'package:test/test.dart';

const person = 'Synthetic Person';

/// The calls of the page. All data is synthetic.
class FakeApi implements AccountDataApi {
  bool signedIn = true;
  bool fresh = true;
  Object? deleteError;
  final states = <ExportStatus>[];
  ExportStatus status = ExportStatus(state: 'none');
  final calls = <String>[];

  void _check(String call) {
    calls.add(call);
    if (!signedIn) throw const SessionEnded();
  }

  @override
  Future<AccountState> account() async {
    _check('account');
    return (name: person, freshSignIn: fresh, hasGitHub: true);
  }

  @override
  Future<ExportStatus> startExport() async {
    _check('startExport');
    return status = ExportStatus(state: 'running');
  }

  @override
  Future<ExportStatus> exportStatus() async {
    _check('exportStatus');
    if (states.isNotEmpty) status = states.removeAt(0);
    return status;
  }

  @override
  Future<void> deleteAccount(String confirmation) async {
    _check('deleteAccount($confirmation)');
    if (deleteError case final error?) throw error;
    signedIn = false;
  }
}

class FakePasskeys implements PasskeyApi {
  FakePasskeys(this.api);

  final FakeApi api;
  bool cancel = false;

  @override
  bool get supported => true;

  @override
  Future<void> signIn() async {
    if (cancel) throw const PasskeyCanceled();
    api
      ..signedIn = true
      ..fresh = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeApi api;
  late FakePasskeys passkeys;
  late AccountDataController page;
  var forgotten = 0;

  setUp(() {
    api = FakeApi();
    passkeys = FakePasskeys(api);
    forgotten = 0;
    page = AccountDataController(
      api,
      passkeys,
      forget: () => forgotten++,
      pause: () => Future<void>.delayed(Duration.zero),
    );
  });

  bool deleted() => api.calls.any((call) => call.startsWith('deleteAccount'));

  group('GH105-AC3: the sign-in', () {
    test('a signed-in person sees the page, and nothing is deleted', () async {
      await page.start();
      expect(page.phase, DataPhase.signedIn);
      expect(page.name, person);
      expect(deleted(), isFalse);
    });

    test('a passkey sign-in comes back to the same page', () async {
      api.signedIn = false;
      await page.start();
      expect(page.phase, DataPhase.signedOut);
      await page.signInWithPasskey();
      expect(page.phase, DataPhase.signedIn);
      expect(page.freshSignIn, isTrue);
    });

    test('a closed passkey prompt changes nothing', () async {
      api.signedIn = false;
      passkeys.cancel = true;
      await page.start();
      await page.signInWithPasskey();
      expect(page.phase, DataPhase.signedOut);
      expect(page.notice, isNull);
    });

    test('GH105-AC5: a failed GitHub sign-in says why', () async {
      api.signedIn = false;
      await page.start(signin: 'not-invited');
      expect(page.phase, DataPhase.signedOut);
      expect(page.notice, contains('not invited'));
    });

    test('a failed second sign-in says why to a signed-in person', () async {
      api.fresh = false;
      await page.start(signin: 'failed');
      expect(page.phase, DataPhase.signedIn);
      expect(page.notice, contains('failed'));
    });
  });

  group('the deletion', () {
    test('GH105-AC7: a wrong name calls nothing', () async {
      await page.start();
      for (final typed in ['', 'Synthetic', 'synthetic person']) {
        await page.deleteAccount(typed);
        expect(page.notice, contains(person), reason: typed);
      }
      expect(deleted(), isFalse);
      expect(page.phase, DataPhase.signedIn);
    });

    test('the right name deletes and forgets the account', () async {
      await page.start();
      await page.deleteAccount(' $person ');
      expect(api.calls.last, 'deleteAccount($person)');
      expect(page.phase, DataPhase.deleted);
      expect(page.name, isEmpty);
      expect(forgotten, 1);
    });

    test('GH105-AC6: an old session asks for a new sign-in', () async {
      await page.start();
      api.deleteError = const SignInAgain();
      await page.deleteAccount(person);
      expect(page.phase, DataPhase.signedIn);
      expect(page.freshSignIn, isFalse);
      expect(page.notice, contains('Sign in again'));
      expect(forgotten, 0);

      api.deleteError = null;
      await page.signInWithPasskey();
      expect(page.freshSignIn, isTrue);
      await page.deleteAccount(person);
      expect(page.phase, DataPhase.deleted);
    });

    test('a refusal shows the message of the server', () async {
      await page.start();
      api.deleteError = const ApiRefused('It holds the server token.');
      await page.deleteAccount(person);
      expect(page.phase, DataPhase.signedIn);
      expect(page.notice, 'It holds the server token.');
    });

    test('an ended session or a lost answer claims no deletion', () async {
      await page.start();
      api.deleteError = StateError('no answer');
      await page.deleteAccount(person);
      expect(page.phase, DataPhase.signedIn);
      expect(page.notice, contains('did not answer'));
      api.deleteError = const SessionEnded();
      await page.deleteAccount(person);
      expect(page.phase, DataPhase.signedOut);
      // Clear the private navigation cache even if deletion did not run.
      expect(forgotten, 1);
    });
  });

  group('the backup', () {
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(done(), isTrue);
    }

    test('it waits for the file, with an old session too', () async {
      api.fresh = false;
      await page.start();
      api.states.addAll([
        ExportStatus(state: 'running', links: 500),
        ExportStatus(state: 'ready', links: 700, bytes: 1234567),
      ]);
      final seen = <int>[];
      page.onChange = () => seen.add(page.export.links);
      await page.makeBackup();
      await until(() => page.export.state == 'ready');
      expect(seen, contains(500));
      expect(page.export.bytes, 1234567);
    });

    test('a reload goes on with a running backup', () async {
      api.states.addAll([
        ExportStatus(state: 'running'),
        ExportStatus(state: 'running'),
        ExportStatus(state: 'failed'),
      ]);
      await page.start();
      await until(() => page.export.state == 'failed');
    });

    test('a session that ends stops the questions', () async {
      await page.start();
      await page.makeBackup();
      api.signedIn = false;
      await until(() => page.phase == DataPhase.signedOut);
      final count = api.calls.length;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(api.calls, hasLength(count));
    });
  });

  test('sizes are for a person', () {
    expect(sizeText(12), '12 bytes');
    expect(sizeText(1500), '1.5 kB');
    expect(sizeText(12345678), '12.3 MB');
  });
}
