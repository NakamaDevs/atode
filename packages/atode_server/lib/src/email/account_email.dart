import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import '../passkeys/passkeys.dart';
import '../passkeys/webauthn.dart' show base64UrlNoPad;
import 'email_config.dart';

/// How long the link of an address check works (GH55-AC3).
const checkLifetime = Duration(minutes: 60);

/// How long a recovery link works (GH55-AC9).
const recoveryLifetime = Duration(minutes: 20);

/// The most messages for one account in [accountWindow] (GH55-AC11).
const accountEmailLimit = 3;
const accountWindow = Duration(hours: 1);

/// The note of the invite of a recovery link. A new link cancels the
/// unused invites with this note (GH55-AC10).
const recoveryNote = 'email recovery';

/// An email call that the server refuses. [code] is a fixed word for the
/// client. It never holds a value of the request.
final class EmailRefused implements Exception {
  const EmailRefused(this.code);

  final String code;

  @override
  String toString() => 'EmailRefused: $code';
}

/// The recovery email of an account, and the codes of the two links
/// (GH-55). It sends nothing: the caller sends the code that it gets.
class AccountEmail {
  AccountEmail(
    this._session, {
    required this.dailyMax,
    Random? random,
    void Function(String message)? warn,
  }) : _random = random ?? Random.secure(),
       _warn = warn; // ignore: prefer_initializing_formals

  final Session _session;

  /// The most messages of the server in 24 hours (GH55-AC13).
  final int dailyMax;
  final Random _random;
  final void Function(String message)? _warn;

