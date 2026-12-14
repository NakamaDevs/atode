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

/// The saved recovery code of an account (GH-53). Only the SHA-256 of
/// the code is stored. An account has at most one.
abstract class RecoveryCodeRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  RecoveryCodeRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.codeHash,
    required this.createdAt,
  });

  factory RecoveryCodeRow({
    int? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String codeHash,
    required DateTime createdAt,
  }) = _RecoveryCodeRowImpl;

  factory RecoveryCodeRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return RecoveryCodeRow(
      id: jsonSerialization['id'] as int?,
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      codeHash: jsonSerialization['codeHash'] as String,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = RecoveryCodeRowTable();

  static const db = RecoveryCodeRowRepository._();

  @override
  int? id;

  _is.UuidValue accountId;

  _iivzj9fr.AccountRow? account;

  /// The hex SHA-256 of the code, without its hyphens, in upper case.
  String codeHash;

  DateTime createdAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [RecoveryCodeRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  RecoveryCodeRow copyWith({
    int? id,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedRecoveryCodeRow$account(),
    String? codeHash,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RecoveryCodeRow',
      if (id != null) 'id': id,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'codeHash': codeHash,
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static RecoveryCodeRowInclude include({
    _iivzj9fr.AccountRowInclude? account,
  }) {
    return RecoveryCodeRowInclude._(account: account);
  }

  static RecoveryCodeRowIncludeList includeList({
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    RecoveryCodeRowInclude? include,
  }) {
    return RecoveryCodeRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedRecoveryCodeRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedRecoveryCodeRow$account();
}

class _RecoveryCodeRowImpl extends RecoveryCodeRow {
  _RecoveryCodeRowImpl({
    int? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String codeHash,
    required DateTime createdAt,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         codeHash: codeHash,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [RecoveryCodeRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  RecoveryCodeRow copyWith({
    Object? id = _Undefined,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedRecoveryCodeRow$account(),
    String? codeHash,
    DateTime? createdAt,
  }) {
    return RecoveryCodeRow(
      id: id is int? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      codeHash: codeHash ?? this.codeHash,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class RecoveryCodeRowUpdateTable extends _is.UpdateTable<RecoveryCodeRowTable> {
  RecoveryCodeRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> codeHash(String value) =>
      _is.ColumnValue(table.codeHash, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);
}

class RecoveryCodeRowTable extends _is.Table<int?> {
  RecoveryCodeRowTable({super.tableRelation})
    : super(tableName: 'recovery_code') {
    updateTable = RecoveryCodeRowUpdateTable(this);
    accountId = _is.ColumnUuid('accountId', this);
    codeHash = _is.ColumnString('codeHash', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
  }

  late final RecoveryCodeRowUpdateTable updateTable;

  late final _is.ColumnUuid accountId;

  _iivzj9fr.AccountRowTable? _account;

  /// The hex SHA-256 of the code, without its hyphens, in upper case.
  late final _is.ColumnString codeHash;

  late final _is.ColumnDateTime createdAt;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: RecoveryCodeRow.t.accountId,
      foreignField: _iivzj9fr.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _iivzj9fr.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  @override
  List<_is.Column> get columns => [id, accountId, codeHash, createdAt];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class RecoveryCodeRowInclude extends _is.IncludeObject {
  RecoveryCodeRowInclude._({_iivzj9fr.AccountRowInclude? account}) {
    _account = account;
  }

  _iivzj9fr.AccountRowInclude? _account;

  @override
  Map<String, _is.Include?> get includes => {'account': _account};

  @override
  _is.Table<int?> get table => RecoveryCodeRow.t;
}

class RecoveryCodeRowIncludeList extends _is.IncludeList {
  RecoveryCodeRowIncludeList._({
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(RecoveryCodeRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => RecoveryCodeRow.t;
}

class RecoveryCodeRowRepository {
  const RecoveryCodeRowRepository._();

  final attachRow = const RecoveryCodeRowAttachRowRepository._();

  /// Returns a list of [RecoveryCodeRow]s matching the given query parameters.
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
  Future<List<RecoveryCodeRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _is.Transaction? transaction,
    RecoveryCodeRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [RecoveryCodeRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `RecoveryCodeRow.t`.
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
  _ida.Stream<List<RecoveryCodeRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    RecoveryCodeRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [RecoveryCodeRow] matching the given query parameters.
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
  Future<RecoveryCodeRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? offset,
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _is.Transaction? transaction,
    RecoveryCodeRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [RecoveryCodeRow] by its [id] or null if no such row exists.
  Future<RecoveryCodeRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    RecoveryCodeRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<RecoveryCodeRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [RecoveryCodeRow]s in the list and returns the inserted rows.
  ///
  /// The returned [RecoveryCodeRow]s will have their `id` fields set.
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
  Future<List<RecoveryCodeRow>> insert(
    _is.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<RecoveryCodeRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [RecoveryCodeRow] and returns the inserted row.
  ///
  /// The returned [RecoveryCodeRow] will have its `id` field set.
  Future<RecoveryCodeRow> insertRow(
    _is.DatabaseSession session,
    RecoveryCodeRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<RecoveryCodeRow>(row, transaction: transaction);
  }

  /// Upserts all [RecoveryCodeRow]s in the list and returns the resulting rows.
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
  /// The returned [RecoveryCodeRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RecoveryCodeRow>> upsert(
    _is.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    required _is.ColumnSelections<RecoveryCodeRowTable> conflictColumns,
    _is.ColumnSelections<RecoveryCodeRowTable>? updateColumns,
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<RecoveryCodeRow>(
      rows,
      conflictColumns: conflictColumns(RecoveryCodeRow.t),
      updateColumns: updateColumns?.call(RecoveryCodeRow.t),
      updateWhere: updateWhere?.call(RecoveryCodeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [RecoveryCodeRow] and returns the resulting row.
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
  /// The returned [RecoveryCodeRow] will have its `id` field set.
  Future<RecoveryCodeRow?> upsertRow(
    _is.DatabaseSession session,
    RecoveryCodeRow row, {
    required _is.ColumnSelections<RecoveryCodeRowTable> conflictColumns,
    _is.ColumnSelections<RecoveryCodeRowTable>? updateColumns,
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<RecoveryCodeRow>(
      row,
      conflictColumns: conflictColumns(RecoveryCodeRow.t),
      updateColumns: updateColumns?.call(RecoveryCodeRow.t),
      updateWhere: updateWhere?.call(RecoveryCodeRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [RecoveryCodeRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RecoveryCodeRow>> update(
    _is.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    _is.ColumnSelections<RecoveryCodeRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<RecoveryCodeRow>(
      rows,
      columns: columns?.call(RecoveryCodeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [RecoveryCodeRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<RecoveryCodeRow> updateRow(
    _is.DatabaseSession session,
    RecoveryCodeRow row, {
    _is.ColumnSelections<RecoveryCodeRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<RecoveryCodeRow>(
      row,
      columns: columns?.call(RecoveryCodeRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [RecoveryCodeRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<RecoveryCodeRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<RecoveryCodeRowUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<RecoveryCodeRow>(
      id,
      columnValues: columnValues(RecoveryCodeRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [RecoveryCodeRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RecoveryCodeRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<RecoveryCodeRowUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<RecoveryCodeRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<RecoveryCodeRow>(
      columnValues: columnValues(RecoveryCodeRow.t.updateTable),
      where: where(RecoveryCodeRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [RecoveryCodeRow]s in the list and returns the deleted rows.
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
  Future<List<RecoveryCodeRow>> delete(
    _is.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<RecoveryCodeRow>(
      rows,
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [RecoveryCodeRow].
  Future<RecoveryCodeRow> deleteRow(
    _is.DatabaseSession session,
    RecoveryCodeRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<RecoveryCodeRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<RecoveryCodeRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<RecoveryCodeRowTable> where,
    _is.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _is.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<RecoveryCodeRow>(
      where: where(RecoveryCodeRow.t),
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [RecoveryCodeRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<RecoveryCodeRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<RecoveryCodeRow>(
      where: where(RecoveryCodeRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class RecoveryCodeRowAttachRowRepository {
  const RecoveryCodeRowAttachRowRepository._();

  /// Creates a relation between the given [RecoveryCodeRow] and [AccountRow]
  /// by setting the [RecoveryCodeRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _is.DatabaseSession session,
    RecoveryCodeRow recoveryCodeRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
  }) async {
    if (recoveryCodeRow.id == null) {
      throw ArgumentError.notNull('recoveryCodeRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $recoveryCodeRow = recoveryCodeRow.copyWith(accountId: account.id);
    await session.db.updateRow<RecoveryCodeRow>(
      $recoveryCodeRow,
      columns: [RecoveryCodeRow.t.accountId],
      transaction: transaction,
    );
  }
}
