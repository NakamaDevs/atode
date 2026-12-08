import 'dart:convert';
import 'dart:io';

import '../auth/token.dart';
import 'client_address.dart';
import 'guard_config.dart';

/// One request, as the guard sees it.
final class GuardRequest {
  const GuardRequest({
    required this.client,
    required this.authorization,
    required this.hasUserAgent,
  });

  final ClientAddress client;

  /// The raw `Authorization` header, or null.
  final String? authorization;
  final bool hasUserAgent;
}

/// What the guard decided for a request.
sealed class Verdict {
  const Verdict();
}

/// The request goes on to Serverpod.
final class Pass extends Verdict {
  const Pass();
}

/// The request gets [status] with `Retry-After: retryAfter`.
final class Reject extends Verdict {
  const Reject(this.status, this.retryAfter, this.scope);

  /// 429 for a rate limit, 403 for a bot block.
  final int status;

  /// Whole seconds, at least 1.
  final int retryAfter;

  /// `ip`, `token`, `auth`, or `bot`.
  final String scope;
}

/// Rate limits, the failed authentication limit, and the bot score (M9).
///
/// All counters are in memory, in fixed windows. One server process runs on
/// the VM, so that is enough; a restart resets them. The guard keeps no
/// token: a token key is the SHA-256 hash of the `Authorization` header.
final class RequestGuard {
  RequestGuard(
    this.config, {
    DateTime Function()? clock,
    void Function(String line)? log,
  }) : _clock = clock ?? DateTime.now,
       _log = log ?? stdout.writeln,
       _ips = _Table(config.ipLimit.window, config.maxKeys),
       _tokens = _Table(config.tokenLimit.window, config.maxKeys),
       _failures = _Table(config.authFailureLimit.window, config.maxKeys),
       _bots = _Table(config.botWindow, config.maxKeys),
       _goodTokens = _Table(config.botWindow, config.maxKeys);

  final GuardConfig config;
  final DateTime Function() _clock;
  final void Function(String line) _log;

  final _Table _ips;
  final _Table _tokens;
  final _Table _failures;
  final _Table _bots;

  /// Tokens that authenticated in the bot window (owner safety).
  final _Table _goodTokens;

  static const _points = {
    'auth_failure': 1,
    'rate_limited': 2,
    'no_user_agent': 1,
    'not_found': 1,
    'bad_forwarded_for': 5,
  };

  /// Decides whether [request] may go on (M9-AC7 to AC17).
  Verdict check(GuardRequest request) {
    final now = _clock();
    final key = request.client.key;
    if (!request.hasUserAgent) _signal(key, 'no_user_agent', now);
    if (request.client.badForwardedFor) {
      _signal(key, 'bad_forwarded_for', now);
    }
    if (config.blockedRanges.any((r) => r.contains(request.client.address))) {
      final bot = _bots.touch(key, now);
      if (!bot.signals.containsKey('blocked_range')) {
        _signal(key, 'blocked_range', now, points: config.botBlockScore);
      }
    }

    final auth = request.authorization;
    final tokenKey = auth == null ? null : hashToken(auth);
    final knownGood =
        tokenKey != null && _goodTokens.current(tokenKey, now) != null;

    final bot = _bots.current(key, now);
    if (config.botMode == BotMode.block &&
        bot != null &&
        bot.score >= config.botBlockScore &&
        !knownGood) {
      _logScore(request.client, bot);
      final retryAfter = _retryAfter(bot, config.botWindow, now);
      if (!bot.blockLogged) {
        bot.blockLogged = true;
        _event('bot_blocked', request.client, 'bot', retryAfter, bot.score);
      }
      return Reject(HttpStatus.forbidden, retryAfter, 'bot');
    }

    final ip = _ips.touch(key, now)..count += 1;
    if (ip.count > config.ipLimit.count) {
      return _limit(request.client, ip, config.ipLimit.window, 'ip', now);
    }

    if (auth != null && !knownGood) {
      final failures = _failures.current(key, now);
      if (failures != null && failures.count >= config.authFailureLimit.count) {
        return _limit(
          request.client,
          failures,
          config.authFailureLimit.window,
          'auth',
          now,
        );
      }
    }

    if (tokenKey != null) {
      final token = _tokens.touch(tokenKey, now)..count += 1;
      if (token.count > config.tokenLimit.count) {
        return _limit(
          request.client,
          token,
          config.tokenLimit.window,
          'token',
          now,
        );
      }
    }
    return const Pass();
  }

