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

/// An Atode account: one GitHub user (M8).
/// The migrated placeholder account has no GitHub user until the server
/// claims it for the owner at start.
abstract class AccountRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
  AccountRow._({
    this.id,
    this.githubUserId,
    this.githubLogin,
    required this.createdAt,
    this.maxLinks,
    this.userHandle,
    this.displayName,
    this.email,
    this.emailVerifiedAt,
  });

  factory AccountRow({
    _is.UuidValue? id,
    int? githubUserId,
    String? githubLogin,
    required DateTime createdAt,
    int? maxLinks,
    String? userHandle,
    String? displayName,
    String? email,
    DateTime? emailVerifiedAt,
  }) = _AccountRowImpl;

  factory AccountRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return AccountRow(
      id: jsonSerialization['id'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      githubUserId: jsonSerialization['githubUserId'] as int?,
      githubLogin: jsonSerialization['githubLogin'] as String?,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      maxLinks: jsonSerialization['maxLinks'] as int?,
      userHandle: jsonSerialization['userHandle'] as String?,
      displayName: jsonSerialization['displayName'] as String?,
      email: jsonSerialization['email'] as String?,
      emailVerifiedAt: jsonSerialization['emailVerifiedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(
              jsonSerialization['emailVerifiedAt'],
            ),
    );
  }

  static final t = AccountRowTable();

  static const db = AccountRowRepository._();

  @override
  _is.UuidValue? id;

  /// The numeric GitHub user id. It never changes, so sign-in and the
  /// allowlist match on it.
  int? githubUserId;

  /// The GitHub login, only to show. Updated at each sign-in.
  String? githubLogin;

  DateTime createdAt;

  /// The most live links of this account. Null means the server setting
  /// `ATODE_MAX_LINKS_PER_ACCOUNT` (GH-40).
  int? maxLinks;

  /// The WebAuthn user handle (GH-53): 32 random bytes as base64url. It is
  /// not the account id and holds no personal data. Null until the account
  /// gets its first passkey.
  String? userHandle;

  /// The name that the person typed at sign-up with a passkey (GH-53). It
  /// is a label, not an identifier.
  String? displayName;

  /// The verified email address for recovery (GH-55), in lower case. Null
  /// until the person opens the link of the address check.
  String? email;

  DateTime? emailVerifiedAt;

  @override
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [AccountRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  AccountRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    int? githubUserId,
    String? githubLogin,
    DateTime? createdAt,
    int? maxLinks,
    String? userHandle,
    String? displayName,
    String? email,
    DateTime? emailVerifiedAt = const _is.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AccountRow',
      if (id != null) 'id': id?.toJson(),
      if (githubUserId != null) 'githubUserId': githubUserId,
      if (githubLogin != null) 'githubLogin': githubLogin,
      'createdAt': createdAt.toJson(),
      if (maxLinks != null) 'maxLinks': maxLinks,
      if (userHandle != null) 'userHandle': userHandle,
      if (displayName != null) 'displayName': displayName,
      if (email != null) 'email': email,
      if (emailVerifiedAt != null) 'emailVerifiedAt': emailVerifiedAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static AccountRowInclude include() {
    return AccountRowInclude._();
  }

  static AccountRowIncludeList includeList({
    _is.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    AccountRowInclude? include,
  }) {
    return AccountRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _AccountRowImpl extends AccountRow {
  _AccountRowImpl({
    _is.UuidValue? id,
    int? githubUserId,
    String? githubLogin,
    required DateTime createdAt,
    int? maxLinks,
    String? userHandle,
    String? displayName,
    String? email,
    DateTime? emailVerifiedAt,
  }) : super._(
         id: id,
         githubUserId: githubUserId,
         githubLogin: githubLogin,
         createdAt: createdAt,
         maxLinks: maxLinks,
         userHandle: userHandle,
         displayName: displayName,
         email: email,
         emailVerifiedAt: emailVerifiedAt,
       );

  /// Returns a shallow copy of this [AccountRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  AccountRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    Object? githubUserId = _Undefined,
    Object? githubLogin = _Undefined,
    DateTime? createdAt,
    Object? maxLinks = _Undefined,
    Object? userHandle = _Undefined,
    Object? displayName = _Undefined,
    Object? email = _Undefined,
    DateTime? emailVerifiedAt = const _is.$UndefinedDateTime(),
  }) {
    return AccountRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      githubUserId: githubUserId is int? ? githubUserId : this.githubUserId,
      githubLogin: githubLogin is String? ? githubLogin : this.githubLogin,
      createdAt: createdAt ?? this.createdAt,
      maxLinks: maxLinks is int? ? maxLinks : this.maxLinks,
      userHandle: userHandle is String? ? userHandle : this.userHandle,
      displayName: displayName is String? ? displayName : this.displayName,
      email: email is String? ? email : this.email,
      emailVerifiedAt: emailVerifiedAt is _is.UndefinedSentinel
          ? this.emailVerifiedAt
          : emailVerifiedAt,
    );
  }
}

