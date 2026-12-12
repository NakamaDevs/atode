import 'package:atode_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// Deletes every link, so each test starts from an empty feed.
Future<void> resetLinks(Serverpod pod) async {
  final session = await pod.createSession();
  try {
    await LinkRow.db.deleteWhere(session, where: (t) => t.id.notEquals(null));
  } finally {
    await session.close();
  }
}

/// Deletes every link and account, with their clients, tokens, sessions,
/// passkeys, invites, email rows, and pending sign-ins.
Future<void> resetAccounts(Serverpod pod) async {
  await resetLinks(pod);
  final session = await pod.createSession();
  try {
    await AccountRow.db.deleteWhere(
      session,
      where: (t) => t.id.notEquals(null),
    );
    // The rows of GH-53 that have no account, or outlive it.
    for (final table in ['auth_challenge', 'authorization_request', 'invite']) {
      await session.db.unsafeExecute('DELETE FROM $table');
    }
  } finally {
    await session.close();
  }
}