  /// Records the [status] of a request that passed [check]: a 401 to a
  /// request with an `Authorization` header is a failed authentication, and
  /// a 404 is an unknown path.
  void finish(GuardRequest request, int status) {
    final now = _clock();
    final key = request.client.key;
    if (status == HttpStatus.unauthorized && request.authorization != null) {
      _failures.touch(key, now).count += 1;
      _signal(key, 'auth_failure', now);
    } else if (status == HttpStatus.notFound) {
      _signal(key, 'not_found', now);
    }
    final bot = _bots.current(key, now);
    if (bot != null) _logScore(request.client, bot);
  }

  /// Marks the token in [authorization] known-good for the bot window. The
  /// authentication handler calls it when a token is valid (M9-AC11).
  void markAuthenticated(String? authorization) {
    if (authorization == null) return;
    final now = _clock();
    _goodTokens.touch(hashToken(authorization), now);
  }

  /// The bot score of a client [key] in its current window.
  int score(String key) => _bots.current(key, _clock())?.score ?? 0;

  /// The number of keys in the IP table.
  int get trackedIpKeys => _ips.length;

  /// The number of keys in all tables.
  int get trackedKeys =>
      _ips.length +
      _tokens.length +
      _failures.length +
      _bots.length +
      _goodTokens.length;

  Reject _limit(
    ClientAddress client,
    _Window window,
    Duration length,
    String scope,
    DateTime now,
  ) {
    final retryAfter = _retryAfter(window, length, now);
    if (!window.rejectLogged) {
      window.rejectLogged = true;
      _event('rate_limited', client, scope, retryAfter, null);
    }
    _signal(client.key, 'rate_limited', now);
    final bot = _bots.current(client.key, now);
    if (bot != null) _logScore(client, bot);
    return Reject(HttpStatus.tooManyRequests, retryAfter, scope);
  }

  void _signal(String key, String name, DateTime now, {int? points}) {
    final bot = _bots.touch(key, now);
    bot.signals[name] = (bot.signals[name] ?? 0) + 1;
    bot.score += points ?? _points[name]!;
  }

  /// Writes one `bot_score` line in a window, when the score reaches the
  /// log score (M9-AC14).
  void _logScore(ClientAddress client, _Window bot) {
    if (bot.scoreLogged || bot.score < config.botLogScore) return;
    bot.scoreLogged = true;
    _log(
      jsonEncode({
        'event': 'bot_score',
        'ip': client.ip,
        'score': bot.score,
        'signals': bot.signals,
      }),
    );
  }

  void _event(
    String event,
    ClientAddress client,
    String scope,
    int retryAfter,
    int? score,
  ) {
    _log(
      jsonEncode({
        'event': event,
        'ip': client.ip,
        'scope': scope,
        'retryAfter': retryAfter,
        'score': ?score,
      }),
    );
  }

  static int _retryAfter(_Window window, Duration length, DateTime now) {
    final left = window.start.add(length).difference(now).inMilliseconds;
    final seconds = (left / 1000).ceil();
    return seconds < 1 ? 1 : seconds;
  }
}

/// One key's fixed window.
final class _Window {
  _Window(this.start);

  final DateTime start;
  int count = 0;
  int score = 0;
  final signals = <String, int>{};
  bool rejectLogged = false;
  bool scoreLogged = false;
  bool blockLogged = false;
}

/// Fixed windows by key, at most [maxKeys] of them (M9-AC12). The map keeps
/// insertion order, which is window start order, so the first key is the
/// oldest.
final class _Table {
  _Table(this.window, this.maxKeys);

  final Duration window;
  final int maxKeys;
  final _windows = <String, _Window>{};

  int get length => _windows.length;

  _Window? current(String key, DateTime now) {
    final found = _windows[key];
    if (found == null) return null;
    if (_expired(found, now)) {
      _windows.remove(key);
      return null;
    }
    return found;
  }

  _Window touch(String key, DateTime now) {
    final found = current(key, now);
    if (found != null) return found;
    if (_windows.length >= maxKeys) {
      _windows.removeWhere((_, w) => _expired(w, now));
    }
    while (_windows.length >= maxKeys) {
      _windows.remove(_windows.keys.first);
    }
    return _windows[key] = _Window(now);
  }

  bool _expired(_Window w, DateTime now) => !now.isBefore(w.start.add(window));
}
