import 'dart:async';
import 'dart:io';

import 'package:serverpod/serverpod.dart';

import 'src/mirror/mirror_mode.dart';
import 'src/mirror/mirror_postgres.dart';
import 'src/accounts/accounts.dart';
import 'src/accounts/bootstrap.dart';
import 'src/accounts/cleanup.dart';
import 'src/accounts/device_sessions.dart';
import 'src/admin/admin_config.dart';
import 'src/admin/admin_server.dart';
import 'src/auth/api_token.dart';
import 'src/auth/github_sign_in.dart';
import 'src/auth/public_origin.dart';
import 'src/auth/token.dart';
import 'src/email/email_config.dart';
import 'src/email/email_routes.dart';
import 'src/email/email_sender.dart';
import 'src/exports/account_exports.dart';
import 'src/exports/export_route.dart';
import 'src/generated/endpoints.dart';
import 'src/generated/protocol.dart';
import 'src/handoff/client_registry.dart';
import 'src/handoff/metadata_fetcher.dart';
import 'src/handoff/sign_in_routes.dart';
import 'src/passkeys/passkey_config.dart';
import 'src/guard/guard_config.dart';
import 'src/guard/guard_middleware.dart';
import 'src/guard/request_guard.dart';
import 'src/links/client_versions.dart';
import 'src/links/link_quota.dart';
import 'src/mcp/mcp_config.dart';
import 'src/mcp/mcp_route.dart';
import 'src/telemetry/sentry_local.dart';
import 'src/telemetry/tracing.dart';
import 'src/web/gzip_answers.dart';
import 'src/web/legacy_host.dart';
import 'src/web/loopback_only.dart';
import 'src/web/privacy_page.dart';
import 'src/web/web_files.dart';

export 'src/auth/github_sign_in.dart' show GitHubSignInConfig;
export 'src/auth/public_origin.dart';
export 'src/telemetry/tracing.dart' show Span, Tracer;

/// Builds the Atode server from command line [args].
///
/// Throws [StateError] when the legacy `atodeApiToken` password is set but
/// unusable, or set without the owner of the M7 data (M8-AC18), or when an
/// M9 limit or the link limit is bad (M9-AC6, GH40-AC1).
Serverpod buildServer(List<String> args) =>
    _build(args, Platform.environment).pod;

