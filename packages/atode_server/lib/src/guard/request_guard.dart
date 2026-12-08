import 'dart:convert';
import 'dart:io';

import '../auth/token.dart';
import 'client_address.dart';
import 'guard_config.dart';

/// One request, as the guard sees it.
final class GuardRequest {
  const GuardRequest({
    required this.client,
    required this.credential,
    required this.hasUserAgent,
  });

  final ClientAddress client;

  /// The token that the request sends in its `Authorization` header or its
  /// `auth` query parameter, unwrapped the way Serverpod unwraps it, or null.
  /// A token in the request body is not seen here.
  final String? credential;
  final bool hasUserAgent;
}

/// One token lookup that [RequestGuard.beginAuth] allowed.
final class AuthTicket {
  AuthTicket._(this.request, this._tokenKey, {required this.counted});

  final GuardRequest request;
  final String _tokenKey;

  /// Whether the lookup counts against the failure limit while it runs. A
  /// known-good token does not.
  final bool counted;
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
/// token: a token key is the SHA-256 hash of the unwrapped token.
///
/// The middleware calls [check] before Serverpod and [finish] after it. The
/// authentication handler calls [beginAuth] and [endAuth] around each token
/// lookup, so every lookup counts, whatever carried the token: a header, a
/// query parameter, the request body, or `/livez`.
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

  /// Token lookups that run now, by client key (M9-AC10).
  final _inFlight = <String, int>{};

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
      if (!(bot.signals?.containsKey('blocked_range') ?? false)) {
        _signal(key, 'blocked_range', now, points: config.botBlockScore);
      }
    }

    final credential = request.credential;
    final tokenKey = credential == null ? null : hashToken(credential);
    final knownGood = tokenKey != null && _isKnownGood(tokenKey, now);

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

    // A locked client IP gets 429 for every request, because a token can
    // also come in the body, which the guard does not read (M9-AC10).
    if (!knownGood) {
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

  /// Records the [status] of a request that passed [check]. A 404 is an
  /// unknown path.
  void finish(GuardRequest request, int status) {
    final now = _clock();
    if (status == HttpStatus.notFound) {
      _signal(request.client.key, 'not_found', now);
    }
    _logScoreOf(request.client, now);
  }

  /// Asks before the authentication handler looks up [token] for [request].
  ///
  /// Returns null when the client IP has as many failures and lookups in
  /// flight as its failure limit allows. Then the handler must refuse the
  /// token without a lookup, and the refusal counts as a failure. So a
  /// parallel burst of guesses gets no more lookups than the limit
  /// (M9-AC10). A known-good token always gets a ticket (M9-AC11).
  AuthTicket? beginAuth(GuardRequest request, String token) {
    final now = _clock();
    final tokenKey = hashToken(token);
    if (_isKnownGood(tokenKey, now)) {
      return AuthTicket._(request, tokenKey, counted: false);
    }
    final key = request.client.key;
    final failures = _failures.current(key, now)?.count ?? 0;
    final running = _inFlight[key] ?? 0;
    if (failures + running >= config.authFailureLimit.count) {
      _fail(request.client, now);
      return null;
    }
    _inFlight[key] = running + 1;
    return AuthTicket._(request, tokenKey, counted: true);
  }

  /// Records the result of the lookup of [ticket]. A valid token becomes
  /// known-good for the bot window, counted from now (M9-AC11). An invalid
  /// one is a failure of the client IP.
  void endAuth(AuthTicket ticket, {required bool authenticated}) {
    final now = _clock();
    abortAuth(ticket);
    if (authenticated) {
      _goodTokens.restart(ticket._tokenKey, now);
    } else {
      _fail(ticket.request.client, now);
    }
  }

  /// Releases [ticket] when the lookup failed with an error, such as a
  /// database error. It is not a failure of the client IP.
  void abortAuth(AuthTicket ticket) {
    if (!ticket.counted) return;
    final key = ticket.request.client.key;
    final running = (_inFlight[key] ?? 1) - 1;
    if (running > 0) {
      _inFlight[key] = running;
    } else {
      _inFlight.remove(key);
    }
  }

  /// Marks [token] known-good for the bot window, counted from now.
  void markAuthenticated(String token) =>
      _goodTokens.restart(hashToken(token), _clock());

  bool _isKnownGood(String tokenKey, DateTime now) =>
      _goodTokens.current(tokenKey, now) != null;

  void _fail(ClientAddress client, DateTime now) {
    _failures.touch(client.key, now).count += 1;
    _signal(client.key, 'auth_failure', now);
    _logScoreOf(client, now);
  }

  void _logScoreOf(ClientAddress client, DateTime now) {
    final bot = _bots.current(client.key, now);
    if (bot != null) _logScore(client, bot);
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
    final signals = bot.signals ??= {};
    signals[name] = (signals[name] ?? 0) + 1;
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

  /// The bot signals, in the bot table only.
  Map<String, int>? signals;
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

  _Window touch(String key, DateTime now) =>
      current(key, now) ?? _insert(key, now);

  /// Starts a new window for [key] now, even when one is running.
  _Window restart(String key, DateTime now) {
    _windows.remove(key);
    return _insert(key, now);
  }

  _Window _insert(String key, DateTime now) {
    // The oldest windows are first, so expired ones are at the front. This
    // costs nothing per request on average, also when the table is full.
    while (_windows.isNotEmpty && _expired(_windows.values.first, now)) {
      _windows.remove(_windows.keys.first);
    }
    while (_windows.length >= maxKeys) {
      _windows.remove(_windows.keys.first);
    }
    return _windows[key] = _Window(now);
  }

  bool _expired(_Window w, DateTime now) => !now.isBefore(w.start.add(window));
}
