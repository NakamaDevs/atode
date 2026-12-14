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

/// One message that the server sent (GH-55). It holds no address. The
/// limits count these rows, and the cleanup deletes them after one day.
abstract class EmailSendRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  EmailSendRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.kind,
    required this.createdAt,
  });

  factory EmailSendRow({
    int? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String kind,
    required DateTime createdAt,
  }) = _EmailSendRowImpl;

  factory EmailSendRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return EmailSendRow(
      id: jsonSerialization['id'] as int?,
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      kind: jsonSerialization['kind'] as String,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = EmailSendRowTable();

  static const db = EmailSendRowRepository._();

  @override
  int? id;

  _is.UuidValue accountId;

  _iivzj9fr.AccountRow? account;

  /// `verify` or `recover`.
  String kind;

  DateTime createdAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [EmailSendRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  EmailSendRow copyWith({
    int? id,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedEmailSendRow$account(),
    String? kind,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'EmailSendRow',
      if (id != null) 'id': id,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'kind': kind,
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static EmailSendRowInclude include({_iivzj9fr.AccountRowInclude? account}) {
    return EmailSendRowInclude._(account: account);
  }

  static EmailSendRowIncludeList includeList({
    _is.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    EmailSendRowInclude? include,
  }) {
    return EmailSendRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedEmailSendRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedEmailSendRow$account();
}

class _EmailSendRowImpl extends EmailSendRow {
  _EmailSendRowImpl({
    int? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String kind,
    required DateTime createdAt,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         kind: kind,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [EmailSendRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  EmailSendRow copyWith({
    Object? id = _Undefined,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedEmailSendRow$account(),
    String? kind,
    DateTime? createdAt,
  }) {
    return EmailSendRow(
      id: id is int? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      kind: kind ?? this.kind,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class EmailSendRowUpdateTable extends _is.UpdateTable<EmailSendRowTable> {
  EmailSendRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> kind(String value) =>
      _is.ColumnValue(table.kind, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);
}

class EmailSendRowTable extends _is.Table<int?> {
  EmailSendRowTable({super.tableRelation}) : super(tableName: 'email_send') {
    updateTable = EmailSendRowUpdateTable(this);
    accountId = _is.ColumnUuid('accountId', this);
    kind = _is.ColumnString('kind', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
  }

  late final EmailSendRowUpdateTable updateTable;

  late final _is.ColumnUuid accountId;

  _iivzj9fr.AccountRowTable? _account;

  /// `verify` or `recover`.
  late final _is.ColumnString kind;

  late final _is.ColumnDateTime createdAt;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: EmailSendRow.t.accountId,
      foreignField: _iivzj9fr.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _iivzj9fr.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  @override
  List<_is.Column> get columns => [id, accountId, kind, createdAt];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class EmailSendRowInclude extends _is.IncludeObject {
  EmailSendRowInclude._({_iivzj9fr.AccountRowInclude? account}) {
    _account = account;
  }

  _iivzj9fr.AccountRowInclude? _account;

  @override
  Map<String, _is.Include?> get includes => {'account': _account};

  @override
  _is.Table<int?> get table => EmailSendRow.t;
}

class EmailSendRowIncludeList extends _is.IncludeList {
  EmailSendRowIncludeList._({
    _is.WhereExpressionBuilder<EmailSendRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(EmailSendRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => EmailSendRow.t;
}

class EmailSendRowRepository {
  const EmailSendRowRepository._();

  final attachRow = const EmailSendRowAttachRowRepository._();

  /// Returns a list of [EmailSendRow]s matching the given query parameters.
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
  Future<List<EmailSendRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _is.Transaction? transaction,
    EmailSendRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [EmailSendRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `EmailSendRow.t`.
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
  _ida.Stream<List<EmailSendRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    EmailSendRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [EmailSendRow] matching the given query parameters.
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
  Future<EmailSendRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? offset,
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _is.Transaction? transaction,
    EmailSendRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [EmailSendRow] by its [id] or null if no such row exists.
  Future<EmailSendRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    EmailSendRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<EmailSendRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [EmailSendRow]s in the list and returns the inserted rows.
  ///
  /// The returned [EmailSendRow]s will have their `id` fields set.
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
  Future<List<EmailSendRow>> insert(
    _is.DatabaseSession session,
    List<EmailSendRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<EmailSendRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [EmailSendRow] and returns the inserted row.
  ///
  /// The returned [EmailSendRow] will have its `id` field set.
  Future<EmailSendRow> insertRow(
    _is.DatabaseSession session,
    EmailSendRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<EmailSendRow>(row, transaction: transaction);
  }

  /// Upserts all [EmailSendRow]s in the list and returns the resulting rows.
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
  /// The returned [EmailSendRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailSendRow>> upsert(
    _is.DatabaseSession session,
    List<EmailSendRow> rows, {
    required _is.ColumnSelections<EmailSendRowTable> conflictColumns,
    _is.ColumnSelections<EmailSendRowTable>? updateColumns,
    _is.WhereExpressionBuilder<EmailSendRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<EmailSendRow>(
      rows,
      conflictColumns: conflictColumns(EmailSendRow.t),
      updateColumns: updateColumns?.call(EmailSendRow.t),
      updateWhere: updateWhere?.call(EmailSendRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [EmailSendRow] and returns the resulting row.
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
  /// The returned [EmailSendRow] will have its `id` field set.
  Future<EmailSendRow?> upsertRow(
    _is.DatabaseSession session,
    EmailSendRow row, {
    required _is.ColumnSelections<EmailSendRowTable> conflictColumns,
    _is.ColumnSelections<EmailSendRowTable>? updateColumns,
    _is.WhereExpressionBuilder<EmailSendRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<EmailSendRow>(
      row,
      conflictColumns: conflictColumns(EmailSendRow.t),
      updateColumns: updateColumns?.call(EmailSendRow.t),
      updateWhere: updateWhere?.call(EmailSendRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [EmailSendRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailSendRow>> update(
    _is.DatabaseSession session,
    List<EmailSendRow> rows, {
    _is.ColumnSelections<EmailSendRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<EmailSendRow>(
      rows,
      columns: columns?.call(EmailSendRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [EmailSendRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<EmailSendRow> updateRow(
    _is.DatabaseSession session,
    EmailSendRow row, {
    _is.ColumnSelections<EmailSendRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<EmailSendRow>(
      row,
      columns: columns?.call(EmailSendRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [EmailSendRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<EmailSendRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<EmailSendRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<EmailSendRow>(
      id,
      columnValues: columnValues(EmailSendRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [EmailSendRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailSendRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<EmailSendRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<EmailSendRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<EmailSendRow>(
      columnValues: columnValues(EmailSendRow.t.updateTable),
      where: where(EmailSendRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [EmailSendRow]s in the list and returns the deleted rows.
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
  Future<List<EmailSendRow>> delete(
    _is.DatabaseSession session,
    List<EmailSendRow> rows, {
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<EmailSendRow>(
      rows,
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [EmailSendRow].
  Future<EmailSendRow> deleteRow(
    _is.DatabaseSession session,
    EmailSendRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<EmailSendRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<EmailSendRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<EmailSendRowTable> where,
    _is.OrderByBuilder<EmailSendRowTable>? orderBy,
    _is.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<EmailSendRow>(
      where: where(EmailSendRow.t),
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [EmailSendRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<EmailSendRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<EmailSendRow>(
      where: where(EmailSendRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class EmailSendRowAttachRowRepository {
  const EmailSendRowAttachRowRepository._();

  /// Creates a relation between the given [EmailSendRow] and [AccountRow]
  /// by setting the [EmailSendRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _is.DatabaseSession session,
    EmailSendRow emailSendRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
  }) async {
    if (emailSendRow.id == null) {
      throw ArgumentError.notNull('emailSendRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $emailSendRow = emailSendRow.copyWith(accountId: account.id);
    await session.db.updateRow<EmailSendRow>(
      $emailSendRow,
      columns: [EmailSendRow.t.accountId],
      transaction: transaction,
    );
  }
}