/// Builds and starts the Atode server, then moves the M7 data to the owner
/// (M8-AC17). [environment] defaults to the process environment.
///
/// GitHub sign-in reads its settings from the passwords and [environment]
/// (M8-AC12). Tests pass [signInConfig] to use a stub GitHub, and
/// [signInWarning] to read the sign-in failure lines.
///
/// With a `webServer` section in the config, the admin site runs on that
/// port (#13). Its sign-in reads the "Atode Admin" OAuth App and the admin
/// list (GH13-AC5, GH13-AC20). Tests pass [adminSignInConfig].
///
/// The M9 rate limits and bot score read their settings from [environment]
/// too. They write one JSON line for each event to [guardLog], standard
/// output by default.
///
/// The link limit comes from `ATODE_MAX_LINKS_PER_ACCOUNT` in [environment]
/// (GH40-AC1). The server writes its `link_count` and `link_quota_refused`
/// lines to [quotaLog], standard output by default. It writes the
/// `link_count` lines at start and then once each [linkCountInterval]
/// (GH40-AC14).
///
/// The web app comes from the directory in `ATODE_WEB_DIR`, by default `web`
/// in the working directory (M10-AC16).
///
/// The recovery email reads its sender from the passwords and
/// [environment] (GH55-AC14). With no sender settings, email is off. Tests
/// pass [emailSender] to read the messages.
///
/// In the development run mode, with an OTLP endpoint on this machine in
/// [environment], the server sends one trace span for each request
/// (GH35-AC6). In every other case it does not trace (GH35-AC10). Tests
/// pass [tracer] to read the spans.
///
/// In the development run mode, with `ATODE_SENTRY_LOCAL=1` in
/// [environment], the server posts each exception to `sentry local` on this
/// machine, and the web app may connect to it (GH36-AC4, AC10). Tests pass
/// [sentryLocal] to turn this on in the test run mode.
Future<Serverpod> startServer(
  List<String> args, {
  Map<String, String>? environment,
  GitHubSignInConfig Function(Uri publicOrigin)? signInConfig,
  GitHubSignInConfig Function(Uri adminOrigin)? adminSignInConfig,
  int adminPageSize = adminPageSize,
  void Function(String line)? adminLog,
  void Function(String message)? signInWarning,
  void Function(String line)? guardLog,
  void Function(String line)? quotaLog,
  EmailSender? emailSender,
  MetadataFetcher? metadataFetcher,
  Tracer? tracer,
  SentryLocalConfig? sentryLocal,
}) async {
  final env = environment ?? Platform.environment;
  // A wrong value stops the start before anything binds (GH-86).
  final mirror = readMirrorMode(env);
  final (:pod, :legacyToken, :owner, :errors) = _build(
    args,
    env,
    guardLog: guardLog,
    quotaLog: quotaLog,
    tracer: tracer,
    sentryLocal: sentryLocal,
  );
  // Read the settings now, so a bad one stops the server at start.
  readSignInConfig(
    pod.getPassword,
    env,
    runMode: pod.runMode,
    publicOrigin: Uri.parse('http://localhost'),
  );
  // The passkey settings and the extension IDs too (GH53-AC10, AC19).
  // A test server learns its port at start, so it has no origin yet.
  checkPasskeySettings(
    env,
    publicOrigin: pod.config.apiServer.publicPort == 0
        ? null
        : publicOrigin(pod),
  );
  final registry = ClientRegistry.fromEnvironment(env);
  // The remote MCP endpoint and its authorization (GH-51).
  final mcp = readMcpSettings(env, fetcher: metadataFetcher);
  stderr.writeln(mcp == null ? 'Remote MCP: off.' : 'Remote MCP: on.');
  // The email settings too: a half-set sender stops the server (GH55-AC14).
  final emailConfig = readEmailConfig(
    pod.getPassword,
    env,
    runMode: pod.runMode,
  );
  final emailDailyMax = readEmailDailyMax(env);
  stderr.writeln(
    emailSender != null || emailConfig != null
        ? 'Recovery email: on.'
        : 'Recovery email: off. The sender settings are not set.',
  );
  // A stub GitHub signs anybody in, so only this computer may reach a
  // server that uses one (GH48-AC14). Serverpod binds every interface.
  final localOnly = usesStubGitHub(env);
  if (localOnly) pod.server.addMiddleware(loopbackOnly());
  // gzip for each answer that gains from it, when the client asks for it
  // (GH-79). It is the outer layer, so it covers every answer below.
  pod.server.addMiddleware(gzipAnswers());
  pod.server.addMiddleware(
    gitHubSignIn(
      pod,
      () {
        final origin = publicOrigin(pod);
        return signInConfig?.call(origin) ??
            readSignInConfig(
              pod.getPassword,
              env,
              runMode: pod.runMode,
              publicOrigin: origin,
            );
      },
      warn: signInWarning,
      // A GitHub sign-in for a native client, and "Add GitHub sign-in" of
      // a passkey account (GH53-AC16, AC23).
      branches: {handoffBranch: handoffSignIn(pod), linkBranch: linkGitHub()},
      returnPages: publicReturnPages,
    ),
  );
  // Passkeys, the browser hand-off of native clients, and the well-known
  // files (GH-53).
  pod.server.addMiddleware(
    signInRoutes(
      pod,
      config: () => readPasskeyConfig(env, publicOrigin: publicOrigin(pod)),
      registry: registry,
      mcp: mcp,
      warn: signInWarning,
    ),
  );
  // The remote MCP endpoint (GH-51).
  if (mcp != null) pod.server.addMiddleware(mcpRoute(pod));
  // The recovery email of an account and the two links (GH-55).
  pod.server.addMiddleware(
    emailRoutes(
      pod,
      sender: () =>
          emailSender ??
          (emailConfig == null ? null : CloudflareEmailSender(emailConfig)),
      dailyMax: emailDailyMax,
      warn: signInWarning,
    ),
  );
  // The session cookie of a person who uses the web app goes out again
  // (GH54-AC21).
  pod.server.addMiddleware(renewSessionCookie());
  // The download of the data of an account (GH-106).
  pod.server.addMiddleware(exportRoute(pod));
  // The privacy policy, with no sign-in and no web app build (GH84-AC8).
  pod.server.addMiddleware(privacyPage());
  // The built web app, on the same origin as the API (M10-AC1 to AC5).
  final webDir = env[webDirVariable] ?? 'web';
  final webFiles = WebFiles.load(webDir);
  stderr.writeln(describeWebApp(webDir, webFiles));
  pod.server.addMiddleware(webApp(webFiles, policy: webAppPolicy(errors)));

  // The admin site on the web server's port (#13). A bad admin list stops
  // the server here (GH13-AC5).
  if (pod.config.webServer != null) {
    readAdminIds(env);
    final adminDir = env[adminDirVariable] ?? 'admin';
    final adminFiles = WebFiles.load(adminDir);
    stderr.writeln(describeWebApp(adminDir, adminFiles, name: 'Admin app'));
    addAdminServer(
      pod,
      signIn: () {
        final origin = adminOrigin(pod);
        return adminSignInConfig?.call(origin) ??
            readAdminSignInConfig(
              pod.getPassword,
              env,
              runMode: pod.runMode,
              adminOrigin: origin,
            );
      },
      files: adminFiles,
      warn: signInWarning,
      pageSize: adminPageSize,
      log: adminLog,
      guard: localOnly ? loopbackOnly() : null,
    );
  }

  // A mirror waits for the promotion of its database before Serverpod
  // applies migrations or binds a port (GH86-AC1, GH86-AC3).
  if (mirror) {
    final read = postgresMirrorState(pod.config.database!);
    pod.server.addMiddleware(mirrorStatus(read));
    final gate = await MirrorGate.start(
      read: read,
      port: pod.config.apiServer.port,
      log: stderr.writeln,
    );
    await gate.promoted;
  }

  await pod.start();
  AccountExports.current = await AccountExports.open(
    pod.server.port,
    () => pod.createSession(enableLogging: false),
  );
  final session = await pod.createSession(enableLogging: false);
  try {
    await bootstrapOwner(session, legacyToken: legacyToken, owner: owner);
  } finally {
    await session.close();
  }
  final quota = LinkQuota.current;
  await _logLinkCounts(pod, quota);
  repeatLinkCounts(() => _logLinkCounts(pod, quota), quota);
  // Idle and revoked rows go at start and then once a day (GH54-AC17). The
  // timer stops with the timer of the link counts.
  await runCleanup(pod);
  repeatLinkCounts(() => runCleanup(pod), quota, interval: cleanupInterval);
  return pod;
}

