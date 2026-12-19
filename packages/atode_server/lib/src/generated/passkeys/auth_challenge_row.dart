/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'dart:async' as _ida;

import 'package:serverpod/serverpod.dart' as _is;

/// A WebAuthn challenge that the server issued (GH-53). Only the SHA-256
/// of the challenge is stored. It works one time, for a short time.
abstract class AuthChallengeRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  AuthChallengeRow._({
    this.id,
    required this.challengeHash,
    required this.purpose,
    this.grant,
    this.grantHash,
    this.accountId,
    this.userHandle,
    this.displayName,
    this.requestId,
    this.clientId,
    required this.createdAt,
  });

  factory AuthChallengeRow({
    int? id,
    required String challengeHash,
    required String purpose,
    String? grant,
    String? grantHash,
    _is.UuidValue? accountId,
    String? userHandle,
    String? displayName,
    _is.UuidValue? requestId,
    String? clientId,
    required DateTime createdAt,
  }) = _AuthChallengeRowImpl;

  factory AuthChallengeRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return AuthChallengeRow(
      id: jsonSerialization['id'] as int?,
      challengeHash: jsonSerialization['challengeHash'] as String,
      purpose: jsonSerialization['purpose'] as String,
      grant: jsonSerialization['grant'] as String?,
      grantHash: jsonSerialization['grantHash'] as String?,
      accountId: jsonSerialization['accountId'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['accountId']),
      userHandle: jsonSerialization['userHandle'] as String?,
      displayName: jsonSerialization['displayName'] as String?,
      requestId: jsonSerialization['requestId'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['requestId']),
      clientId: jsonSerialization['clientId'] as String?,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = AuthChallengeRowTable();

  static const db = AuthChallengeRowRepository._();

  @override
  int? id;

  /// The hex SHA-256 of the base64url challenge text.
  String challengeHash;

  /// `register` or `sign-in`.
  String purpose;

  /// What lets a registration happen: `session`, `invite`, or `recovery`.
  String? grant;

  /// The hash of the invite code or the recovery code of the grant.
  String? grantHash;

  /// The account that gets the passkey. Null for a new account.
  _is.UuidValue? accountId;

  /// The user handle in the options, as base64url.
  String? userHandle;

  /// The display name of a new account.
  String? displayName;

  /// The pending hand-off that this sign-in allows, or that this
  /// registration is part of (GH-110).
  _is.UuidValue? requestId;

  /// The app client that this sign-in is for, for example `atode-ios`
  /// (GH-22). Null for the web app and the hand-off.
  String? clientId;

  DateTime createdAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [AuthChallengeRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  AuthChallengeRow copyWith({
    int? id,
    String? challengeHash,
    String? purpose,
    String? grant,
    String? grantHash,
    _is.UuidValue? accountId = const _is.$UndefinedUuidValue(),
    String? userHandle,
    String? displayName,
    _is.UuidValue? requestId = const _is.$UndefinedUuidValue(),
    String? clientId,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AuthChallengeRow',
      if (id != null) 'id': id,
      'challengeHash': challengeHash,
      'purpose': purpose,
      if (grant != null) 'grant': grant,
      if (grantHash != null) 'grantHash': grantHash,
      if (accountId != null) 'accountId': accountId?.toJson(),
      if (userHandle != null) 'userHandle': userHandle,
      if (displayName != null) 'displayName': displayName,
      if (requestId != null) 'requestId': requestId?.toJson(),
      if (clientId != null) 'clientId': clientId,
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static AuthChallengeRowInclude include() {
    return AuthChallengeRowInclude._();
  }

  static AuthChallengeRowIncludeList includeList({
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    AuthChallengeRowInclude? include,
  }) {
    return AuthChallengeRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _AuthChallengeRowImpl extends AuthChallengeRow {
  _AuthChallengeRowImpl({
    int? id,
    required String challengeHash,
    required String purpose,
    String? grant,
    String? grantHash,
    _is.UuidValue? accountId,
    String? userHandle,
    String? displayName,
    _is.UuidValue? requestId,
    String? clientId,
    required DateTime createdAt,
  }) : super._(
         id: id,
         challengeHash: challengeHash,
         purpose: purpose,
         grant: grant,
         grantHash: grantHash,
         accountId: accountId,
         userHandle: userHandle,
         displayName: displayName,
         requestId: requestId,
         clientId: clientId,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [AuthChallengeRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  AuthChallengeRow copyWith({
    Object? id = _Undefined,
    String? challengeHash,
    String? purpose,
    Object? grant = _Undefined,
    Object? grantHash = _Undefined,
    _is.UuidValue? accountId = const _is.$UndefinedUuidValue(),
    Object? userHandle = _Undefined,
    Object? displayName = _Undefined,
    _is.UuidValue? requestId = const _is.$UndefinedUuidValue(),
    Object? clientId = _Undefined,
    DateTime? createdAt,
  }) {
    return AuthChallengeRow(
      id: id is int? ? id : this.id,
      challengeHash: challengeHash ?? this.challengeHash,
      purpose: purpose ?? this.purpose,
      grant: grant is String? ? grant : this.grant,
      grantHash: grantHash is String? ? grantHash : this.grantHash,
      accountId: accountId is _is.UndefinedSentinel
          ? this.accountId
          : accountId,
      userHandle: userHandle is String? ? userHandle : this.userHandle,
      displayName: displayName is String? ? displayName : this.displayName,
      requestId: requestId is _is.UndefinedSentinel
          ? this.requestId
          : requestId,
      clientId: clientId is String? ? clientId : this.clientId,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class AuthChallengeRowUpdateTable
    extends _is.UpdateTable<AuthChallengeRowTable> {
  AuthChallengeRowUpdateTable(super.table);

  _is.ColumnValue<String, String> challengeHash(String value) =>
      _is.ColumnValue(table.challengeHash, value);

  _is.ColumnValue<String, String> purpose(String value) =>
      _is.ColumnValue(table.purpose, value);

  _is.ColumnValue<String, String> grant(String? value) =>
      _is.ColumnValue(table.grant, value);

  _is.ColumnValue<String, String> grantHash(String? value) =>
      _is.ColumnValue(table.grantHash, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue? value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> userHandle(String? value) =>
      _is.ColumnValue(table.userHandle, value);

  _is.ColumnValue<String, String> displayName(String? value) =>
      _is.ColumnValue(table.displayName, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> requestId(
    _is.UuidValue? value,
  ) => _is.ColumnValue(table.requestId, value);

  _is.ColumnValue<String, String> clientId(String? value) =>
      _is.ColumnValue(table.clientId, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);
}

class AuthChallengeRowTable extends _is.Table<int?> {
  AuthChallengeRowTable({super.tableRelation})
    : super(tableName: 'auth_challenge') {
    updateTable = AuthChallengeRowUpdateTable(this);
    challengeHash = _is.ColumnString('challengeHash', this);
    purpose = _is.ColumnString('purpose', this);
    grant = _is.ColumnString('grant', this);
    grantHash = _is.ColumnString('grantHash', this);
    accountId = _is.ColumnUuid('accountId', this);
    userHandle = _is.ColumnString('userHandle', this);
    displayName = _is.ColumnString('displayName', this);
    requestId = _is.ColumnUuid('requestId', this);
    clientId = _is.ColumnString('clientId', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
  }

  late final AuthChallengeRowUpdateTable updateTable;

  /// The hex SHA-256 of the base64url challenge text.
  late final _is.ColumnString challengeHash;

  /// `register` or `sign-in`.
  late final _is.ColumnString purpose;

  /// What lets a registration happen: `session`, `invite`, or `recovery`.
  late final _is.ColumnString grant;

  /// The hash of the invite code or the recovery code of the grant.
  late final _is.ColumnString grantHash;

  /// The account that gets the passkey. Null for a new account.
  late final _is.ColumnUuid accountId;

  /// The user handle in the options, as base64url.
  late final _is.ColumnString userHandle;

  /// The display name of a new account.
  late final _is.ColumnString displayName;

  /// The pending hand-off that this sign-in allows, or that this
  /// registration is part of (GH-110).
  late final _is.ColumnUuid requestId;

  /// The app client that this sign-in is for, for example `atode-ios`
  /// (GH-22). Null for the web app and the hand-off.
  late final _is.ColumnString clientId;

  late final _is.ColumnDateTime createdAt;

  @override
  List<_is.Column> get columns => [
    id,
    challengeHash,
    purpose,
    grant,
    grantHash,
    accountId,
    userHandle,
    displayName,
    requestId,
    clientId,
    createdAt,
  ];
}

class AuthChallengeRowInclude extends _is.IncludeObject {
  AuthChallengeRowInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<int?> get table => AuthChallengeRow.t;
}

class AuthChallengeRowIncludeList extends _is.IncludeList {
  AuthChallengeRowIncludeList._({
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(AuthChallengeRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => AuthChallengeRow.t;
}

class AuthChallengeRowRepository {
  const AuthChallengeRowRepository._();

  /// Returns a list of [AuthChallengeRow]s matching the given query parameters.
  ///
  /// Use [where] to specify which items to include in the return value.
  /// If none is specified, all items will be returned.
  ///
  /// To specify the order of the items use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// The maximum number of items can be set by [limit]. If no limit is set,
  /// all items matching the query will be returned.
  ///
  /// [offset] defines how many items to skip, after which [limit] (or all)
  /// items are read from the database.
  ///
  /// ```dart
  /// var persons = await Persons.db.find(
  ///   session,
  ///   where: (t) => t.lastName.equals('Jones'),
  ///   orderBy: (t) => t.firstName,
  ///   limit: 100,
  /// );
  /// ```
  Future<List<AuthChallengeRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [AuthChallengeRow]s matching the given query parameters every time the
  /// source tables are modified.
  ///
  /// Use [where] to specify which items to include in the return value.
  /// If none is specified, all items will be returned.
  ///
  /// To specify the order of the items use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// The maximum number of items can be set by [limit]. If no limit is set,
  /// all items matching the query will be returned.
  ///
  /// [offset] defines how many items to skip, after which [limit] (or all)
  /// items are read from the database.
  ///
  /// Use [throttle] to specify the minimum interval between queries. It can
  /// also be set to `null`, in which case the stream will only be throttled
  /// when its subscription is paused.
  ///
  /// Source tables are collected from the queried table, [where], [orderBy],
  /// [orderByList], and the [include] graph. [alsoTriggerOnTables] is added
  /// to that set. Pass [Table] instances such as `AuthChallengeRow.t`.
  ///
  /// Raw [Expression] SQL is not inspected. Tables referenced only in raw
  /// SQL must be passed via [alsoTriggerOnTables].
  ///
  /// The stream always reads committed state and never joins an ambient
  /// [Transaction]. Emissions for a write fire after that write commits.
  ///
  /// Currently only supported on SQLite. Calling this method on PostgreSQL
  /// throws an [UnsupportedError].
  ///
  /// ```dart
  /// var subscription = Persons.db.watch(
  ///   session,
  ///   where: (t) => t.lastName.equals('Jones'),
  ///   orderBy: (t) => t.firstName,
  ///   limit: 100,
  /// ).listen((persons) {
  ///   // Handle the latest matching rows.
  /// });
  /// ```
  _ida.Stream<List<AuthChallengeRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [AuthChallengeRow] matching the given query parameters.
  ///
  /// Use [where] to specify which items to include in the return value.
  /// If none is specified, all items will be returned.
  ///
  /// To specify the order use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// [offset] defines how many items to skip, after which the next one will be picked.
  ///
  /// ```dart
  /// var youngestPerson = await Persons.db.findFirstRow(
  ///   session,
  ///   where: (t) => t.lastName.equals('Jones'),
  ///   orderBy: (t) => t.age,
  /// );
  /// ```
  Future<AuthChallengeRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? offset,
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [AuthChallengeRow] by its [id] or null if no such row exists.
  Future<AuthChallengeRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<AuthChallengeRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [AuthChallengeRow]s in the list and returns the inserted rows.
  ///
  /// The returned [AuthChallengeRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  ///
  /// If [noReturn] is set to `true`, the inserted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthChallengeRow>> insert(
    _is.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<AuthChallengeRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [AuthChallengeRow] and returns the inserted row.
  ///
  /// The returned [AuthChallengeRow] will have its `id` field set.
  Future<AuthChallengeRow> insertRow(
    _is.DatabaseSession session,
    AuthChallengeRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<AuthChallengeRow>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [AuthChallengeRow]s in the list and returns the resulting rows.
  ///
  /// If a row conflicts on the given [conflictColumns], the existing row is
  /// updated with the new values. Otherwise, a new row is inserted.
  ///
  /// If [updateColumns] is provided, only those columns will be updated on
  /// conflict. If null, all non-conflict, non-id columns are updated.
  ///
  /// If [updateWhere] is provided, the update only applies to rows matching the
  /// given expression. Conflicting rows that don't match are skipped and not
  /// returned, so the resulting list may be shorter than [rows].
  ///
  /// The returned [AuthChallengeRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthChallengeRow>> upsert(
    _is.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    required _is.ColumnSelections<AuthChallengeRowTable> conflictColumns,
    _is.ColumnSelections<AuthChallengeRowTable>? updateColumns,
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<AuthChallengeRow>(
      rows,
      conflictColumns: conflictColumns(AuthChallengeRow.t),
      updateColumns: updateColumns?.call(AuthChallengeRow.t),
      updateWhere: updateWhere?.call(AuthChallengeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [AuthChallengeRow] and returns the resulting row.
  ///
  /// If the row conflicts on the given [conflictColumns], the existing row is
  /// updated. Otherwise, a new row is inserted.
  ///
  /// If [updateColumns] is provided, only those columns will be updated on
  /// conflict. If null, all non-conflict, non-id columns are updated.
  ///
  /// If [updateWhere] is provided, the update only applies when the existing
  /// row matches the expression. Returns `null` if no row was affected — for
  /// example when [updateWhere] does not match the conflicting row.
  ///
  /// The returned [AuthChallengeRow] will have its `id` field set.
  Future<AuthChallengeRow?> upsertRow(
    _is.DatabaseSession session,
    AuthChallengeRow row, {
    required _is.ColumnSelections<AuthChallengeRowTable> conflictColumns,
    _is.ColumnSelections<AuthChallengeRowTable>? updateColumns,
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<AuthChallengeRow>(
      row,
      conflictColumns: conflictColumns(AuthChallengeRow.t),
      updateColumns: updateColumns?.call(AuthChallengeRow.t),
      updateWhere: updateWhere?.call(AuthChallengeRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [AuthChallengeRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthChallengeRow>> update(
    _is.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    _is.ColumnSelections<AuthChallengeRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<AuthChallengeRow>(
      rows,
      columns: columns?.call(AuthChallengeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [AuthChallengeRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<AuthChallengeRow> updateRow(
    _is.DatabaseSession session,
    AuthChallengeRow row, {
    _is.ColumnSelections<AuthChallengeRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<AuthChallengeRow>(
      row,
      columns: columns?.call(AuthChallengeRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AuthChallengeRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<AuthChallengeRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<AuthChallengeRowUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<AuthChallengeRow>(
      id,
      columnValues: columnValues(AuthChallengeRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [AuthChallengeRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthChallengeRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<AuthChallengeRowUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<AuthChallengeRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<AuthChallengeRow>(
      columnValues: columnValues(AuthChallengeRow.t.updateTable),
      where: where(AuthChallengeRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [AuthChallengeRow]s in the list and returns the deleted rows.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthChallengeRow>> delete(
    _is.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<AuthChallengeRow>(
      rows,
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [AuthChallengeRow].
  Future<AuthChallengeRow> deleteRow(
    _is.DatabaseSession session,
    AuthChallengeRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<AuthChallengeRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthChallengeRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<AuthChallengeRowTable> where,
    _is.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _is.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<AuthChallengeRow>(
      where: where(AuthChallengeRow.t),
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [AuthChallengeRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<AuthChallengeRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<AuthChallengeRow>(
      where: where(AuthChallengeRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
