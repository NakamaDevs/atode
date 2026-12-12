@TestOn('vm')
library;

import 'dart:convert';

import 'package:atode_server/src/telemetry/sentry_local.dart';
import 'package:atode_server/src/web/web_files.dart';
import 'package:serverpod/serverpod.dart';
import 'package:test/test.dart';

const on = {'ATODE_SENTRY_LOCAL': '1'};

const context = DiagnosticEventContext(
  serverId: 'default',
  serverRunMode: 'development',
  serverName: 'atode',
);

MethodCallOpContext methodContext(String query) => MethodCallOpContext(
  serverId: 'default',
  serverRunMode: 'development',
  serverName: 'atode',
  uri: Uri.parse('http://localhost:8190/link?$query'),
  endpoint: 'link',
  methodName: 'list',
);

void main() {
  group('GH36-AC4: when the server reports errors', () {
    SentryLocalConfig? read(
      Map<String, String> environment, {
      String runMode = 'development',
      List<String>? warnings,
    }) => SentryLocalConfig.fromEnvironment(
      environment,
      runMode: runMode,
      warn: warnings?.add,
    );

    test('development with ATODE_SENTRY_LOCAL=1, default port', () {
      final config = read(on)!;
      expect(config.port, 8969);
      expect(
        config.receiver,
        Uri.parse('http://127.0.0.1:8969/api/0/envelope/'),
      );
    });

    test('ATODE_SENTRY_LOCAL_PORT moves the receiver', () {
      final config = read({...on, 'ATODE_SENTRY_LOCAL_PORT': '9123'})!;
      expect(config.receiver.port, 9123);
    });

    test('off without the variable, or with another value', () {
      expect(read(const {}), isNull);
      expect(read(const {'ATODE_SENTRY_LOCAL': '0'}), isNull);
      expect(read(const {'ATODE_SENTRY_LOCAL': 'true'}), isNull);
    });

    test('off in every other run mode', () {
      for (final mode in ['production', 'staging', 'test']) {
        expect(read(on, runMode: mode), isNull, reason: mode);
      }
    });

    test('a bad port turns it off with a warning', () {
      for (final port in ['0', '70000', 'abc', '']) {
        final warnings = <String>[];
        expect(
          read({...on, 'ATODE_SENTRY_LOCAL_PORT': port}, warnings: warnings),
          isNull,
          reason: port,
        );
        expect(warnings.single, contains('ATODE_SENTRY_LOCAL_PORT'));
      }
    });
  });

  group('GH36-AC4: the reporter', () {
    late List<(Uri, String)> posts;
    late SentryLocalReporter reporter;

    setUp(() {
      posts = [];
      reporter = SentryLocalReporter(
        const SentryLocalConfig(port: 8969),
        post: (uri, body) async => posts.add((uri, body)),
      );
    });

    Map<String, Object?> event(String envelope) =>
        jsonDecode(const LineSplitter().convert(envelope)[2])
            as Map<String, Object?>;

    test('an exception of a method call is one envelope with tags', () async {
      reporter.handleEvent(
        ExceptionEvent(StateError('boom'), StackTrace.current),
        space: OriginSpace.application,
        context: methodContext('auth=query-secret'),
      );
      await reporter.flush();
      final (uri, body) = posts.single;
      expect(uri, Uri.parse('http://127.0.0.1:8969/api/0/envelope/'));
      final sent = event(body);
      expect(sent['platform'], 'dart');
      expect(sent['logger'], 'atode_server');
      expect(sent['tags'], {
        'endpoint': 'link',
        'method': 'list',
        'path': '/link',
        'space': 'application',
      });
      expect(body, isNot(contains('query-secret')));
    });

    test('an exception with no call context has only the space tag', () async {
      reporter.handleEvent(
        ExceptionEvent(StateError('boom'), StackTrace.current),
        space: OriginSpace.framework,
        context: context,
      );
      await reporter.flush();
      expect(event(posts.single.$2)['tags'], {'space': 'framework'});
    });

    test('a refused authentication is not an error to report', () async {
      reporter.handleEvent(
        ExceptionEvent(
          NotAuthorizedException(
            reason: AuthenticationFailureReason.unauthenticated,
          ),
          StackTrace.current,
        ),
        space: OriginSpace.framework,
        context: context,
      );
      await reporter.flush();
      expect(posts, isEmpty);
    });

    test('an error whose text throws does not escape the handler', () async {
      expect(
        () => reporter.handleEvent(
          ExceptionEvent(_BadText(), StackTrace.current),
          space: OriginSpace.application,
          context: context,
        ),
        returnsNormally,
      );
      await reporter.flush();
    });

    test('it sends at most maxReports envelopes', () async {
      final capped = SentryLocalReporter(
        const SentryLocalConfig(port: 8969),
        post: (uri, body) async => posts.add((uri, body)),
        maxReports: 3,
      );
      for (var i = 0; i < 5; i++) {
        capped.handleEvent(
          ExceptionEvent(StateError('boom $i'), StackTrace.current),
          space: OriginSpace.application,
          context: context,
        );
      }
      await capped.flush();
      expect(posts, hasLength(3));
    });

    test('a failed post is reported once and then ignored', () async {
      final warnings = <String>[];
      final failing = SentryLocalReporter(
        const SentryLocalConfig(port: 8969),
        post: (uri, body) async => throw const OSError('refused'),
        warn: warnings.add,
      );
      for (var i = 0; i < 3; i++) {
        failing.handleEvent(
          ExceptionEvent(StateError('boom'), StackTrace.current),
          space: OriginSpace.application,
          context: context,
        );
      }
      await failing.flush();
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('mise run sentry-local'));
    });
  });

  group('GH36-AC10: the web app CSP', () {
    test('production and tests keep connect-src self', () {
      expect(webAppPolicy(null), webContentSecurityPolicy);
      expect(webContentSecurityPolicy, contains("connect-src 'self';"));
    });

    test('development with sentry local adds only the receiver origin', () {
      final policy = webAppPolicy(const SentryLocalConfig(port: 9123));
      expect(
        policy,
        webContentSecurityPolicy.replaceFirst(
          "connect-src 'self';",
          "connect-src 'self' http://127.0.0.1:9123;",
        ),
      );
    });
  });
}

/// An error whose `toString` throws.
class _BadText implements Exception {
  @override
  String toString() => throw StateError('no text');
}

/// A stand-in for `dart:io`'s OSError that needs no import of `dart:io`.
class OSError implements Exception {
  const OSError(this.message);
  final String message;
}