/// Runs [count] once each [interval] while [quota] is the limit in use, and
/// returns the timer (GH40-AC14). A later server start sets a new
/// [LinkQuota.current]; the timer of the earlier server then stops, so it
/// never writes to the log of the later one.
Timer repeatLinkCounts(
  Future<void> Function() count,
  LinkQuota quota, {
  Duration interval = linkCountInterval,
}) => Timer.periodic(interval, (timer) {
  if (identical(LinkQuota.current, quota)) {
    unawaited(count());
  } else {
    timer.cancel();
  }
});

/// How often the server writes the `link_count` lines (GH40-AC14).
const linkCountInterval = Duration(hours: 24);

/// Writes the `link_count` lines. A failure, such as a server that has
/// stopped, writes one line to standard error and nothing more.
Future<void> _logLinkCounts(Serverpod pod, LinkQuota quota) async {
  try {
    final session = await pod.createSession(enableLogging: false);
    try {
      await logLinkCounts(session, quota);
    } finally {
      await session.close();
    }
  } on Object catch (error) {
    stderr.writeln('WARNING Could not count the links: ${error.runtimeType}');
  }
}

({Serverpod pod, String? legacyToken, Owner? owner, SentryLocalConfig? errors})
_build(
  List<String> args,
  Map<String, String> environment, {
  void Function(String line)? guardLog,
  void Function(String line)? quotaLog,
  Tracer? tracer,
  SentryLocalConfig? sentryLocal,
}) {
  // Read the limit first, so a bad one stops the server at start.
  LinkQuota.current = LinkQuota(
    maxLinks: readMaxLinks(environment),
    log: quotaLog,
  );
  ClientVersions.current = readMinClientVersions(environment);
  final guard = RequestGuard(
    GuardConfig.fromEnvironment(environment),
    log: guardLog,
  );
  final errorHandler = _ForwardingHandler();
  final pod = Serverpod(
    args,
    Protocol(),
    Endpoints(),
    authenticationHandler: (session, token) =>
        _guardedAuthenticate(guard, session, token),
    experimentalFeatures: ExperimentalFeatures(
      diagnosticEventHandlers: [errorHandler],
    ),
  );
  // Development errors for sentry local (GH36-AC4). The run mode is known
  // only now, so the handler gets its reporter after the pod exists.
  // Production and the tests get no reporter.
  final errors =
      sentryLocal ??
      SentryLocalConfig.fromEnvironment(
        environment,
        runMode: pod.runMode,
        warn: stderr.writeln,
      );
  if (errors != null) {
    errorHandler.target = SentryLocalReporter(errors);
    stderr.writeln('Errors: Sentry envelopes to ${errors.origin}.');
  }
  // Development traces sit outside every other middleware, so a span also
  // covers a redirect and a refusal of the guard (GH35-AC6). Production and
  // the tests get no tracer and no middleware (GH35-AC10).
  final config = tracer == null
      ? TraceConfig.fromEnvironment(
          environment,
          runMode: pod.runMode,
          warn: stderr.writeln,
        )
      : null;
  final traces =
      tracer ?? (config == null ? null : Tracer(otlpHttpExport(config)));
  if (traces != null) {
    pod.server.addMiddleware(traceRequests(traces));
    if (config != null) {
      stderr.writeln('Traces: OTLP http/json to ${config.endpoint.origin}.');
    }
  }
  // An old public name sends browser paths to the public origin before the
  // guard counts them (GH-31). It does nothing with no ATODE_LEGACY_HOSTS.
  pod.server.addMiddleware(
    legacyHostRedirect(
      parseLegacyHosts(environment[legacyHostsVariable]),
      () => publicOrigin(pod),
    ),
  );
  // The guard then sees every other request, sign-in included (M9).
  pod.server.addMiddleware(requestGuard(guard));
  final legacyToken = readLegacyToken(pod.getPassword, runMode: pod.runMode);
  final owner = readOwner(
    environment,
    legacyToken: legacyToken,
    runMode: pod.runMode,
  );
  return (pod: pod, legacyToken: legacyToken, owner: owner, errors: errors);
}

