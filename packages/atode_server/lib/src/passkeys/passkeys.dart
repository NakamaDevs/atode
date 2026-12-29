import 'dart:math';

import 'package:serverpod/serverpod.dart';

import '../auth/token.dart';
import '../generated/protocol.dart';
import 'passkey_config.dart' show androidClientId;
import 'webauthn.dart';

/// How long a WebAuthn challenge works (GH53-AC9).
const challengeLifetime = Duration(minutes: 5);

/// How long an invite link works (GH53-AC12).
const inviteLifetime = Duration(days: 7);

/// The most passkeys of one account. A person has a few devices.
const maxPasskeys = 20;

/// The longest display name of an account and label of a passkey.
const maxDisplayNameLength = 64;
const maxPasskeyLabelLength = 100;

/// The 32 characters of a recovery code: no `I`, `O`, `0`, or `1`.
const recoveryAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// The number of characters of a recovery code: 100 bits (GH53-AC17).
const recoveryCodeLength = 20;

/// A passkey call that the server refuses. [code] is a fixed word for the
/// client, such as `invite_invalid`. It never holds a value of the
/// request.
final class PasskeyRefused implements Exception {
  const PasskeyRefused(this.code, {this.failure = true});

  final String code;

  /// Whether the refusal counts in the M9 failure limit: a wrong code or a
  /// wrong answer does, a bad name does not.
  final bool failure;

  @override
  String toString() => 'PasskeyRefused: $code';
}

/// What lets a person register a passkey.
sealed class RegistrationGrant {
  const RegistrationGrant();
}

/// A signed-in web session of [accountId] adds a passkey to that account.
final class SessionGrant extends RegistrationGrant {
  const SessionGrant(this.accountId);

  final UuidValue accountId;
}

/// An invite link. [displayName] names the new account.
final class InviteGrant extends RegistrationGrant {
  const InviteGrant(this.code, {this.displayName});

  final String code;
  final String? displayName;
}

/// The saved recovery code of an account.
final class RecoveryGrant extends RegistrationGrant {
  const RecoveryGrant(this.code);

  final String code;
}

/// The result of a registration.
typedef Registered = ({
  UuidValue accountId,

  /// True when the registration made the account.
  bool newAccount,

  /// A new recovery code to show one time, or null.
  String? recoveryCode,

  /// Whether the person is now signed in: after an invite or a recovery.
  bool signIn,
});

/// The result of a sign-in with a passkey.
typedef SignedIn = ({
  UuidValue accountId,

  /// The pending hand-off that the sign-in was for, or null.
  UuidValue? requestId,

  /// The app client that the challenge was for, or null (GH-22).
  String? clientId,
});

/// The app clients that may sign in with a passkey and get a device
/// session, with the default label of each (GH-22).
const appClients = {'atode-ios': 'iPhone app', 'atode-android': 'Android app'};

final _printableOrigin = RegExp(r'^[\x21-\x7e]{1,200}$');

/// A new invite. Show the code one time: only its hash is stored.
typedef NewInvite = ({InviteRow invite, String code});

/// Passkeys, invites, and recovery codes (GH-53).
class Passkeys {
  /// The registration and the sign-in need [relyingParty]. The other
  /// calls do not.
  Passkeys(
    this._session, {
    RelyingParty? relyingParty,
    Map<String, Set<String>> appOrigins = const {},
    Random? random,
    void Function(String message)? warn,
  }) : _relyingPartyOrNull = relyingParty,
       _appOrigins = appOrigins, // ignore: prefer_initializing_formals
       _random = random ?? Random.secure(),
       _warn = warn; // ignore: prefer_initializing_formals

  final Session _session;
  final RelyingParty? _relyingPartyOrNull;
  final Map<String, Set<String>> _appOrigins;
  RelyingParty get _relyingParty =>
      _relyingPartyOrNull ??
      (throw StateError('This call needs the relying party.'));
  final Random _random;
  final void Function(String message)? _warn;

  String _randomText(int bytes) =>
      base64UrlNoPad([for (var i = 0; i < bytes; i++) _random.nextInt(256)]);

  // ---------------------------------------------------------------------
  // Registration

