import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:atode_cli/atode_cli.dart';
import 'package:test/test.dart';

final class FakeRequest implements LoopbackRequest {
  FakeRequest(String pathAndQuery) : uri = Uri.parse(pathAndQuery);

  @override
  final Uri uri;
  int? status;
  String? text;

  @override
  Future<void> answer(int status, String text) async {
    this.status = status;
    this.text = text;
  }
}

final class FakeListener implements LoopbackListener {
  final controller = StreamController<LoopbackRequest>();
  var closed = false;

  @override
  int get port => 49152;

  @override
  Stream<LoopbackRequest> get requests => controller.stream;

  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

void main() {
  const server = 'https://atode.example/';
  final refresh = 'atode_rt_${'a' * 32}${'B' * 43}';

  late FakeListener listener;
  late List<String> opened;
  late List<String> notes;
  late List<Map<String, String>> posts;
  late ({int status, String body}) answer;
  Object? openError;

  setUp(() {
    listener = FakeListener();
    opened = [];
    notes = [];
    posts = [];
    openError = null;
    answer = (
      status: 200,
      body: jsonEncode({
        'access_token': 'atode_at_access',
        'refresh_token': refresh,
        'token_type': 'Bearer',
        'expires_in': 3600,
        'account_name': 'Ada',
      }),
    );
  });

  BrowserSignIn signIn({Duration timeout = const Duration(seconds: 5)}) =>
      BrowserSignIn(
        listen: () async => listener,
        openUrl: (url) async {
          opened.add(url);
          if (openError != null) throw openError!;
        },
        post: (url, form) async {
          posts.add(form);
          return answer;
        },
        label: 'atode on test',
        installationId: 'installation-0001',
        note: notes.add,
        timeout: timeout,
        random: Random(3),
      );

  /// Starts the sign-in, and returns the authorize URL that it opened.
  Future<(Future<SignedIn>, Uri)> start({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final result = signIn(timeout: timeout).signIn(server);
    // An error must not be unhandled before the test looks at it.
    unawaited(result.then<void>((_) {}, onError: (_) {}));
    await pumpEventQueue();
    return (result, Uri.parse(opened.single));
  }

  String callback(Uri authorize, Map<String, String> parameters) => Uri(
    path: '/callback',
    queryParameters: {
      'state': authorize.queryParameters['state']!,
      'iss': 'https://atode.example',
      ...parameters,
    },
  ).toString();

  Matcher refused(String text, {bool network = false}) => throwsA(
    isA<SignInException>()
        .having((e) => e.message, 'message', contains(text))
        .having((e) => e.network, 'network', network),
  );

  test('GH34-AC3: opens the sign-in page with PKCE and the loopback '
      'redirect, and trades the code', () async {
    final (result, authorize) = await start();
    expect(authorize.origin, 'https://atode.example');
    expect(authorize.path, '/oauth/authorize');
    final query = authorize.queryParameters;
    expect(query['client_id'], 'atode-cli');
    expect(query['redirect_uri'], 'http://127.0.0.1:49152/callback');
    expect(query['code_challenge_method'], 'S256');
    expect(query['label'], 'atode on test');
    expect(query['installation_id'], 'installation-0001');

    final request = FakeRequest(callback(authorize, {'code': 'the-code'}));
    listener.controller.add(request);
    final signedIn = await result;
    expect(signedIn.serverUrl, server);
    expect(signedIn.credential.token, refresh);
    expect(signedIn.credential.accessToken, 'atode_at_access');
    expect(posts.single['code'], 'the-code');
    expect(posts.single['redirect_uri'], 'http://127.0.0.1:49152/callback');
    expect(request.status, 200);
    expect(request.text, contains('close this window'));
    expect(listener.closed, isTrue);
    // Nothing that the person sees holds a secret.
    expect(notes.join(), isNot(contains(posts.single['code_verifier']!)));
    expect(request.text, isNot(contains('atode_')));
  });

  test('GH34-AC4: another path gets 404, and the CLI keeps '
      'waiting', () async {
    final (result, authorize) = await start();
    final other = FakeRequest('/favicon.ico');
    final wrongPath = FakeRequest(
      callback(authorize, {'code': 'x'}).replaceFirst('/callback', '/other'),
    );
    listener.controller
      ..add(other)
      ..add(wrongPath);
    await pumpEventQueue();
    expect(other.status, 404);
    expect(wrongPath.status, 404);
    expect(posts, isEmpty);
    listener.controller.add(FakeRequest(callback(authorize, {'code': 'c'})));
    expect((await result).credential.token, refresh);
  });

  test('GH34-AC4: a wrong state stores nothing, and the CLI keeps '
      'waiting', () async {
    final (result, authorize) = await start();
    final wrong = FakeRequest(
      callback(authorize, {'code': 'c', 'state': 'other'}),
    );
    final none = FakeRequest('/callback');
    // A query that is not valid text.
    final broken = FakeRequest('/callback?state=%ff');
    listener.controller
      ..add(wrong)
      ..add(none)
      ..add(broken);
    await pumpEventQueue();
    expect([wrong.status, none.status, broken.status], [400, 400, 400]);
    expect(posts, isEmpty);
    expect(listener.closed, isFalse);
    listener.controller.add(FakeRequest(callback(authorize, {'code': 'c'})));
    expect((await result).credential.token, refresh);
  });

  test('GH34-AC4: the right state with another issuer stores '
      'nothing', () async {
    final (result, authorize) = await start();
    final request = FakeRequest(
      callback(authorize, {'code': 'c', 'iss': 'https://other.example'}),
    );
    listener.controller.add(request);
    await expectLater(result, refused('not valid'));
    expect(request.status, 400);
    expect(posts, isEmpty);
    expect(listener.closed, isTrue);
  });

  test('GH34-AC3: an opener that does not return does not stop the '
      'sign-in', () async {
    final never = Completer<void>();
    final method = BrowserSignIn(
      listen: () async => listener,
      openUrl: (url) {
        opened.add(url);
        return never.future;
      },
      post: (url, form) async => answer,
      label: 'x',
      note: notes.add,
      openTimeout: const Duration(milliseconds: 20),
    );
    final result = method.signIn(server);
    await pumpEventQueue();
    final authorize = Uri.parse(opened.single);
    // The redirect comes while the opener still runs.
    final request = FakeRequest(callback(authorize, {'code': 'c'}));
    listener.controller.add(request);
    await pumpEventQueue();
    expect(request.status, 200);
    expect((await result).credential.token, refresh);
    expect(notes.last, contains('$authorize'));
  });

  test('GH34-AC3: with nobody to read the address, a browser that does '
      'not open ends the sign-in', () async {
    final method = BrowserSignIn(
      listen: () async => listener,
      openUrl: (url) async => throw StateError('no browser'),
      post: (url, form) async => answer,
      label: 'x',
    );
    await expectLater(method.signIn(server), refused('--no-browser'));
    expect(listener.closed, isTrue);
  });

  test('GH34-AC4: a missing code, and an error parameter', () async {
    var (result, authorize) = await start();
    listener.controller.add(FakeRequest(callback(authorize, {})));
    await expectLater(result, refused('not valid'));

    listener = FakeListener();
    opened.clear();
    (result, authorize) = await start();
    listener.controller.add(
      FakeRequest(callback(authorize, {'error': 'access_denied'})),
    );
    await expectLater(result, refused('denied'));
    expect(posts, isEmpty);
  });

  test('GH34-AC4: with no callback the CLI stops the listener', () async {
    final (result, _) = await start(timeout: const Duration(milliseconds: 20));
    await expectLater(result, refused('no answer came'));
    expect(listener.closed, isTrue);
  });

  test('the default wait is 5 minutes', () {
    expect(browserSignInTimeout, const Duration(minutes: 5));
  });

  test('a code that the server refuses stores nothing', () async {
    answer = (status: 400, body: '{"error":"invalid_grant"}');
    final (result, authorize) = await start();
    listener.controller.add(FakeRequest(callback(authorize, {'code': 'c'})));
    await expectLater(result, refused('not valid'));
  });

  test('a server that does not answer is a network failure', () async {
    answer = (status: 503, body: '');
    final (result, authorize) = await start();
    listener.controller.add(FakeRequest(callback(authorize, {'code': 'c'})));
    await expectLater(result, refused('reach the server', network: true));
  });

  test('when the browser does not open, the CLI prints the address', () async {
    openError = StateError('no browser');
    final (result, authorize) = await start();
    expect(notes.last, contains('$authorize'));
    listener.controller.add(FakeRequest(callback(authorize, {'code': 'c'})));
    await result;
  });

  test('with no opener the CLI prints the address and waits', () async {
    final method = BrowserSignIn(
      listen: () async => listener,
      openUrl: null,
      post: (url, form) async => answer,
      label: 'x',
      note: notes.add,
    );
    final result = method.signIn(server);
    await pumpEventQueue();
    final authorize = Uri.parse(notes.single.split('\n').last);
    expect(notes.single, startsWith('Open this address in a browser'));
    listener.controller.add(FakeRequest(callback(authorize, {'code': 'c'})));
    expect((await result).credential.token, refresh);
  });

  test('with no port the CLI names the token sign-in', () async {
    final method = BrowserSignIn(
      listen: () async => throw StateError('no port'),
      openUrl: (_) async {},
      post: (_, _) async => answer,
      label: 'x',
    );
    await expectLater(method.signIn(server), refused('atode login --token'));
  });
}