/// A diagnostic handler that passes each event to [target], if it is set.
final class _ForwardingHandler implements DiagnosticEventHandler {
  DiagnosticEventHandler? target;

  @override
  void handleEvent(
    DiagnosticEvent event, {
    required OriginSpace space,
    required DiagnosticEventContext context,
  }) => target?.handleEvent(event, space: space, context: context);
}

/// Looks up [token] inside the M9 failure limit (M9-AC10, AC11). Every token
/// lookup comes here, whatever carried the token, so each one counts for the
/// client IP of the request that the M9 middleware is guarding. A lookup with
/// no guarded request, such as one from a test session, is not counted.
Future<AuthenticationInfo?> _guardedAuthenticate(
  RequestGuard guard,
  Session session,
  String token,
) async {
  final request = currentGuardRequest();
  if (request == null) return _authenticate(session, token);
  final ticket = guard.beginAuth(request, token);
  if (ticket == null) return null;
  final AuthenticationInfo? info;
  try {
    info = await _authenticate(session, token);
  } catch (_) {
    guard.abortAuth(ticket);
    rethrow;
  }
  guard.endAuth(ticket, authenticated: info != null);
  return info;
}

/// Finds the account and client of a bearer token (M8-AC4, AC5). The
/// account id is the user identifier, and the client id is the auth id.
Future<AuthenticationInfo?> _authenticate(Session session, String token) async {
  // An access token of a device session, or an `atode_` token (GH54-AC3).
  // A refresh token is in neither table, so it is never a bearer token.
  // The whole format decides: a token from before GH-54 can start with
  // the prefix of an access token.
  final owner = looksLikeAccessToken(token)
      ? await DeviceSessions(session).authenticate(token)
      : await Accounts(session).authenticateToken(token);
  if (owner == null) return null;
  // The only place where Serverpod gives the endpoint and method names of
  // a call. It names the trace span of the request. The method name comes
  // from the client, so it must be a real method, and the token must be
  // good: no text from a stranger goes into a span (GH35-AC6).
  final span = currentSpan();
  if (span != null && session is MethodCallSession) {
    final connector = session.serverpod.endpoints.getConnectorByName(
      session.endpoint,
    );
    if (connector?.methodConnectors.containsKey(session.method) ?? false) {
      span.nameCall(session.endpoint, session.method);
    }
  }
  return AuthenticationInfo(
    owner.accountId.uuid,
    const {},
    authId: owner.clientId.uuid,
  );
}

/// Starts the Atode server.
Future<void> run(List<String> args) async {
  await startServer(args);
}
