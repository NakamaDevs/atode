import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atode_server/src/email/email_config.dart';
import 'package:atode_server/src/email/email_sender.dart';
import 'package:test/test.dart';

const account = '0123456789abcdef0123456789abcdef';
const token = 'cf-test-token';
const from = 'recovery@atode.example.test';

String? Function(String) passwords(Map<String, String> values) =>
    (name) => values[name];

void main() {
  group('GH55-AC14 the sender settings', () {
    test('none of the three: email is off', () {
      expect(
        readEmailConfig(passwords({}), const {}, runMode: 'production'),
        isNull,
      );
    });

    test('all three: email is on, with the Cloudflare API', () {
      final config = readEmailConfig(
        passwords({emailTokenPassword: token}),
        const {emailFromVariable: from, emailAccountVariable: account},
        runMode: 'production',
      )!;
      expect(config.api.toString(), 'https://api.cloudflare.com/client/v4');
      expect(config.accountId, account);
      expect(config.token, token);
      expect(config.from, from);
    });

    test('only some: the server does not start, and no value shows', () {
      final cases = <(Map<String, String>, Map<String, String>, String)>[
        ({emailTokenPassword: token}, {}, emailFromVariable),
        ({}, {emailFromVariable: from}, emailTokenPassword),
        (
          {emailTokenPassword: token},
          {emailFromVariable: from},
          emailAccountVariable,
        ),
      ];
      for (final (secrets, environment, missing) in cases) {
        expect(
          () => readEmailConfig(
            passwords(secrets),
            environment,
            runMode: 'production',
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('Not set:'),
                contains(missing),
                isNot(contains(token)),
                isNot(contains(from)),
              ),
            ),
          ),
        );
      }
    });

    test('a bad value names the setting and not the value', () {
      for (final (environment, name) in [
        (
          {emailFromVariable: 'not-an-address', emailAccountVariable: account},
          emailFromVariable,
        ),
        (
          {emailFromVariable: from, emailAccountVariable: 'short-id'},
          emailAccountVariable,
        ),
      ]) {
        expect(
          () => readEmailConfig(
            passwords({emailTokenPassword: token}),
            environment,
            runMode: 'production',
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains(name),
                isNot(contains('not-an-address')),
                isNot(contains('short-id')),
              ),
            ),
          ),
        );
      }
    });

    test('another API base only in test and development', () {
      const environment = {
        emailFromVariable: from,
        emailAccountVariable: account,
        emailApiVariable: 'http://127.0.0.1:9/client/v4',
      };
      final secrets = passwords({emailTokenPassword: token});
      expect(
        readEmailConfig(secrets, environment, runMode: 'test')!.api.port,
        9,
      );
      expect(
        () => readEmailConfig(secrets, environment, runMode: 'production'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains(emailApiVariable), isNot(contains('127.0.0.1'))),
          ),
        ),
      );
    });

    test('the daily limit', () {
      expect(readEmailDailyMax(const {}), 200);
      expect(readEmailDailyMax(const {emailDailyMaxVariable: '5'}), 5);
      for (final bad in ['0', '-1', 'many']) {
        expect(
          () => readEmailDailyMax({emailDailyMaxVariable: bad}),
          throwsStateError,
        );
      }
    });
  });

  test('GH55-AC2 cleanEmail', () {
    expect(cleanEmail(' Ada@Example.Test '), 'ada@example.test');
    expect(cleanEmail('a.b+c@sub.example.test'), 'a.b+c@sub.example.test');
    for (final bad in [
      '',
      'ada',
      'ada@',
      '@example.test',
      'ada@example',
      'ada@example..test',
      'a da@example.test',
      'ada@exa\tmple.test',
      'a@b@example.test',
      'Ada <ada@example.test>',
      '${'a' * 65}@example.test',
      '${'a' * 60}@${'b' * 190}.test',
    ]) {
      expect(cleanEmail(bad), isNull, reason: bad);
    }
  });

  group('GH55-AC15 the call to Cloudflare', () {
    late HttpServer stub;
    late EmailConfig config;
    final requests = <({String path, String? auth, Object? body})>[];
    var answer = (status: 200, body: '{"success":true,"errors":[]}');
    var delay = Duration.zero;

    setUp(() async {
      requests.clear();
      answer = (status: 200, body: '{"success":true,"errors":[]}');
      delay = Duration.zero;
      stub = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      unawaited(
        stub.forEach((request) async {
          final text = await utf8.decoder.bind(request).join();
          requests.add((
            path: request.uri.path,
            auth: request.headers.value('authorization'),
            body: jsonDecode(text),
          ));
          await Future<void>.delayed(delay);
          request.response
            ..statusCode = answer.status
            ..headers.contentType = ContentType.json
            ..write(answer.body);
          await request.response.close();
        }),
      );
      config = EmailConfig(
        api: Uri.parse('http://127.0.0.1:${stub.port}/client/v4'),
        accountId: account,
        token: token,
        from: from,
      );
    });

    tearDown(() => stub.close(force: true));

    const message = (
      to: 'ada@example.test',
      subject: 'Subject',
      text: 'Text',
      html: '<p>Text</p>',
    );

    test('posts the message with the bearer token', () async {
      await CloudflareEmailSender(config).send(message);
      final request = requests.single;
      expect(request.path, '/client/v4/accounts/$account/email/sending/send');
      expect(request.auth, 'Bearer $token');
      expect(request.body, {
        'from': {'address': from, 'name': 'Atode'},
        'to': 'ada@example.test',
        'subject': 'Subject',
        'text': 'Text',
        'html': '<p>Text</p>',
      });
    });

    test('a refusal gives the status and the codes only', () async {
      answer = (
        status: 403,
        body:
            '{"success":false,"errors":[{"code":10203,"message":'
            '"sending disabled for ada@example.test"}],"result":null}',
      );
      await expectLater(
        CloudflareEmailSender(config).send(message),
        throwsA(
          isA<EmailNotSent>()
              .having((e) => e.status, 'status', 403)
              .having((e) => e.codes, 'codes', [10203])
              .having(
                (e) => e.toString(),
                'text',
                allOf(contains('403'), isNot(contains('example.test'))),
              ),
        ),
      );
    });

    test('200 without success is a refusal', () async {
      answer = (status: 200, body: '{"success":false,"errors":[]}');
      await expectLater(
        CloudflareEmailSender(config).send(message),
        throwsA(isA<EmailNotSent>()),
      );
    });

    test('a slow answer is a refusal', () async {
      delay = const Duration(seconds: 2);
      await expectLater(
        CloudflareEmailSender(
          config,
          timeout: const Duration(milliseconds: 200),
        ).send(message),
        throwsA(isA<EmailNotSent>().having((e) => e.status, 'status', 0)),
      );
    });
  });
}