class AccountRowUpdateTable extends _is.UpdateTable<AccountRowTable> {
  AccountRowUpdateTable(super.table);

  _is.ColumnValue<int, int> githubUserId(int? value) =>
      _is.ColumnValue(table.githubUserId, value);

  _is.ColumnValue<String, String> githubLogin(String? value) =>
      _is.ColumnValue(table.githubLogin, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<int, int> maxLinks(int? value) =>
      _is.ColumnValue(table.maxLinks, value);

  _is.ColumnValue<String, String> userHandle(String? value) =>
      _is.ColumnValue(table.userHandle, value);

  _is.ColumnValue<String, String> displayName(String? value) =>
      _is.ColumnValue(table.displayName, value);

  _is.ColumnValue<String, String> email(String? value) =>
      _is.ColumnValue(table.email, value);

  _is.ColumnValue<DateTime, DateTime> emailVerifiedAt(DateTime? value) =>
      _is.ColumnValue(table.emailVerifiedAt, value);
}

class AccountRowTable extends _is.Table<_is.UuidValue?> {
  AccountRowTable({super.tableRelation}) : super(tableName: 'account') {
    updateTable = AccountRowUpdateTable(this);
    githubUserId = _is.ColumnInt('githubUserId', this);
    githubLogin = _is.ColumnString('githubLogin', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    maxLinks = _is.ColumnInt('maxLinks', this);
    userHandle = _is.ColumnString('userHandle', this);
    displayName = _is.ColumnString('displayName', this);
    email = _is.ColumnString('email', this);
    emailVerifiedAt = _is.ColumnDateTime('emailVerifiedAt', this);
  }

  late final AccountRowUpdateTable updateTable;

  /// The numeric GitHub user id. It never changes, so sign-in and the
  /// allowlist match on it.
  late final _is.ColumnInt githubUserId;

  /// The GitHub login, only to show. Updated at each sign-in.
  late final _is.ColumnString githubLogin;

  late final _is.ColumnDateTime createdAt;

  /// The most live links of this account. Null means the server setting
  /// `ATODE_MAX_LINKS_PER_ACCOUNT` (GH-40).
  late final _is.ColumnInt maxLinks;

  /// The WebAuthn user handle (GH-53): 32 random bytes as base64url. It is
  /// not the account id and holds no personal data. Null until the account
  /// gets its first passkey.
  late final _is.ColumnString userHandle;

  /// The name that the person typed at sign-up with a passkey (GH-53). It
  /// is a label, not an identifier.
  late final _is.ColumnString displayName;

  /// The verified email address for recovery (GH-55), in lower case. Null
  /// until the person opens the link of the address check.
  late final _is.ColumnString email;

  late final _is.ColumnDateTime emailVerifiedAt;

  @override
  List<_is.Column> get columns => [
    id,
    githubUserId,
    githubLogin,
    createdAt,
    maxLinks,
    userHandle,
    displayName,
    email,
    emailVerifiedAt,
  ];
}

class AccountRowInclude extends _is.IncludeObject {
  AccountRowInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<_is.UuidValue?> get table => AccountRow.t;
}

class AccountRowIncludeList extends _is.IncludeList {
  AccountRowIncludeList._({
    _is.WhereExpressionBuilder<AccountRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(AccountRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => AccountRow.t;
}

class AccountRowRepository {
  const AccountRowRepository._();

  /// Returns a list of [AccountRow]s matching the given query parameters.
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
  Future<List<AccountRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<AccountRow>(
      where: where?.call(AccountRow.t),
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [AccountRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `AccountRow.t`.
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
  _ida.Stream<List<AccountRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<AccountRow>(
      where: where?.call(AccountRow.t),
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [AccountRow] matching the given query parameters.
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
  Future<AccountRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AccountRowTable>? where,
    int? offset,
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<AccountRow>(
      where: where?.call(AccountRow.t),
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [AccountRow] by its [id] or null if no such row exists.
  Future<AccountRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<AccountRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [AccountRow]s in the list and returns the inserted rows.
  ///
  /// The returned [AccountRow]s will have their `id` fields set.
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
  Future<List<AccountRow>> insert(
    _is.DatabaseSession session,
    List<AccountRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<AccountRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [AccountRow] and returns the inserted row.
  ///
  /// The returned [AccountRow] will have its `id` field set.
  Future<AccountRow> insertRow(
    _is.DatabaseSession session,
    AccountRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<AccountRow>(row, transaction: transaction);
  }

  /// Upserts all [AccountRow]s in the list and returns the resulting rows.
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
  /// The returned [AccountRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AccountRow>> upsert(
    _is.DatabaseSession session,
    List<AccountRow> rows, {
    required _is.ColumnSelections<AccountRowTable> conflictColumns,
    _is.ColumnSelections<AccountRowTable>? updateColumns,
    _is.WhereExpressionBuilder<AccountRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<AccountRow>(
      rows,
      conflictColumns: conflictColumns(AccountRow.t),
      updateColumns: updateColumns?.call(AccountRow.t),
      updateWhere: updateWhere?.call(AccountRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [AccountRow] and returns the resulting row.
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
  /// The returned [AccountRow] will have its `id` field set.
  Future<AccountRow?> upsertRow(
    _is.DatabaseSession session,
    AccountRow row, {
    required _is.ColumnSelections<AccountRowTable> conflictColumns,
    _is.ColumnSelections<AccountRowTable>? updateColumns,
    _is.WhereExpressionBuilder<AccountRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<AccountRow>(
      row,
      conflictColumns: conflictColumns(AccountRow.t),
      updateColumns: updateColumns?.call(AccountRow.t),
      updateWhere: updateWhere?.call(AccountRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [AccountRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AccountRow>> update(
    _is.DatabaseSession session,
    List<AccountRow> rows, {
    _is.ColumnSelections<AccountRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<AccountRow>(
      rows,
      columns: columns?.call(AccountRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [AccountRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<AccountRow> updateRow(
    _is.DatabaseSession session,
    AccountRow row, {
    _is.ColumnSelections<AccountRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<AccountRow>(
      row,
      columns: columns?.call(AccountRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AccountRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<AccountRow?> updateById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<AccountRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<AccountRow>(
      id,
      columnValues: columnValues(AccountRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [AccountRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AccountRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<AccountRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<AccountRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<AccountRow>(
      columnValues: columnValues(AccountRow.t.updateTable),
      where: where(AccountRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [AccountRow]s in the list and returns the deleted rows.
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
  Future<List<AccountRow>> delete(
    _is.DatabaseSession session,
    List<AccountRow> rows, {
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<AccountRow>(
      rows,
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [AccountRow].
  Future<AccountRow> deleteRow(
    _is.DatabaseSession session,
    AccountRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<AccountRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AccountRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<AccountRowTable> where,
    _is.OrderByBuilder<AccountRowTable>? orderBy,
    _is.OrderByListBuilder<AccountRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<AccountRow>(
      where: where(AccountRow.t),
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<AccountRow>(
      where: where?.call(AccountRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [AccountRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<AccountRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<AccountRow>(
      where: where(AccountRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