  /// The verified address of [accountId] and the address that waits for
  /// its check. Each can be null.
  Future<({String? email, String? pending})> status(
    UuidValue accountId, {
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final account = await AccountRow.db.findById(_session, accountId);
    final waiting = await EmailVerificationRow.db.findFirstRow(
      _session,
      where: (t) => t.accountId.equals(accountId),
    );
    return (
      email: account?.email,
      pending: waiting != null && waiting.expiresAt.isAfter(time)
          ? waiting.email
          : null,
    );
  }

  /// Stores [typed] as the address that waits, and returns the code of
  /// its check link (GH55-AC1). Only the hash of the code is stored.
  ///
  /// Throws [EmailRefused] with `bad_email` for a text that is not an
  /// address, and with `too_many_emails` at a limit.
  Future<String> startCheck(
    UuidValue accountId,
    String typed, {
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final email = cleanEmail(typed);
    if (email == null) throw const EmailRefused('bad_email');
    final code = _code();
    final allowed = await _session.db.transaction((transaction) async {
      if (!await _takeSlot(accountId, 'verify', time, transaction)) {
        return false;
      }
      await EmailVerificationRow.db.deleteWhere(
        _session,
        where: (t) => t.accountId.equals(accountId),
        transaction: transaction,
      );
      await EmailVerificationRow.db.insertRow(
        _session,
        EmailVerificationRow(
          accountId: accountId,
          email: email,
          codeHash: hashToken(code),
          createdAt: time,
          expiresAt: time.add(checkLifetime),
        ),
        transaction: transaction,
      );
      return true;
    });
    if (!allowed) throw const EmailRefused('too_many_emails');
    return code;
  }

  /// Makes the address of the check [code] the address of its account
  /// (GH55-AC3). The code works one time.
  ///
  /// Throws [EmailRefused] with `email_invalid` for an unknown, used, or
  /// late code, and for an address that another account has (GH55-AC4).
  Future<void> verify(String code, {DateTime? now}) async {
    final time = now ?? DateTime.now().toUtc();
    // A refusal must not roll back the delete of the code, so the
    // transaction ends in the normal way and the refusal comes after it.
    final done = await _session.db.transaction((transaction) async {
      final rows = await EmailVerificationRow.db.deleteWhere(
        _session,
        where: (t) => t.codeHash.equals(hashToken(code)),
        transaction: transaction,
      );
      final row = rows.firstOrNull;
      if (row == null || !row.expiresAt.isAfter(time)) return false;
      // The unique index stops a race: then the transaction fails.
      final taken = await AccountRow.db.findFirstRow(
        _session,
        where: (t) => t.email.equals(row.email) & t.id.notEquals(row.accountId),
        transaction: transaction,
      );
      if (taken != null) return false;
      final changed = await _session.db.unsafeExecute(
        'UPDATE account SET email = @email, "emailVerifiedAt" = @now '
        'WHERE id = @id::uuid',
        parameters: QueryParameters.named({
          'email': row.email,
          'now': time,
          'id': row.accountId.uuid,
        }),
        transaction: transaction,
      );
      return changed == 1;
    });
    if (!done) throw const EmailRefused('email_invalid');
  }

  /// Deletes the address of [accountId] and the address that waits
  /// (GH55-AC5).
  Future<void> remove(UuidValue accountId) =>
      _session.db.transaction((transaction) async {
        await _session.db.unsafeExecute(
          'UPDATE account SET email = NULL, "emailVerifiedAt" = NULL '
          'WHERE id = @id::uuid',
          parameters: QueryParameters.named({'id': accountId.uuid}),
          transaction: transaction,
        );
        await EmailVerificationRow.db.deleteWhere(
          _session,
          where: (t) => t.accountId.equals(accountId),
          transaction: transaction,
        );
      });

  /// Makes a recovery link for the account with the verified address
  /// [typed], and returns its address and the code of the link
  /// (GH55-AC7). Returns null when no account has the address, and at a
  /// limit (GH55-AC8, AC11, AC13).
  ///
  /// The code is the code of a recovery invite for that account, with a
  /// life of [recoveryLifetime]. The older unused links of the account
  /// stop working (GH55-AC10).
  Future<String?> startRecovery(String typed, {DateTime? now}) async =>
      (await recoveryFor(typed, now: now))?.code;

  /// As [startRecovery], with the address to send to.
  Future<({String email, String code})?> recoveryFor(
    String typed, {
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final email = cleanEmail(typed);
    if (email == null) return null;
    final account = await AccountRow.db.findFirstRow(
      _session,
      where: (t) => t.email.equals(email),
    );
    final accountId = account?.id;
    if (accountId == null) return null;
    final allowed = await _session.db.transaction((transaction) async {
      if (!await _takeSlot(accountId, 'recover', time, transaction)) {
        return false;
      }
      await _session.db.unsafeExecute(
        'UPDATE invite SET "canceledAt" = @now '
        'WHERE "accountId" = @id::uuid AND note = @note '
        'AND "usedAt" IS NULL AND "canceledAt" IS NULL',
        parameters: QueryParameters.named({
          'now': time,
          'id': accountId.uuid,
          'note': recoveryNote,
        }),
        transaction: transaction,
      );
      return true;
    });
    if (!allowed) return null;
    final made = await Passkeys(_session, random: _random).createInvite(
      note: recoveryNote,
      accountId: accountId,
      lifetime: recoveryLifetime,
      now: time,
    );
    return (email: email, code: made.code);
  }

  /// Counts one message of [kind] for [accountId], or returns false at a
  /// limit. The lock on the account keeps two calls from each taking the
  /// last slot.
  Future<bool> _takeSlot(
    UuidValue accountId,
    String kind,
    DateTime time,
    Transaction transaction,
  ) async {
    final rows = await _session.db.unsafeQuery(
      'SELECT 1 FROM account WHERE id = @id::uuid FOR UPDATE',
      parameters: QueryParameters.named({'id': accountId.uuid}),
      transaction: transaction,
    );
    if (rows.isEmpty) return false;
    final recent = await EmailSendRow.db.count(
      _session,
      where: (t) =>
          t.accountId.equals(accountId) &
          (t.createdAt > time.subtract(accountWindow)),
      transaction: transaction,
    );
    if (recent >= accountEmailLimit) return false;
    final day = await EmailSendRow.db.count(
      _session,
      where: (t) => t.createdAt > time.subtract(const Duration(hours: 24)),
      transaction: transaction,
    );
    if (day >= dailyMax) {
      _warn?.call(
        'Email not sent: the server is at its daily limit of $dailyMax '
        'messages.',
      );
      return false;
    }
    await EmailSendRow.db.insertRow(
      _session,
      EmailSendRow(accountId: accountId, kind: kind, createdAt: time),
      transaction: transaction,
    );
    return true;
  }

  String _code() =>
      base64UrlNoPad([for (var i = 0; i < 32; i++) _random.nextInt(256)]);
}