  /// Makes the options of `navigator.credentials.create()` for [grant]
  /// (GH53-AC5), and stores the challenge.
  ///
  /// [requestId] binds the registration to a pending hand-off (GH110-AC5).
  ///
  /// Throws [PasskeyRefused] when the grant is not valid. Then nothing is
  /// stored.
  Future<Map<String, Object?>> registrationOptions(
    RegistrationGrant grant, {
    UuidValue? requestId,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final UuidValue? accountId;
    final String kind;
    String? grantHash;
    String? displayName;
    switch (grant) {
      case SessionGrant():
        kind = 'session';
        accountId = grant.accountId;
      case InviteGrant():
        kind = 'invite';
        grantHash = hashToken(grant.code);
        final invite = await _liveInvite(grantHash, time);
        if (invite == null) throw const PasskeyRefused('invite_invalid');
        accountId = invite.accountId;
        if (accountId == null) {
          displayName = _cleanName(grant.displayName, maxDisplayNameLength);
          if (displayName == null) {
            throw const PasskeyRefused('bad_name', failure: false);
          }
        }
      case RecoveryGrant():
        kind = 'recovery';
        grantHash = _recoveryHash(grant.code);
        final row = grantHash == null
            ? null
            : await RecoveryCodeRow.db.findFirstRow(
                _session,
                where: (t) => t.codeHash.equals(grantHash),
              );
        if (row == null) throw const PasskeyRefused('recovery_invalid');
        accountId = row.accountId;
    }

    final String userHandle;
    final String name;
    var exclude = const <PasskeyRow>[];
    if (accountId == null) {
      userHandle = _randomText(32);
      name = displayName!;
    } else {
      final account = await AccountRow.db.findById(_session, accountId);
      if (account == null) throw const PasskeyRefused('signed_out');
      userHandle = account.userHandle ?? await _giveUserHandle(account);
      name = account.displayName ?? account.githubLogin ?? 'Atode';
      exclude = await PasskeyRow.db.find(
        _session,
        where: (t) => t.accountId.equals(accountId),
      );
      if (exclude.length >= maxPasskeys) {
        throw const PasskeyRefused('too_many_passkeys', failure: false);
      }
    }

    final challenge = _randomText(32);
    await AuthChallengeRow.db.insertRow(
      _session,
      AuthChallengeRow(
        challengeHash: hashToken(challenge),
        purpose: 'register',
        grant: kind,
        grantHash: grantHash,
        accountId: accountId,
        userHandle: userHandle,
        displayName: displayName,
        requestId: requestId,
        createdAt: time,
      ),
    );
    return {
      'challenge': challenge,
      'rp': {'id': _relyingParty.id, 'name': 'Atode'},
      'user': {'id': userHandle, 'name': name, 'displayName': name},
      'pubKeyCredParams': [
        for (final algorithm in passkeyAlgorithms)
          {'type': 'public-key', 'alg': algorithm},
      ],
      'timeout': challengeLifetime.inMilliseconds,
      'attestation': 'none',
      'authenticatorSelection': {
        'residentKey': 'required',
        'requireResidentKey': true,
        'userVerification': 'required',
      },
      'excludeCredentials': [
        for (final passkey in exclude)
          {'type': 'public-key', 'id': passkey.credentialId},
      ],
    };
  }

  /// Checks the answer of `navigator.credentials.create()` and stores the
  /// passkey (GH53-AC6). An invite makes the account in the same
  /// transaction and is then used (GH53-AC11). A recovery code is replaced
  /// by a new one (GH53-AC17).
  ///
  /// Throws [PasskeyRefused]. Then nothing is stored, and the challenge no
  /// longer works.
  ///
  /// [sessionAccountId] is the account of the web session of the request.
  /// A challenge that a session got works only for that account, while
  /// the session lives.
  ///
  /// [requestId] is the pending hand-off of the request. It must be the
  /// one of the challenge, and null for a challenge with none
  /// (GH110-AC5).
  Future<Registered> register({
    required List<int> clientDataJson,
    required List<int> attestationObject,
    String? label,
    UuidValue? sessionAccountId,
    UuidValue? requestId,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    final cleanLabel = label == null || label.trim().isEmpty
        ? 'Passkey'
        : _cleanName(label, maxPasskeyLabelLength);
    if (cleanLabel == null) {
      throw const PasskeyRefused('bad_label', failure: false);
    }
    final NewCredential credential;
    final AuthChallengeRow challenge;
    try {
      final text = clientDataChallenge(clientDataJson);
      final found = await _takeChallenge(text, 'register', time);
      if (found == null) throw const WebAuthnRefused('unknown challenge');
      if (found.grant == 'session' && found.accountId != sessionAccountId) {
        // The end of a session ends what the session started.
        throw const WebAuthnRefused('the web session ended');
      }
      if (found.requestId != requestId) {
        throw const WebAuthnRefused('the challenge is of another hand-off');
      }
      challenge = found;
      credential = verifyRegistration(
        relyingParty: _relyingParty,
        challenge: text,
        clientDataJson: clientDataJson,
        attestationObject: attestationObject,
      );
    } on WebAuthnRefused catch (error) {
      _warn?.call('Passkey registration refused: ${error.reason}');
      throw const PasskeyRefused('refused');
    }

    final credentialId = base64UrlNoPad(credential.credentialId);
    return _session.db.transaction((transaction) async {
      final taken = await PasskeyRow.db.findFirstRow(
        _session,
        where: (t) => t.credentialId.equals(credentialId),
        transaction: transaction,
      );
      if (taken != null) {
        _warn?.call('Passkey registration refused: credential ID is in use');
        throw const PasskeyRefused('refused');
      }

      var accountId = challenge.accountId;
      var newAccount = false;
      String? recoveryCode;
      switch (challenge.grant) {
        case 'session':
          break;
        case 'invite':
          final used = await _session.db.unsafeExecute(
            'UPDATE invite SET "usedAt" = @now WHERE "codeHash" = @hash '
            'AND "usedAt" IS NULL AND "canceledAt" IS NULL '
            'AND "expiresAt" > @now',
            parameters: QueryParameters.named({
              'now': time,
              'hash': challenge.grantHash,
            }),
            transaction: transaction,
          );
          if (used != 1) throw const PasskeyRefused('invite_invalid');
          if (accountId == null) {
            final account = await AccountRow.db.insertRow(
              _session,
              AccountRow(
                createdAt: time,
                userHandle: challenge.userHandle,
                displayName: challenge.displayName,
              ),
              transaction: transaction,
            );
            accountId = account.id!;
            newAccount = true;
            recoveryCode = await _newRecoveryCode(accountId, time, transaction);
          }
        case 'recovery':
          final spent = await RecoveryCodeRow.db.deleteWhere(
            _session,
            where: (t) =>
                t.codeHash.equals(challenge.grantHash!) &
                t.accountId.equals(accountId!),
            transaction: transaction,
          );
          if (spent.isEmpty) throw const PasskeyRefused('recovery_invalid');
          recoveryCode = await _newRecoveryCode(accountId!, time, transaction);
        default:
          throw const PasskeyRefused('refused');
      }

      final count = await PasskeyRow.db.count(
        _session,
        where: (t) => t.accountId.equals(accountId!),
        transaction: transaction,
      );
      if (count >= maxPasskeys) {
        throw const PasskeyRefused('too_many_passkeys', failure: false);
      }
      await PasskeyRow.db.insertRow(
        _session,
        PasskeyRow(
          accountId: accountId!,
          credentialId: credentialId,
          publicKey: base64UrlNoPad(credential.publicKey),
          algorithm: credential.algorithm,
          signCount: credential.signCount,
          backupEligible: credential.backupEligible,
          backupState: credential.backupState,
          label: cleanLabel,
          createdAt: time,
        ),
        transaction: transaction,
      );
      return (
        accountId: accountId,
        newAccount: newAccount,
        recoveryCode: recoveryCode,
        signIn: challenge.grant != 'session',
      );
    });
  }

  // ---------------------------------------------------------------------
  // Sign-in

  /// Makes the options of `navigator.credentials.get()` and stores the
  /// challenge. [requestId] binds the sign-in to a pending hand-off.
  /// [clientId] binds it to an app client of [appClients] (GH22-AC3).
  ///
  /// The list of credentials is empty, so the person types no name: the
  /// passkey names the account.
  Future<Map<String, Object?>> signInOptions({
    UuidValue? requestId,
    String? clientId,
    DateTime? now,
  }) async {
    if (clientId != null && !appClients.containsKey(clientId)) {
      throw const PasskeyRefused('unknown_client', failure: false);
    }
    final challenge = _randomText(32);
    await AuthChallengeRow.db.insertRow(
      _session,
      AuthChallengeRow(
        challengeHash: hashToken(challenge),
        purpose: 'sign-in',
        requestId: requestId,
        clientId: clientId,
        createdAt: now ?? DateTime.now().toUtc(),
      ),
    );
    return {
      'challenge': challenge,
      'rpId': _relyingParty.id,
      'timeout': challengeLifetime.inMilliseconds,
      'userVerification': 'required',
      'allowCredentials': const <Object>[],
    };
  }

  /// Checks the answer of `navigator.credentials.get()` (GH53-AC7, AC8).
  ///
  /// Throws [PasskeyRefused]. The challenge no longer works.
  Future<SignedIn> signIn({
    required String credentialId,
    required List<int> clientDataJson,
    required List<int> authenticatorData,
    required List<int> signature,
    required String? userHandle,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now().toUtc();
    try {
      final text = clientDataChallenge(clientDataJson);
      final challenge = await _takeChallenge(text, 'sign-in', time);
      if (challenge == null) throw const WebAuthnRefused('unknown challenge');
      final passkey = await PasskeyRow.db.findFirstRow(
        _session,
        where: (t) => t.credentialId.equals(credentialId),
        include: PasskeyRow.include(account: AccountRow.include()),
      );
      final account = passkey?.account;
      if (passkey == null || account == null) {
        throw const WebAuthnRefused('unknown credential');
      }
      if (userHandle == null ||
          userHandle.isEmpty ||
          account.userHandle != userHandle) {
        throw const WebAuthnRefused('wrong user handle');
      }
      // A challenge of an app checks the origins of that app only
      // (GH22-AC5, AC6).
      final clientId = challenge.clientId;
      final relyingParty = clientId == null
          ? _relyingParty
          : RelyingParty(
              id: _relyingParty.id,
              origins: _appOrigins[clientId] ?? const {},
            );
      final AssertionResult result;
      try {
        result = verifyAssertion(
          relyingParty: relyingParty,
          challenge: text,
          clientDataJson: clientDataJson,
          authenticatorData: authenticatorData,
          signature: signature,
          publicKey: base64UrlBytes(passkey.publicKey) ?? const [],
          signCount: passkey.signCount,
          backupEligible: passkey.backupEligible,
        );
      } on WebAuthnRefused catch (error) {
        if (clientId != null && error.reason == 'origin is not allowed') {
          _measure(
            clientId,
            text,
            clientDataJson,
            authenticatorData,
            signature,
            passkey,
          );
        }
        if (error.reason == 'signature counter did not grow') {
          // A sign that the passkey has a copy (GH53-AC8).
          _warn?.call(
            'Passkey ${passkey.id} sent a counter that did not grow. It can '
            'have a copy.',
          );
        }
        rethrow;
      }
      await PasskeyRow.db.updateRow(
        _session,
        passkey.copyWith(
          signCount: result.signCount,
          backupState: result.backupState,
          lastUsedAt: time,
        ),
        columns: (t) => [t.signCount, t.backupState, t.lastUsedAt],
      );
      return (
        accountId: account.id!,
        requestId: challenge.requestId,
        clientId: clientId,
      );
    } on WebAuthnRefused catch (error) {
      _warn?.call('Passkey sign-in refused: ${error.reason}');
      throw const PasskeyRefused('refused');
    }
  }

  /// Logs the origin of an app sign-in that the server refused, when the
  /// passkey signed it (GH22-AC1). The origin is not a secret, and the
  /// line holds nothing else of the request. A forged origin, with no
  /// good signature, gets no line.
  void _measure(
    String clientId,
    String challenge,
    List<int> clientDataJson,
    List<int> authenticatorData,
    List<int> signature,
    PasskeyRow passkey,
  ) {
    final String? origin;
    try {
      origin = clientDataOrigin(clientDataJson);
      if (origin == null || !_printableOrigin.hasMatch(origin)) return;
      verifyAssertion(
        relyingParty: RelyingParty(id: _relyingParty.id, origins: {origin}),
        challenge: challenge,
        clientDataJson: clientDataJson,
        authenticatorData: authenticatorData,
        signature: signature,
        publicKey: base64UrlBytes(passkey.publicKey) ?? const [],
        signCount: passkey.signCount,
        backupEligible: passkey.backupEligible,
      );
    } on WebAuthnRefused {
      return;
    }
    _warn?.call(
      'Passkey sign-in of $clientId refused: the signed origin "$origin" '
      '${clientId == androidClientId ? 'is not a certificate of ATODE_ANDROID_APPS' : 'is not in ATODE_IOS_PASSKEY_ORIGINS'}.',
    );
  }

  // ---------------------------------------------------------------------
  // The passkeys of an account

  /// The passkeys of [accountId], oldest first.
  Future<List<PasskeyRow>> list(UuidValue accountId) => PasskeyRow.db.find(
    _session,
    where: (t) => t.accountId.equals(accountId),
    orderBy: (t) => t.createdAt,
  );

  /// Gives the passkey [passkeyId] of [accountId] the name [label].
  ///
  /// Throws [PasskeyRefused] for a bad label or a passkey of another
  /// account.
  Future<PasskeyRow> rename(
    UuidValue accountId,
    UuidValue passkeyId,
    String label,
  ) async {
    final clean = _cleanName(label, maxPasskeyLabelLength);
    if (clean == null) throw const PasskeyRefused('bad_label', failure: false);
    final passkey = await _own(accountId, passkeyId);
    return PasskeyRow.db.updateRow(
      _session,
      passkey.copyWith(label: clean),
      columns: (t) => [t.label],
    );
  }

  /// Deletes the passkey [passkeyId] of [accountId] (GH53-AC15).
  ///
  /// Throws [PasskeyRefused] with `last_sign_in` when it is the last
  /// passkey of an account that has no GitHub sign-in.
  Future<void> delete(UuidValue accountId, UuidValue passkeyId) =>
      _session.db.transaction((transaction) async {
        // The lock keeps two deletes from each leaving none.
        final rows = await _session.db.unsafeQuery(
          'SELECT "githubUserId" FROM account WHERE id = @id::uuid FOR UPDATE',
          parameters: QueryParameters.named({'id': accountId.uuid}),
          transaction: transaction,
        );
        if (rows.isEmpty) {
          throw const PasskeyRefused('not_found', failure: false);
        }
        final hasGitHub = rows.single[0] != null;
        final passkeys = await PasskeyRow.db.find(
          _session,
          where: (t) => t.accountId.equals(accountId),
          transaction: transaction,
        );
        if (!passkeys.any((p) => p.id == passkeyId)) {
          throw const PasskeyRefused('not_found', failure: false);
        }
        if (passkeys.length == 1 && !hasGitHub) {
          throw const PasskeyRefused('last_sign_in', failure: false);
        }
        await PasskeyRow.db.deleteWhere(
          _session,
          where: (t) => t.id.equals(passkeyId) & t.accountId.equals(accountId),
          transaction: transaction,
        );
      });

  Future<PasskeyRow> _own(UuidValue accountId, UuidValue passkeyId) async {
    final passkey = await PasskeyRow.db.findFirstRow(
      _session,
      where: (t) => t.id.equals(passkeyId) & t.accountId.equals(accountId),
    );
    if (passkey == null) {
      throw const PasskeyRefused('not_found', failure: false);
    }
    return passkey;
  }

  // ---------------------------------------------------------------------
  // Invites

  /// Makes an invite with [note] (GH53-AC12). With [accountId] it is a
  /// recovery invite: it adds one passkey to that account and to no other
  /// (GH53-AC13). Recovery by email (#55) makes its link with this.
  ///
  /// With [transaction], the invite is part of that transaction.
  ///
  /// Throws [ArgumentError] for a note over 200 characters, and
  /// [PasskeyRefused] with `not_found` for an account that does not exist.
  Future<NewInvite> createInvite({
    required String note,
    UuidValue? accountId,
    UuidValue? createdBy,
    Duration lifetime = inviteLifetime,
    DateTime? now,
    Transaction? transaction,
  }) async {
    final clean = note.trim();
    if (clean.length > 200) {
      throw ArgumentError.value(
        note,
        'note',
        'must have at most 200 characters',
      );
    }
    if (accountId != null &&
        await AccountRow.db.findById(
              _session,
              accountId,
              transaction: transaction,
            ) ==
            null) {
      throw const PasskeyRefused('not_found', failure: false);
    }
    final time = now ?? DateTime.now().toUtc();
    final code = _randomText(32);
    final invite = await InviteRow.db.insertRow(
      _session,
      InviteRow(
        codeHash: hashToken(code),
        note: clean,
        accountId: accountId,
        createdBy: createdBy,
        createdAt: time,
        expiresAt: time.add(lifetime),
      ),
      transaction: transaction,
    );
    return (invite: invite, code: code);
  }

  /// Every invite, newest first, at most [limit].
  Future<List<InviteRow>> listInvites({int limit = 200}) => InviteRow.db.find(
    _session,
    orderBy: (t) => t.createdAt.desc(),
    limit: limit,
  );

  /// Cancels the unused invite [inviteId]. Returns the invite and if this
  /// call canceled it, or null when it does not exist. A used invite and
  /// a canceled invite stay as they are.
  Future<({InviteRow invite, bool canceled})?> cancelInvite(
    UuidValue inviteId, {
    DateTime? now,
  }) async {
    final changed = await _session.db.unsafeExecute(
      'UPDATE invite SET "canceledAt" = @now WHERE id = @id::uuid '
      'AND "usedAt" IS NULL AND "canceledAt" IS NULL',
      parameters: QueryParameters.named({
        'now': now ?? DateTime.now().toUtc(),
        'id': inviteId.uuid,
      }),
    );
    final invite = await InviteRow.db.findById(_session, inviteId);
    return invite == null ? null : (invite: invite, canceled: changed == 1);
  }

  Future<InviteRow?> _liveInvite(String codeHash, DateTime time) async {
    final invite = await InviteRow.db.findFirstRow(
      _session,
      where: (t) => t.codeHash.equals(codeHash),
    );
    if (invite == null ||
        invite.usedAt != null ||
        invite.canceledAt != null ||
        !invite.expiresAt.isAfter(time)) {
      return null;
    }
    return invite;
  }

  // ---------------------------------------------------------------------
  // Recovery codes

  /// Makes a new recovery code for [accountId] and ends the old one
  /// (GH53-AC17). Show it one time: only its hash is stored.
  Future<String> newRecoveryCode(UuidValue accountId, {DateTime? now}) =>
      _session.db.transaction(
        (transaction) => _newRecoveryCode(
          accountId,
          now ?? DateTime.now().toUtc(),
          transaction,
        ),
      );

  Future<String> _newRecoveryCode(
    UuidValue accountId,
    DateTime time,
    Transaction transaction,
  ) async {
    final characters = [
      for (var i = 0; i < recoveryCodeLength; i++)
        recoveryAlphabet[_random.nextInt(recoveryAlphabet.length)],
    ].join();
    await RecoveryCodeRow.db.deleteWhere(
      _session,
      where: (t) => t.accountId.equals(accountId),
      transaction: transaction,
    );
    await RecoveryCodeRow.db.insertRow(
      _session,
      RecoveryCodeRow(
        accountId: accountId,
        codeHash: hashToken(characters),
        createdAt: time,
      ),
      transaction: transaction,
    );
    return [
      for (var i = 0; i < recoveryCodeLength; i += 5)
        characters.substring(i, i + 5),
    ].join('-');
  }

  /// The stored hash of the recovery code [typed], or null when it does
  /// not have the form of a code. Hyphens, blanks, and letter case do not
  /// count.
  String? _recoveryHash(String typed) {
    final clean = typed.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (clean.length != recoveryCodeLength) return null;
    for (var i = 0; i < clean.length; i++) {
      if (!recoveryAlphabet.contains(clean[i])) return null;
    }
    return hashToken(clean);
  }

  // ---------------------------------------------------------------------

  /// Takes the challenge [text] out of the table, so it works one time
  /// (GH53-AC9). Returns null when it is unknown, has another purpose, or
  /// is older than [challengeLifetime].
  Future<AuthChallengeRow?> _takeChallenge(
    String text,
    String purpose,
    DateTime time,
  ) async {
    final rows = await AuthChallengeRow.db.deleteWhere(
      _session,
      where: (t) => t.challengeHash.equals(hashToken(text)),
    );
    final row = rows.firstOrNull;
    if (row == null || row.purpose != purpose) return null;
    if (time.difference(row.createdAt) >= challengeLifetime) return null;
    return row;
  }

  /// Gives [account] its WebAuthn user handle. Two calls give one handle.
  Future<String> _giveUserHandle(AccountRow account) async {
    await _session.db.unsafeExecute(
      'UPDATE account SET "userHandle" = @handle WHERE id = @id::uuid '
      'AND "userHandle" IS NULL',
      parameters: QueryParameters.named({
        'handle': _randomText(32),
        'id': account.id!.uuid,
      }),
    );
    final row = await AccountRow.db.findById(_session, account.id!);
    return row!.userHandle!;
  }

  String? _cleanName(String? value, int max) {
    final clean = (value ?? '').trim();
    if (clean.isEmpty || clean.runes.length > max) return null;
    // No control characters: the name goes into pages and into the passkey
    // picker of the system.
    if (clean.runes.any((r) => r < 0x20 || r == 0x7f)) return null;
    return clean;
  }
}
