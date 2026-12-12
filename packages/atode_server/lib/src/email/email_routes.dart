import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../accounts/web_sessions.dart';
import '../auth/github_sign_in.dart' show sessionCookie;
import '../auth/http_tools.dart';
import '../auth/public_origin.dart';
import '../guard/guard_middleware.dart';
import 'account_email.dart';
import 'email_config.dart';
import 'email_sender.dart';

/// The most recovery requests from one client IP in [ipWindow]
/// (GH55-AC12).
const ipRecoveryLimit = 5;
const ipWindow = Duration(hours: 1);

/// The most client IPs that the limit of GH55-AC12 remembers. Over it, the
/// oldest go.
const _maxIps = 20000;

final _ipRequests = <String, List<DateTime>>{};
final _work = <Future<void>>{};

/// Forgets the recovery requests of every client IP. For tests.
void resetEmailLimits() => _ipRequests.clear();

/// Completes when every message that the routes started is sent or
/// dropped. For tests.
Future<void> emailWorkDone() async {
  while (_work.isNotEmpty) {
    await Future.wait(_work.toList());
  }
}

/// The message of an address check (GH55-AC1).
EmailMessage checkMessage(String to, Uri link) => (
  to: to,
  subject: 'Confirm your Atode recovery email',
  text:
      'Someone set this address as the recovery email of an Atode account.\n'
      '\n'
      'Open this link to confirm the address. The link works one time, for '
      '60 minutes:\n'
      '$link\n'
      '\n'
      'If this was not you, ignore this message. Nothing changes.\n',
  html:
      '<p>Someone set this address as the recovery email of an Atode '
      'account.</p>'
      '<p><a href="$link">Confirm the address</a>. The link works one time, '
      'for 60 minutes.</p>'
      '<p>If the link does not open, copy this address into your browser:'
      '<br>$link</p>'
      '<p>If this was not you, ignore this message. Nothing changes.</p>',
);

/// The message of a recovery link (GH55-AC7).
EmailMessage recoveryMessage(String to, Uri link) => (
  to: to,
  subject: 'Your Atode recovery link',
  text:
      'Someone asked for a link to get back into your Atode account.\n'
      '\n'
      'Open this link to make a new passkey. The link works one time, for '
      '20 minutes:\n'
      '$link\n'
      '\n'
      'If this was not you, ignore this message. Your account does not '
      'change.\n',
  html:
      '<p>Someone asked for a link to get back into your Atode account.</p>'
      '<p><a href="$link">Make a new passkey</a>. The link works one time, '
      'for 20 minutes.</p>'
      '<p>If the link does not open, copy this address into your browser:'
      '<br>$link</p>'
      '<p>If this was not you, ignore this message. Your account does not '
      'change.</p>',
);

/// The routes of the recovery email (GH-55), as a middleware in front of
/// the Serverpod endpoints.
///
/// [sender] is called once, at the first request. It returns null when
/// email is off (GH55-AC14). [warn] gets one line for each message that
/// was not sent. The line never holds an address, a code, or a link
/// (GH55-AC16).
Middleware emailRoutes(
  Serverpod pod, {
  required EmailSender? Function() sender,
  required int dailyMax,
  Random? random,
  void Function(String message)? warn,
}) {
  final log = warn ?? (message) => stderr.writeln('WARNING $message');
  final source = random ?? Random.secure();
  var read = false;
  EmailSender? resolved;
  return (next) => (request) async {
    final path = request.url.path;
    if (!path.startsWith('/auth/email/')) return next(request);
    if (!read) {
      resolved = sender();
      read = true;
    }
    final routes = _Routes(pod, resolved, dailyMax, source, log);
    final handler = routes.table[path];
    if (handler == null) return next(request);
    if (request.method != Method.post) {
      return Response(HttpStatus.methodNotAllowed, headers: noStore());
    }
    // A browser sends `Origin` on every POST. It must be the server's own.
    final origin = originOf(request);
    if (origin != null && origin != publicOrigin(pod).toString()) {
      return routes.refused('bad_origin');
    }
    final session = await pod.createSession(enableLogging: false);
    try {
      return await handler(session, request);
    } finally {
      await session.close();
    }
  };
}

typedef _Handler = Future<Response> Function(Session session, Request request);

final class _Routes {
  _Routes(this.pod, this.sender, this.dailyMax, this.random, this.warn);

  final Serverpod pod;
  final EmailSender? sender;
  final int dailyMax;
  final Random random;
  final void Function(String message) warn;

  late final table = <String, _Handler>{
    '/auth/email/status': _status,
    '/auth/email/set': _set,
    '/auth/email/remove': _remove,
    '/auth/email/verify': _verify,
    '/auth/email/recover': _recover,
  };

  Response refused(String code, [int status = HttpStatus.forbidden]) =>
      jsonAnswer(status, {'error': code});

  Response _off() => refused('email_off', HttpStatus.serviceUnavailable);

  AccountEmail _email(Session session) =>
      AccountEmail(session, dailyMax: dailyMax, random: random, warn: warn);

