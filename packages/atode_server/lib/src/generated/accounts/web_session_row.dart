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

/// A web app session. Only the SHA-256 of the cookie value is stored (M8).
/// It has no expiry time: it is valid while its last use is inside the
/// idle limit (GH-54). An admin session ends a fixed time after `createdAt`.
abstract class WebSessionRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  WebSessionRow._({
    this.id,
    required this.sessionHash,
    required this.accountId,
    this.account,
    required this.createdAt,
    this.lastUsedAt,
  });

  factory WebSessionRow({
    int? id,
    required String sessionHash,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) = _WebSessionRowImpl;

  factory WebSessionRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return WebSessionRow(
      id: jsonSerialization['id'] as int?,
      sessionHash: jsonSerialization['sessionHash'] as String,
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
    );
  }

  static final t = WebSessionRowTable();

  static const db = WebSessionRowRepository._();

  @override
  int? id;

  /// The hex SHA-256 of the atode_session cookie value.
  String sessionHash;

  _is.UuidValue accountId;

  _iivzj9fr.AccountRow? account;

  DateTime createdAt;

  /// The last use, to the day. Null means no use after `createdAt`.
  DateTime? lastUsedAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [WebSessionRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  WebSessionRow copyWith({
    int? id,
    String? sessionHash,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedWebSessionRow$account(),
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'WebSessionRow',
      if (id != null) 'id': id,
      'sessionHash': sessionHash,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static WebSessionRowInclude include({_iivzj9fr.AccountRowInclude? account}) {
    return WebSessionRowInclude._(account: account);
  }

  static WebSessionRowIncludeList includeList({
    _is.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    WebSessionRowInclude? include,
  }) {
    return WebSessionRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedWebSessionRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedWebSessionRow$account();
}

class _WebSessionRowImpl extends WebSessionRow {
  _WebSessionRowImpl({
    int? id,
    required String sessionHash,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) : super._(
         id: id,
         sessionHash: sessionHash,
         accountId: accountId,
         account: account,
         createdAt: createdAt,
         lastUsedAt: lastUsedAt,
       );

  /// Returns a shallow copy of this [WebSessionRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  WebSessionRow copyWith({
    Object? id = _Undefined,
    String? sessionHash,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedWebSessionRow$account(),
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
  }) {
    return WebSessionRow(
      id: id is int? ? id : this.id,
      sessionHash: sessionHash ?? this.sessionHash,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is _is.UndefinedSentinel
          ? this.lastUsedAt
          : lastUsedAt,
    );
  }
}

class WebSessionRowUpdateTable extends _is.UpdateTable<WebSessionRowTable> {
  WebSessionRowUpdateTable(super.table);

  _is.ColumnValue<String, String> sessionHash(String value) =>
      _is.ColumnValue(table.sessionHash, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime? value) =>
      _is.ColumnValue(table.lastUsedAt, value);
}

class WebSessionRowTable extends _is.Table<int?> {
  WebSessionRowTable({super.tableRelation}) : super(tableName: 'web_session') {
    updateTable = WebSessionRowUpdateTable(this);
    sessionHash = _is.ColumnString('sessionHash', this);
    accountId = _is.ColumnUuid('accountId', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    lastUsedAt = _is.ColumnDateTime('lastUsedAt', this);
  }

  late final WebSessionRowUpdateTable updateTable;

  /// The hex SHA-256 of the atode_session cookie value.
  late final _is.ColumnString sessionHash;

  late final _is.ColumnUuid accountId;

  _iivzj9fr.AccountRowTable? _account;

  late final _is.ColumnDateTime createdAt;

  /// The last use, to the day. Null means no use after `createdAt`.
  late final _is.ColumnDateTime lastUsedAt;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: WebSessionRow.t.accountId,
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
    sessionHash,
    accountId,
    createdAt,
    lastUsedAt,
  ];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class WebSessionRowInclude extends _is.IncludeObject {
  WebSessionRowInclude._({_iivzj9fr.AccountRowInclude? account}) {
    _account = account;
  }

  _iivzj9fr.AccountRowInclude? _account;

  @override
  Map<String, _is.Include?> get includes => {'account': _account};

  @override
  _is.Table<int?> get table => WebSessionRow.t;
}

class WebSessionRowIncludeList extends _is.IncludeList {
  WebSessionRowIncludeList._({
    _is.WhereExpressionBuilder<WebSessionRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(WebSessionRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => WebSessionRow.t;
}

class WebSessionRowRepository {
  const WebSessionRowRepository._();

  final attachRow = const WebSessionRowAttachRowRepository._();

  /// Returns a list of [WebSessionRow]s matching the given query parameters.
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
  Future<List<WebSessionRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    WebSessionRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [WebSessionRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `WebSessionRow.t`.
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
  _ida.Stream<List<WebSessionRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    WebSessionRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [WebSessionRow] matching the given query parameters.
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
  Future<WebSessionRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? offset,
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    WebSessionRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [WebSessionRow] by its [id] or null if no such row exists.
  Future<WebSessionRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    WebSessionRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<WebSessionRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [WebSessionRow]s in the list and returns the inserted rows.
  ///
  /// The returned [WebSessionRow]s will have their `id` fields set.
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
  Future<List<WebSessionRow>> insert(
    _is.DatabaseSession session,
    List<WebSessionRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<WebSessionRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [WebSessionRow] and returns the inserted row.
  ///
  /// The returned [WebSessionRow] will have its `id` field set.
  Future<WebSessionRow> insertRow(
    _is.DatabaseSession session,
    WebSessionRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<WebSessionRow>(row, transaction: transaction);
  }

  /// Upserts all [WebSessionRow]s in the list and returns the resulting rows.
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
  /// The returned [WebSessionRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<WebSessionRow>> upsert(
    _is.DatabaseSession session,
    List<WebSessionRow> rows, {
    required _is.ColumnSelections<WebSessionRowTable> conflictColumns,
    _is.ColumnSelections<WebSessionRowTable>? updateColumns,
    _is.WhereExpressionBuilder<WebSessionRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<WebSessionRow>(
      rows,
      conflictColumns: conflictColumns(WebSessionRow.t),
      updateColumns: updateColumns?.call(WebSessionRow.t),
      updateWhere: updateWhere?.call(WebSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [WebSessionRow] and returns the resulting row.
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
  /// The returned [WebSessionRow] will have its `id` field set.
  Future<WebSessionRow?> upsertRow(
    _is.DatabaseSession session,
    WebSessionRow row, {
    required _is.ColumnSelections<WebSessionRowTable> conflictColumns,
    _is.ColumnSelections<WebSessionRowTable>? updateColumns,
    _is.WhereExpressionBuilder<WebSessionRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<WebSessionRow>(
      row,
      conflictColumns: conflictColumns(WebSessionRow.t),
      updateColumns: updateColumns?.call(WebSessionRow.t),
      updateWhere: updateWhere?.call(WebSessionRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [WebSessionRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<WebSessionRow>> update(
    _is.DatabaseSession session,
    List<WebSessionRow> rows, {
    _is.ColumnSelections<WebSessionRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<WebSessionRow>(
      rows,
      columns: columns?.call(WebSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [WebSessionRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<WebSessionRow> updateRow(
    _is.DatabaseSession session,
    WebSessionRow row, {
    _is.ColumnSelections<WebSessionRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<WebSessionRow>(
      row,
      columns: columns?.call(WebSessionRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [WebSessionRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<WebSessionRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<WebSessionRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<WebSessionRow>(
      id,
      columnValues: columnValues(WebSessionRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [WebSessionRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<WebSessionRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<WebSessionRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<WebSessionRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<WebSessionRow>(
      columnValues: columnValues(WebSessionRow.t.updateTable),
      where: where(WebSessionRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [WebSessionRow]s in the list and returns the deleted rows.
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
  Future<List<WebSessionRow>> delete(
    _is.DatabaseSession session,
    List<WebSessionRow> rows, {
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<WebSessionRow>(
      rows,
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [WebSessionRow].
  Future<WebSessionRow> deleteRow(
    _is.DatabaseSession session,
    WebSessionRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<WebSessionRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<WebSessionRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<WebSessionRowTable> where,
    _is.OrderByBuilder<WebSessionRowTable>? orderBy,
    _is.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<WebSessionRow>(
      where: where(WebSessionRow.t),
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [WebSessionRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<WebSessionRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<WebSessionRow>(
      where: where(WebSessionRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class WebSessionRowAttachRowRepository {
  const WebSessionRowAttachRowRepository._();

  /// Creates a relation between the given [WebSessionRow] and [AccountRow]
  /// by setting the [WebSessionRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _is.DatabaseSession session,
    WebSessionRow webSessionRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
  }) async {
    if (webSessionRow.id == null) {
      throw ArgumentError.notNull('webSessionRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $webSessionRow = webSessionRow.copyWith(accountId: account.id);
    await session.db.updateRow<WebSessionRow>(
      $webSessionRow,
      columns: [WebSessionRow.t.accountId],
      transaction: transaction,
    );
  }
}
