@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:atode_server/server.dart';
import 'package:atode_server/src/accounts/cleanup.dart';
import 'package:atode_server/src/accounts/web_sessions.dart';
import 'package:atode_server/src/auth/github_sign_in.dart' show sessionCookie;
import 'package:atode_server/src/auth/token.dart';
import 'package:atode_server/src/email/account_email.dart';
import 'package:atode_server/src/email/email_routes.dart';
import 'package:atode_server/src/email/email_sender.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/passkeys/passkeys.dart';
import 'package:atode_server/src/passkeys/webauthn.dart';
import 'package:serverpod/serverpod.dart' show Serverpod, Session, UuidValue;
import 'package:test/test.dart';

import '../test_tools/soft_authenticator.dart';
import 'test_tools/reset.dart';
import 'test_tools/server_address.dart';

typedef Reply = ({int status, List<Cookie> cookies, String body});

/// A sender that keeps each message and sends nothing.
final class RecordingSender implements EmailSender {
  final messages = <EmailMessage>[];
  Object? failure;

  @override
  Future<void> send(EmailMessage message) async {
    final failure = this.failure;
    if (failure != null) throw failure;
    messages.add(message);
  }
}

const ada = 'ada@example.test';

void main() {
  late Serverpod pod;
  late HttpClient http;
  late Uri server;
  final sender = RecordingSender();
  final warnings = <String>[];

  setUpAll(() async {
    pod = await startServer(
      ['--mode', 'test', '--apply-migrations'],
      environment: {
        ...Platform.environment,
        'ATODE_RATE_AUTH_FAILURES': '1000/600',
        'ATODE_EMAIL_DAILY_MAX': '8',
      },
      emailSender: sender,
      signInWarning: warnings.add,
    );
    server = serverUri(pod, '');
    http = HttpClient();
  });

  tearDownAll(() async {
    http.close(force: true);
    await resetAccounts(pod);
    await pod.shutdown(exitProcess: false);
  });

  setUp(() async {
    await emailWorkDone();
    await resetAccounts(pod);
    resetEmailLimits();
    sender
      ..messages.clear()
      ..failure = null;
    warnings.clear();
  });

  String origin() => 'http://localhost:${pod.server.port}';

  Future<T> withSession<T>(Future<T> Function(Session s) body) async {
    final session = await pod.createSession();
    try {
      return await body(session);
    } finally {
      await session.close();
    }
  }

  Future<Reply> post(
    String path,
    Map<String, Object?> json, {
    List<Cookie> cookies = const [],
    String? from,
  }) async {
    final request = await http.postUrl(server.resolve(path));
    request.cookies.addAll([for (final c in cookies) Cookie(c.name, c.value)]);
    request.headers.set('origin', from ?? origin());
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(jsonEncode(json)));
    final response = await request.close();
    return (
      status: response.statusCode,
      cookies: response.cookies,
      body: await utf8.decoder.bind(response).join(),
    );
  }

  Map<String, Object?> jsonOf(Reply reply) =>
      jsonDecode(reply.body) as Map<String, Object?>;

  Future<Reply> register(SoftAuthenticator key, String invite) async {
    final options = await post('/auth/passkey/options', {
      'purpose': 'register',
      'invite': invite,
      'displayName': 'Ada',
    });
    if (options.status != HttpStatus.ok) return options;
    final json = jsonOf(options);
    final user = json['user']! as Map<String, Object?>;
    final made = key.create(
      json['challenge']! as String,
      userHandle: base64UrlBytes(user['id']! as String)!,
    );
    return post('/auth/passkey/register', {
      'clientDataJSON': base64UrlNoPad(made.clientDataJson),
      'attestationObject': base64UrlNoPad(made.attestationObject),
    });
  }

  SoftAuthenticator device(int seed) =>
      SoftAuthenticator(rpId: 'localhost', origin: origin(), seed: seed);

  /// A new account with one passkey and a web session.
  Future<({Cookie session, UuidValue id})> newAccount({int seed = 1}) async {
    final code = await withSession(
      (s) async => (await Passkeys(s).createInvite(note: 'test')).code,
    );
    final reply = await register(device(seed), code);
    expect(reply.status, HttpStatus.ok, reason: reply.body);
    final session = reply.cookies.firstWhere((c) => c.name == sessionCookie);
    final id = await withSession(
      (s) async => (await WebSessions(s).find(session.value))!.accountId,
    );
    return (session: session, id: id);
  }

  /// The code in the link of the newest message, after the path [page].
  String codeOf(EmailMessage message, String page) {
    final prefix = '${origin()}$page#';
    final start = message.text.indexOf(prefix);
    expect(start, isNot(-1), reason: 'the text has the link');
    final rest = message.text.substring(start + prefix.length);
    final code = rest.split(RegExp(r'\s')).first;
    expect(code, hasLength(43));
    expect(message.html, contains('$prefix$code'));
    return code;
  }

  /// An account with the verified address [email].
  Future<({Cookie session, UuidValue id})> verified({
    String email = ada,
    int seed = 1,
  }) async {
    final account = await newAccount(seed: seed);
    await withSession((s) async {
      final row = await AccountRow.db.findById(s, account.id);
      await AccountRow.db.updateRow(
        s,
        row!.copyWith(email: email, emailVerifiedAt: DateTime.now().toUtc()),
      );
    });
    return account;
  }

  Future<Reply> recover(String email) async {
    final reply = await post('/auth/email/recover', {'email': email});
    await emailWorkDone();
    return reply;
  }

  Future<AccountRow> row(UuidValue id) =>
      withSession((s) async => (await AccountRow.db.findById(s, id))!);

  Future<List<InviteRow>> recoveryInvites() => withSession(
    (s) => InviteRow.db.find(s, where: (t) => t.note.equals(recoveryNote)),
  );

  group('the address of an account', () {
    test('GH55-AC1 set stores a hash and sends the check link', () async {
      final account = await newAccount();
      final reply = await post(
        '/auth/email/set',
        {'email': ' Ada@Example.Test '},
        cookies: [account.session],
      );
      await emailWorkDone();
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      expect(sender.messages, hasLength(1));
      expect(sender.messages.single.to, ada);
      final code = codeOf(sender.messages.single, '/verify-email');
      final pending = await withSession((s) => EmailVerificationRow.db.find(s));
      expect(pending.single.accountId, account.id);
      expect(pending.single.email, ada);
      expect(pending.single.codeHash, hashToken(code));
      expect((await row(account.id)).email, isNull);
    });

    test('GH55-AC2 a bad address gets 400 and nothing more', () async {
      final account = await newAccount();
      for (final bad in [
        'ada',
        'ada@',
        '@example.test',
        'ada@example',
        'a da@example.test',
        'ada@exa\nmple.test',
        'a@b@example.test',
        '${'a' * 250}@example.test',
      ]) {
        final reply = await post(
          '/auth/email/set',
          {'email': bad},
          cookies: [account.session],
        );
        expect(reply.status, HttpStatus.badRequest, reason: bad);
        expect(jsonOf(reply)['error'], 'bad_email');
      }
      await emailWorkDone();
      expect(sender.messages, isEmpty);
      expect(await withSession(EmailVerificationRow.db.find), isEmpty);
    });

    test('GH55-AC3 verify sets the address, one time', () async {
      final account = await newAccount();
      await post('/auth/email/set', {'email': ada}, cookies: [account.session]);
      await emailWorkDone();
      final code = codeOf(sender.messages.single, '/verify-email');

      final wrong = await post(
        '/auth/email/verify',
        {'code': 'x' * 43},
        cookies: [account.session],
      );
      expect(wrong.status, HttpStatus.forbidden);
      expect(jsonOf(wrong)['error'], 'email_invalid');

      // The link needs the session of the account that asked for it.
      final noSession = await post('/auth/email/verify', {'code': code});
      expect(noSession.status, HttpStatus.unauthorized);
      final other = await newAccount(seed: 2);
      final stranger = await post(
        '/auth/email/verify',
        {'code': code},
        cookies: [other.session],
      );
      expect(stranger.status, HttpStatus.forbidden);
      expect(jsonOf(stranger)['error'], 'email_invalid');
      expect((await row(other.id)).email, isNull);
      expect((await row(account.id)).email, isNull);

      final reply = await post(
        '/auth/email/verify',
        {'code': code},
        cookies: [account.session],
      );
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final after = await row(account.id);
      expect(after.email, ada);
      expect(after.emailVerifiedAt, isNotNull);
      expect(await withSession(EmailVerificationRow.db.find), isEmpty);

      final again = await post(
        '/auth/email/verify',
        {'code': code},
        cookies: [account.session],
      );
      expect(again.status, HttpStatus.forbidden);
      expect(jsonOf(again)['error'], 'email_invalid');
    });

    test('GH55-AC3 a late code does not work', () async {
      final account = await newAccount();
      final start = DateTime.utc(2026, 12, 11, 10);
      await withSession((s) async {
        final email = AccountEmail(s, dailyMax: 100);
        final code = await email.startCheck(account.id, ada, now: start);
        await expectLater(
          email.verify(account.id, code, now: start.add(checkLifetime)),
          throwsA(isA<EmailRefused>()),
        );
      });
      expect((await row(account.id)).email, isNull);
    });

    test('GH55-AC4 one address, one account', () async {
      await verified();
      final second = await newAccount(seed: 2);
      await post('/auth/email/set', {'email': ada}, cookies: [second.session]);
      await emailWorkDone();
      final code = codeOf(sender.messages.single, '/verify-email');
      final reply = await post(
        '/auth/email/verify',
        {'code': code},
        cookies: [second.session],
      );
      expect(reply.status, HttpStatus.forbidden);
      expect(jsonOf(reply)['error'], 'email_invalid');
      expect((await row(second.id)).email, isNull);
    });

    test('GH55-AC4 two accounts verify one address at the same time', () async {
      final first = await newAccount();
      final second = await newAccount(seed: 2);
      final codes = await withSession((s) async {
        final email = AccountEmail(s, dailyMax: 100);
        return [
          await email.startCheck(first.id, ada),
          await email.startCheck(second.id, ada),
        ];
      });
      final replies = await Future.wait([
        post(
          '/auth/email/verify',
          {'code': codes[0]},
          cookies: [first.session],
        ),
        post(
          '/auth/email/verify',
          {'code': codes[1]},
          cookies: [second.session],
        ),
      ]);
      expect([for (final reply in replies) reply.status]..sort(), [
        HttpStatus.ok,
        HttpStatus.forbidden,
      ]);
      final owners = [
        for (final id in [first.id, second.id])
          if ((await row(id)).email == ada) id,
      ];
      expect(owners, hasLength(1));
    });

    test('GH55-AC5 remove deletes the address and the pending one', () async {
      final account = await verified();
      await post(
        '/auth/email/set',
        {'email': 'new@example.test'},
        cookies: [account.session],
      );
      final reply = await post(
        '/auth/email/remove',
        {},
        cookies: [account.session],
      );
      expect(reply.status, HttpStatus.ok);
      final after = await row(account.id);
      expect(after.email, isNull);
      expect(after.emailVerifiedAt, isNull);
      expect(await withSession(EmailVerificationRow.db.find), isEmpty);
      await emailWorkDone();
      sender.messages.clear();
      await recover(ada);
      expect(sender.messages, isEmpty);
    });

    test('GH55-AC5 remove ends a recovery link that is not used', () async {
      final account = await verified();
      await recover(ada);
      final code = codeOf(sender.messages.single, '/recover-email');
      await post('/auth/email/remove', {}, cookies: [account.session]);
      final reply = await register(device(7), code);
      expect(reply.status, HttpStatus.forbidden);
      expect(jsonOf(reply)['error'], 'invite_invalid');
    });

    test('GH55-AC6 status, and 401 with no session', () async {
      final account = await verified();
      await post(
        '/auth/email/set',
        {'email': 'new@example.test'},
        cookies: [account.session],
      );
      final status = await post(
        '/auth/email/status',
        {},
        cookies: [account.session],
      );
      expect(jsonOf(status), {
        'available': true,
        'email': ada,
        'pending': 'new@example.test',
      });
      for (final path in ['status', 'set', 'remove', 'verify']) {
        final reply = await post('/auth/email/$path', {'email': ada});
        expect(reply.status, HttpStatus.unauthorized, reason: path);
      }
      // A page of another origin does not use the session.
      final other = await post(
        '/auth/email/status',
        {},
        cookies: [account.session],
        from: 'https://evil.example',
      );
      expect(other.status, isNot(HttpStatus.ok));
    });
  });

  group('the recovery link', () {
    test('GH55-AC7 a verified address gets a link for 20 minutes', () async {
      final account = await verified();
      final reply = await recover('ADA@example.test');
      expect(reply.status, HttpStatus.ok);
      expect(sender.messages.single.to, ada);
      final code = codeOf(sender.messages.single, '/recover-email');
      final invite = (await recoveryInvites()).single;
      expect(invite.codeHash, hashToken(code));
      expect(invite.accountId, account.id);
      expect(invite.expiresAt.difference(invite.createdAt), recoveryLifetime);
      expect(recoveryLifetime, const Duration(minutes: 20));
    });

    test('GH55-AC8 the answer is the same for every address', () async {
      final account = await verified();
      final waiting = await newAccount(seed: 2);
      await post(
        '/auth/email/set',
        {'email': 'waits@example.test'},
        cookies: [waiting.session],
      );
      await emailWorkDone();
      sender.messages.clear();

      final known = await recover(ada);
      final answers = [
        known,
        await recover('nobody@example.test'),
        await recover('waits@example.test'),
        await recover('not an address'),
      ];
      // The account is now at its limit.
      resetEmailLimits();
      await recover(ada);
      await recover(ada);
      resetEmailLimits();
      answers.add(await recover(ada));
      for (final answer in answers) {
        expect(answer.status, HttpStatus.ok);
        expect(answer.body, known.body);
        expect(jsonOf(answer), {'ok': true});
      }
      expect(sender.messages, hasLength(3));
      expect(sender.messages.every((m) => m.to == ada), isTrue);
      expect(account.id, isNotNull);
    });

    test('GH55-AC9 the link works one time', () async {
      final account = await verified();
      await recover(ada);
      final code = codeOf(sender.messages.single, '/recover-email');
      final reply = await register(device(7), code);
      expect(reply.status, HttpStatus.ok, reason: reply.body);
      final session = reply.cookies.firstWhere((c) => c.name == sessionCookie);
      await withSession((s) async {
        expect(
          (await WebSessions(s).find(session.value))!.accountId,
          account.id,
        );
        expect(await Passkeys(s).list(account.id), hasLength(2));
      });
      final again = await register(device(8), code);
      expect(again.status, HttpStatus.forbidden);
      expect(jsonOf(again)['error'], 'invite_invalid');
      await withSession((s) async {
        expect(await Passkeys(s).list(account.id), hasLength(2));
      });
    });

    test('GH55-AC9 a late link does not work', () async {
      final account = await verified();
      final start = DateTime.now().toUtc().subtract(recoveryLifetime);
      final code = await withSession(
        (s) => AccountEmail(s, dailyMax: 100).startRecovery(ada, now: start),
      );
      final reply = await register(device(7), code!);
      expect(reply.status, HttpStatus.forbidden);
      expect(jsonOf(reply)['error'], 'invite_invalid');
      expect(account.id, isNotNull);
    });

    test('GH55-AC10 only the newest link works', () async {
      await verified();
      await recover(ada);
      await recover(ada);
      expect(sender.messages, hasLength(2));
      final first = codeOf(sender.messages.first, '/recover-email');
      final second = codeOf(sender.messages.last, '/recover-email');
      final old = await register(device(7), first);
      expect(old.status, HttpStatus.forbidden);
      expect(jsonOf(old)['error'], 'invite_invalid');
      expect((await register(device(7), second)).status, HttpStatus.ok);
    });
  });

  test('GH55-AC10 two requests at the same time leave one link', () async {
    await verified();
    await Future.wait([
      post('/auth/email/recover', {'email': ada}),
      post('/auth/email/recover', {'email': ada}),
      post('/auth/email/recover', {'email': ada}),
    ]);
    await emailWorkDone();
    expect(sender.messages, hasLength(3));
    final live = (await recoveryInvites()).where((i) => i.canceledAt == null);
    expect(live, hasLength(1));
    var worked = 0;
    for (final (index, message) in sender.messages.indexed) {
      final reply = await register(
        device(10 + index),
        codeOf(message, '/recover-email'),
      );
      if (reply.status == HttpStatus.ok) worked++;
    }
    expect(worked, 1);
  });

  group('limits', () {
    test('GH55-AC11 three messages for one account in an hour', () async {
      final account = await verified();
      await recover(ada);
      await recover(ada);
      final third = await post(
        '/auth/email/set',
        {'email': 'new@example.test'},
        cookies: [account.session],
      );
      expect(third.status, HttpStatus.ok);
      await emailWorkDone();
      expect(sender.messages, hasLength(3));

      final fourth = await post(
        '/auth/email/set',
        {'email': 'more@example.test'},
        cookies: [account.session],
      );
      expect(fourth.status, HttpStatus.tooManyRequests);
      expect(jsonOf(fourth)['error'], 'too_many_emails');
      final fifth = await recover(ada);
      expect(fifth.status, HttpStatus.ok);
      expect(sender.messages, hasLength(3));
      expect(await recoveryInvites(), hasLength(2));
      final pending = await withSession(EmailVerificationRow.db.find);
      expect(pending.single.email, 'new@example.test');
    });

    test('GH55-AC11 the hour ends', () async {
      final account = await verified();
      final start = DateTime.utc(2026, 12, 11, 10);
      await withSession((s) async {
        final email = AccountEmail(s, dailyMax: 100);
        for (var i = 0; i < 3; i++) {
          expect(await email.startRecovery(ada, now: start), isNotNull);
        }
        expect(await email.startRecovery(ada, now: start), isNull);
        expect(
          await email.startRecovery(
            ada,
            now: start.add(const Duration(hours: 1)),
          ),
          isNotNull,
        );
      });
      expect(account.id, isNotNull);
    });

    test('GH55-AC12 five recovery requests from one IP in an hour', () async {
      await verified();
      for (var i = 0; i < 5; i++) {
        final reply = await recover('nobody$i@example.test');
        expect(reply.status, HttpStatus.ok);
      }
      final request = await http.postUrl(server.resolve('/auth/email/recover'));
      request.headers.set('origin', origin());
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode({'email': ada})));
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.tooManyRequests);
      expect(response.headers.value('retry-after'), isNotNull);
      await emailWorkDone();
      expect(sender.messages, isEmpty);
    });

    test('GH55-AC13 the limit of the server', () async {
      // ATODE_EMAIL_DAILY_MAX is 8 here: three accounts send 3, 3, and 2.
      for (var i = 0; i < 3; i++) {
        await verified(email: 'p$i@example.test', seed: i + 1);
        for (var n = 0; n < 3; n++) {
          resetEmailLimits();
          await recover('p$i@example.test');
        }
      }
      expect(sender.messages, hasLength(8));
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('daily limit of 8 messages'));
    });

    test('GH55-AC13 address checks use half of the limit at most', () async {
      // Half of 8 is 4: the first account sends 3 checks, the second 1.
      final first = await newAccount();
      final second = await newAccount(seed: 2);
      Future<int> set(Cookie session, int n) async => (await post(
        '/auth/email/set',
        {'email': 'c$n@example.test'},
        cookies: [session],
      )).status;
      for (var n = 0; n < 3; n++) {
        expect(await set(first.session, n), HttpStatus.ok);
      }
      expect(await set(second.session, 3), HttpStatus.ok);
      expect(await set(second.session, 4), HttpStatus.tooManyRequests);
      await emailWorkDone();
      expect(sender.messages, hasLength(4));
      // A recovery message still goes out.
      await verified(email: ada, seed: 3);
      await recover(ada);
      expect(sender.messages, hasLength(5));
      expect(sender.messages.last.to, ada);
    });
  });

  test('GH55-AC15 a failed send gives one warning with no address', () async {
    await verified();
    sender.failure = const EmailNotSent(403, [10203]);
    final reply = await recover(ada);
    expect(reply.status, HttpStatus.ok);
    expect(warnings.single, contains('403'));
    expect(warnings.single, contains('10203'));
  });

  test('GH55-AC16 no warning holds an address, a code, or a link', () async {
    final account = await newAccount();
    await post('/auth/email/set', {'email': ada}, cookies: [account.session]);
    await emailWorkDone();
    final check = codeOf(sender.messages.single, '/verify-email');
    await post(
      '/auth/email/verify',
      {'code': 'y' * 43},
      cookies: [account.session],
    );
    await post(
      '/auth/email/verify',
      {'code': check},
      cookies: [account.session],
    );
    await recover(ada);
    final code = codeOf(sender.messages.last, '/recover-email');
    await register(device(7), code);
    await register(device(8), code);
    sender.failure = const EmailNotSent(500, []);
    await recover(ada);
    final lines = warnings.join('\n');
    expect(warnings, isNotEmpty);
    for (final secret in [ada, 'example.test', check, code, 'recover-email#']) {
      expect(lines, isNot(contains(secret)));
    }
  });

  test('GH55-AC20 the cleanup deletes old rows', () async {
    final account = await newAccount();
    final now = DateTime.utc(2026, 12, 11, 10);
    await withSession((s) async {
      final email = AccountEmail(s, dailyMax: 100);
      await email.startCheck(
        account.id,
        ada,
        now: now.subtract(const Duration(hours: 30)),
      );
      expect(await EmailSendRow.db.find(s), hasLength(1));
      await cleanUp(s, now: now);
      expect(await EmailSendRow.db.find(s), isEmpty);
      expect(await EmailVerificationRow.db.find(s), isEmpty);
      // A new row and a live check stay.
      await email.startCheck(
        account.id,
        ada,
        now: now.subtract(const Duration(minutes: 30)),
      );
      await cleanUp(s, now: now);
      expect(await EmailSendRow.db.find(s), hasLength(1));
      expect(await EmailVerificationRow.db.find(s), hasLength(1));
    });
  });
}