  /// The account of the web session of [request]. The cookie decides, so
  /// the call must come from a page of the server's own origin.
  Future<UuidValue?> _account(Session session, Request request) async {
    if (originOf(request) == null) return null;
    final value = readCookie(request, sessionCookie);
    if (value == null) return null;
    return (await WebSessions(session).find(value))?.accountId;
  }

  Future<Response> _status(Session session, Request request) async {
    final accountId = await _account(session, request);
    if (accountId == null) return refused('signed_out', 401);
    final status = await _email(session).status(accountId);
    return jsonAnswer(HttpStatus.ok, {
      'available': sender != null,
      'email': status.email,
      'pending': status.pending,
    });
  }

  Future<Response> _set(Session session, Request request) async {
    final accountId = await _account(session, request);
    if (accountId == null) return refused('signed_out', 401);
    final mail = sender;
    if (mail == null) return _off();
    final typed = (await readJson(request))?['email'];
    if (typed is! String) return refused('bad_email', HttpStatus.badRequest);
    final String code;
    try {
      code = await _email(session).startCheck(accountId, typed);
    } on EmailRefused catch (error) {
      return refused(
        error.code,
        error.code == 'bad_email'
            ? HttpStatus.badRequest
            : HttpStatus.tooManyRequests,
      );
    }
    final link = publicOrigin(pod)
        .replace(path: '/verify-email', fragment: code);
    _later(() => mail.send(checkMessage(cleanEmail(typed)!, link)));
    return jsonAnswer(HttpStatus.ok, {'ok': true});
  }

  Future<Response> _remove(Session session, Request request) async {
    final accountId = await _account(session, request);
    if (accountId == null) return refused('signed_out', 401);
    await _email(session).remove(accountId);
    return jsonAnswer(HttpStatus.ok, {'ok': true});
  }

  Future<Response> _verify(Session session, Request request) async {
    // The link works only in a browser that is signed in to the account
    // that asked for it. A person who only opens a link in a message
    // cannot give the address to the account of another person.
    final accountId = await _account(session, request);
    if (accountId == null) return refused('signed_out', 401);
    if (sender == null) return _off();
    final code = (await readJson(request))?['code'];
    if (code is! String || code.isEmpty) {
      return refused('bad_request', HttpStatus.badRequest);
    }
    return countedAttempt(() async {
      try {
        await _email(session).verify(accountId, code);
      } on EmailRefused catch (error) {
        throw FailedAttempt(refused(error.code));
      }
      return jsonAnswer(HttpStatus.ok, {'ok': true});
    });
  }

  Future<Response> _recover(Session session, Request request) async {
    final mail = sender;
    if (mail == null) return _off();
    final wait = _overIpLimit(DateTime.now().toUtc());
    if (wait != null) {
      return jsonAnswer(
        HttpStatus.tooManyRequests,
        {'error': 'too_many_requests'},
        more: {'retry-after': '${wait.inSeconds}'},
      );
    }
    final typed = (await readJson(request))?['email'];
    // The answer goes out first, and it is the same for every address.
    // The lookup and the send come after it, so the time of the answer
    // does not show if the address has an account (GH55-AC8).
    if (typed is String) {
      _later(() async {
        final work = await pod.createSession(enableLogging: false);
        final ({String email, String code})? made;
        try {
          made = await _email(work).recoveryFor(typed);
        } finally {
          await work.close();
        }
        if (made == null) return;
        final link = publicOrigin(pod)
            .replace(path: '/recover-email', fragment: made.code);
        await mail.send(recoveryMessage(made.email, link));
      });
    }
    return jsonAnswer(HttpStatus.ok, {'ok': true});
  }

  /// Counts one recovery request for the client IP of the request. Returns
  /// how long to wait when the IP is over its limit, or null.
  Duration? _overIpLimit(DateTime time) {
    final key = currentGuardRequest()?.client.key;
    if (key == null) return null;
    final times = _ipRequests.remove(key) ?? <DateTime>[];
    times.removeWhere((t) => !t.isAfter(time.subtract(ipWindow)));
    Duration? wait;
    if (times.length >= ipRecoveryLimit) {
      wait = times.first.add(ipWindow).difference(time);
      if (wait < const Duration(seconds: 1)) wait = const Duration(seconds: 1);
    } else {
      times.add(time);
    }
    // The newest key is last, so the oldest goes first.
    _ipRequests[key] = times;
    while (_ipRequests.length > _maxIps) {
      _ipRequests.remove(_ipRequests.keys.first);
    }
    return wait;
  }

  /// Runs [body] after the answer. A failure gives one warning line with
  /// no value of the message.
  void _later(Future<void> Function() body) {
    late final Future<void> work;
    work = () async {
      try {
        await body();
      } on EmailNotSent catch (error) {
        warn('Email not sent: $error.');
      } on Object catch (error) {
        warn('Email not sent: ${error.runtimeType}.');
      } finally {
        _work.remove(work);
      }
    }();
    _work.add(work);
  }
}
