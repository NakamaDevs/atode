/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member
// ignore_for_file: dead_code, unnecessary_null_comparison

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'dart:async' as _ida;

import 'package:atode_server/src/generated/protocol.dart' as _it724jr0;
import 'package:serverpod/serverpod.dart' as _is;

import '../accounts/account_row.dart' as _iivzj9fr;

/// An email address that waits for its check (GH-55). Only the SHA-256
/// of the code of the link is stored. An account has at most one.
abstract class EmailVerificationRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  EmailVerificationRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.email,
    required this.codeHash,
    required this.createdAt,
    required this.expiresAt,
  });

  factory EmailVerificationRow({
    int? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String email,
    required String codeHash,
    required DateTime createdAt,
    required DateTime expiresAt,
  }) = _EmailVerificationRowImpl;

  factory EmailVerificationRow.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return EmailVerificationRow(
      id: jsonSerialization['id'] as int?,
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      email: jsonSerialization['email'] as String,
      codeHash: jsonSerialization['codeHash'] as String,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      expiresAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['expiresAt'],
      ),
    );
  }

  static final t = EmailVerificationRowTable();

  static const db = EmailVerificationRowRepository._();

  @override
  int? id;

  _is.UuidValue accountId;

  _iivzj9fr.AccountRow? account;

  /// The address, in lower case.
  String email;

  /// The hex SHA-256 of the code.
  String codeHash;

  DateTime createdAt;

  DateTime expiresAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [EmailVerificationRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  EmailVerificationRow copyWith({
    int? id,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account =
        const _UndefinedEmailVerificationRow$account(),
    String? email,
    String? codeHash,
    DateTime? createdAt,
    DateTime? expiresAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'EmailVerificationRow',
      if (id != null) 'id': id,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'email': email,
      'codeHash': codeHash,
      'createdAt': createdAt.toJson(),
      'expiresAt': expiresAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static EmailVerificationRowInclude include({
    _iivzj9fr.AccountRowInclude? account,
  }) {
    return EmailVerificationRowInclude._(account: account);
  }

  static EmailVerificationRowIncludeList includeList({
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    EmailVerificationRowInclude? include,
  }) {
    return EmailVerificationRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedEmailVerificationRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedEmailVerificationRow$account();
}

class _EmailVerificationRowImpl extends EmailVerificationRow {
  _EmailVerificationRowImpl({
    int? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String email,
    required String codeHash,
    required DateTime createdAt,
    required DateTime expiresAt,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         email: email,
         codeHash: codeHash,
         createdAt: createdAt,
         expiresAt: expiresAt,
       );

  /// Returns a shallow copy of this [EmailVerificationRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  EmailVerificationRow copyWith({
    Object? id = _Undefined,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account =
        const _UndefinedEmailVerificationRow$account(),
    String? email,
    String? codeHash,
    DateTime? createdAt,
    DateTime? expiresAt,
  }) {
    return EmailVerificationRow(
      id: id is int? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      email: email ?? this.email,
      codeHash: codeHash ?? this.codeHash,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }
}

class EmailVerificationRowUpdateTable
    extends _is.UpdateTable<EmailVerificationRowTable> {
  EmailVerificationRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> email(String value) =>
      _is.ColumnValue(table.email, value);

  _is.ColumnValue<String, String> codeHash(String value) =>
      _is.ColumnValue(table.codeHash, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> expiresAt(DateTime value) =>
      _is.ColumnValue(table.expiresAt, value);
}

class EmailVerificationRowTable extends _is.Table<int?> {
  EmailVerificationRowTable({super.tableRelation})
    : super(tableName: 'email_verification') {
    updateTable = EmailVerificationRowUpdateTable(this);
    accountId = _is.ColumnUuid('accountId', this);
    email = _is.ColumnString('email', this);
    codeHash = _is.ColumnString('codeHash', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    expiresAt = _is.ColumnDateTime('expiresAt', this);
  }

  late final EmailVerificationRowUpdateTable updateTable;

  late final _is.ColumnUuid accountId;

  _iivzj9fr.AccountRowTable? _account;

  /// The address, in lower case.
  late final _is.ColumnString email;

  /// The hex SHA-256 of the code.
  late final _is.ColumnString codeHash;

  late final _is.ColumnDateTime createdAt;

  late final _is.ColumnDateTime expiresAt;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: EmailVerificationRow.t.accountId,
      foreignField: _iivzj9fr.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _iivzj9fr.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  @override
  List<_is.Column> get columns => [
    id,
    accountId,
    email,
    codeHash,
    createdAt,
    expiresAt,
  ];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class EmailVerificationRowInclude extends _is.IncludeObject {
  EmailVerificationRowInclude._({_iivzj9fr.AccountRowInclude? account}) {
    _account = account;
  }

  _iivzj9fr.AccountRowInclude? _account;

  @override
  Map<String, _is.Include?> get includes => {'account': _account};

  @override
  _is.Table<int?> get table => EmailVerificationRow.t;
}

class EmailVerificationRowIncludeList extends _is.IncludeList {
  EmailVerificationRowIncludeList._({
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(EmailVerificationRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => EmailVerificationRow.t;
}

class EmailVerificationRowRepository {
  const EmailVerificationRowRepository._();

  final attachRow = const EmailVerificationRowAttachRowRepository._();

  /// Returns a list of [EmailVerificationRow]s matching the given query parameters.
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
  Future<List<EmailVerificationRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _is.Transaction? transaction,
    EmailVerificationRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [EmailVerificationRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `EmailVerificationRow.t`.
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
  _ida.Stream<List<EmailVerificationRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    EmailVerificationRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [EmailVerificationRow] matching the given query parameters.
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
  Future<EmailVerificationRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? offset,
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _is.Transaction? transaction,
    EmailVerificationRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [EmailVerificationRow] by its [id] or null if no such row exists.
  Future<EmailVerificationRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    EmailVerificationRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<EmailVerificationRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [EmailVerificationRow]s in the list and returns the inserted rows.
  ///
  /// The returned [EmailVerificationRow]s will have their `id` fields set.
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
  Future<List<EmailVerificationRow>> insert(
    _is.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<EmailVerificationRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [EmailVerificationRow] and returns the inserted row.
  ///
  /// The returned [EmailVerificationRow] will have its `id` field set.
  Future<EmailVerificationRow> insertRow(
    _is.DatabaseSession session,
    EmailVerificationRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<EmailVerificationRow>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [EmailVerificationRow]s in the list and returns the resulting rows.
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
  /// The returned [EmailVerificationRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailVerificationRow>> upsert(
    _is.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    required _is.ColumnSelections<EmailVerificationRowTable> conflictColumns,
    _is.ColumnSelections<EmailVerificationRowTable>? updateColumns,
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<EmailVerificationRow>(
      rows,
      conflictColumns: conflictColumns(EmailVerificationRow.t),
      updateColumns: updateColumns?.call(EmailVerificationRow.t),
      updateWhere: updateWhere?.call(EmailVerificationRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [EmailVerificationRow] and returns the resulting row.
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
  /// The returned [EmailVerificationRow] will have its `id` field set.
  Future<EmailVerificationRow?> upsertRow(
    _is.DatabaseSession session,
    EmailVerificationRow row, {
    required _is.ColumnSelections<EmailVerificationRowTable> conflictColumns,
    _is.ColumnSelections<EmailVerificationRowTable>? updateColumns,
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<EmailVerificationRow>(
      row,
      conflictColumns: conflictColumns(EmailVerificationRow.t),
      updateColumns: updateColumns?.call(EmailVerificationRow.t),
      updateWhere: updateWhere?.call(EmailVerificationRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [EmailVerificationRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailVerificationRow>> update(
    _is.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    _is.ColumnSelections<EmailVerificationRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<EmailVerificationRow>(
      rows,
      columns: columns?.call(EmailVerificationRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [EmailVerificationRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<EmailVerificationRow> updateRow(
    _is.DatabaseSession session,
    EmailVerificationRow row, {
    _is.ColumnSelections<EmailVerificationRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<EmailVerificationRow>(
      row,
      columns: columns?.call(EmailVerificationRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [EmailVerificationRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<EmailVerificationRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<EmailVerificationRowUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<EmailVerificationRow>(
      id,
      columnValues: columnValues(EmailVerificationRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [EmailVerificationRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailVerificationRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<EmailVerificationRowUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<EmailVerificationRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<EmailVerificationRow>(
      columnValues: columnValues(EmailVerificationRow.t.updateTable),
      where: where(EmailVerificationRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [EmailVerificationRow]s in the list and returns the deleted rows.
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
  Future<List<EmailVerificationRow>> delete(
    _is.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<EmailVerificationRow>(
      rows,
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [EmailVerificationRow].
  Future<EmailVerificationRow> deleteRow(
    _is.DatabaseSession session,
    EmailVerificationRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<EmailVerificationRow>(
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
  Future<List<EmailVerificationRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<EmailVerificationRowTable> where,
    _is.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _is.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<EmailVerificationRow>(
      where: where(EmailVerificationRow.t),
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [EmailVerificationRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<EmailVerificationRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<EmailVerificationRow>(
      where: where(EmailVerificationRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class EmailVerificationRowAttachRowRepository {
  const EmailVerificationRowAttachRowRepository._();

  /// Creates a relation between the given [EmailVerificationRow] and [AccountRow]
  /// by setting the [EmailVerificationRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _is.DatabaseSession session,
    EmailVerificationRow emailVerificationRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
  }) async {
    if (emailVerificationRow.id == null) {
      throw ArgumentError.notNull('emailVerificationRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $emailVerificationRow = emailVerificationRow.copyWith(
      accountId: account.id,
    );
    await session.db.updateRow<EmailVerificationRow>(
      $emailVerificationRow,
      columns: [EmailVerificationRow.t.accountId],
      transaction: transaction,
    );
  }
}
