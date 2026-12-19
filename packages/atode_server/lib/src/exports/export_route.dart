import 'dart:io';
import 'dart:typed_data';

import 'package:serverpod/serverpod.dart';

import '../accounts/web_sessions.dart';
import '../auth/github_sign_in.dart' show sessionCookie;
import '../auth/http_tools.dart';
import '../auth/public_origin.dart';
import 'account_exports.dart';

/// The path of the download form on the page `/delete-account`.
const exportPath = '/account/export';

/// Sends the export file of the signed-in person (GH106-AC1). It is a POST
/// form, so the browser sends the `Origin` that the route checks, and the
/// browser writes the file to disk as it arrives.
///
/// An account with no file gets 404, whatever other accounts have
/// (GH106-AC2).
Middleware exportRoute(Serverpod pod) =>
    (next) => (request) async {
      if (request.url.path != exportPath) return next(request);
      if (request.method != Method.post) {
        return Response(HttpStatus.methodNotAllowed, headers: noStore());
      }
      Response refused(int status, String text) =>
          Response(status, body: Body.fromString(text), headers: noStore());
      final cookie = readCookie(request, sessionCookie);
      const signIn = 'Sign in to download your data.';
      if (cookie == null || originOf(request) != '${publicOrigin(pod)}') {
        return refused(HttpStatus.unauthorized, signIn);
      }
      final session = await pod.createSession(enableLogging: false);
      final UuidValue accountId;
      try {
        final row = await WebSessions(session).find(cookie);
        if (row == null) return refused(HttpStatus.unauthorized, signIn);
        accountId = row.accountId;
      } finally {
        await session.close();
      }
      final export = AccountExports.current.find(accountId);
      if (export == null) {
        return refused(HttpStatus.notFound, 'There is no export to download.');
      }
      return Response.ok(
        body: Body.fromDataStream(
          export.file.openRead().map(Uint8List.fromList),
          contentLength: export.bytes,
          mimeType: const MimeType('application', 'zip'),
        ),
        headers: noStore(
          more: {
            'content-disposition': 'attachment; filename="${export.name}"',
          },
        ),
      );
    };
