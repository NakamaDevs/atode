import 'dart:async';
import 'dart:math';

import 'package:atode_client/atode_client.dart'
    show
        HandoffClients,
        HandoffException,
        HandoffFailure,
        HandoffRequest,
        PostForm;

import 'sign_in.dart';

/// How long `atode login` waits for the browser (GH34-AC4).
const browserSignInTimeout = Duration(minutes: 5);

/// One request that the browser sent to the loopback listener.
abstract interface class LoopbackRequest {
  /// The path and the query of the request.
  Uri get uri;

  /// Answers with [status] and the plain text [text], and ends the
  /// request.
  Future<void> answer(int status, String text);
}

/// A listener on `127.0.0.1` on a free port, for the redirect of the
/// browser (RFC 8252 section 7.3).
abstract interface class LoopbackListener {
  int get port;

  /// The requests, in the order of their arrival.
  Stream<LoopbackRequest> get requests;

  Future<void> close();
}

/// Sign-in in the browser (GH34-AC3, GH53-AC25): the CLI listens on
/// `127.0.0.1`, opens the sign-in page of the server, and trades the
/// one-time code of the redirect for a device session. The person pastes
/// nothing, and the CLI never sees a passkey.
final class BrowserSignIn implements SignIn {
  BrowserSignIn({
    required this.listen,
    required this.openUrl,
    required this.post,
    required this.label,
    this.clientId = HandoffClients.cli,
    this.installationId,
    this.note,
    this.timeout = browserSignInTimeout,
    this.random,
  });

  /// Starts the listener.
  final Future<LoopbackListener> Function() listen;

  /// Opens a URL in the browser of the person. With null, the sign-in
  /// prints the address and the person opens it (`--no-browser`).
  final Future<void> Function(String url)? openUrl;

  final PostForm post;

  /// The name of this device in the device list.
  final String label;
  final String clientId;

  /// Makes a second sign-in of this profile reuse its entry in the device
  /// list (GH53-AC27).
  final String? installationId;

  /// Prints a line for the person, on standard error.
  final void Function(String line)? note;

  final Duration timeout;
  final Random? random;

  @override
  Future<SignedIn> signIn(String serverUrl) async {
    final LoopbackListener listener;
    try {
      listener = await listen();
    } on Object {
      throw const SignInException(
        'Sign-in failed: this computer did not open a port on 127.0.0.1. '
        'Use "atode login --token".',
      );
    }
    try {
      final request = HandoffRequest.create(
        serverUrl: serverUrl,
        clientId: clientId,
        redirectUri: 'http://127.0.0.1:${listener.port}/callback',
        label: label,
        installationId: installationId,
        random: random,
      );
      // The URL holds the state and the challenge, and no secret that
      // works alone. The person can open it by hand.
      final open = openUrl;
      if (open == null) {
        note?.call(
          'Open this address in a browser on this computer to sign in:\n'
          '${request.authorizeUrl}',
        );
      } else {
        note?.call('Opening the browser to sign in on $serverUrl');
        try {
          await open('${request.authorizeUrl}');
        } on Object {
          note?.call(
            'The browser did not open. Open this address:\n'
            '${request.authorizeUrl}',
          );
        }
      }
      final code = await _code(listener, request);
      try {
        final result = await request.exchange(code, post);
        return SignedIn(serverUrl: serverUrl, credential: result.credential);
      } on HandoffException catch (error) {
        throw _failure(error);
      }
    } finally {
      await listener.close();
    }
  }

  /// Waits for the redirect, and returns its code. Any other path gets
  /// 404, and the wait goes on (GH34-AC4).
  Future<String> _code(LoopbackListener listener, HandoffRequest request) {
    final done = Completer<String>();
    late final StreamSubscription<LoopbackRequest> subscription;
    final timer = Timer(timeout, () {
      if (done.isCompleted) return;
      done.completeError(
        SignInException(
          'Sign-in stopped: no answer came from the browser in '
          '${timeout.inMinutes} minutes.',
        ),
      );
    });
    // The first request on /callback ends the wait. The browser gets its
    // answer before the sign-in goes on, because the end of the sign-in
    // closes the listener.
    var answered = false;
    Future<void> answer(
      LoopbackRequest incoming,
      int status,
      String text,
    ) async {
      try {
        await incoming.answer(status, text);
      } on Object {
        // The browser went away. The sign-in does not depend on it.
      }
    }

    subscription = listener.requests.listen((incoming) async {
      if (incoming.uri.path != '/callback' || answered) {
        await answer(incoming, 404, 'Not found.');
        return;
      }
      answered = true;
      try {
        final code = request.readRedirect(
          Uri.parse(request.redirectUri).replace(query: incoming.uri.query),
        );
        await answer(
          incoming,
          200,
          'Atode: the sign-in continues in the terminal. You can close '
          'this window.',
        );
        if (!done.isCompleted) done.complete(code);
      } on HandoffException catch (error) {
        await answer(
          incoming,
          400,
          'Atode: the sign-in did not work. Go back to the terminal.',
        );
        if (!done.isCompleted) done.completeError(_failure(error));
      }
    });
    return done.future.whenComplete(() async {
      timer.cancel();
      await subscription.cancel();
    });
  }

  SignInException _failure(HandoffException error) => switch (error.failure) {
    HandoffFailure.denied => const SignInException(
      'Sign-in was denied, or this account is not invited.',
    ),
    HandoffFailure.failed => const SignInException(
      'Sign-in failed: the answer of the browser was not valid. Run '
      '"atode login" again.',
    ),
    HandoffFailure.network => const SignInException(
      'Sign-in failed: could not reach the server.',
      network: true,
    ),
  };
}
