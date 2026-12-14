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

import '../accounts/client_row.dart' as _ilor8upl;

/// An API token of a client. Only the SHA-256 of the token is stored (M8).
abstract class ApiTokenRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  ApiTokenRow._({
    this.id,
    required this.tokenHash,
    required this.clientId,
    this.client,
    required this.createdAt,
    this.lastUsedAt,
    this.revokedAt,
  });

  factory ApiTokenRow({
    int? id,
    required String tokenHash,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    DateTime? revokedAt,
  }) = _ApiTokenRowImpl;

  factory ApiTokenRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return ApiTokenRow(
      id: jsonSerialization['id'] as int?,
      tokenHash: jsonSerialization['tokenHash'] as String,
      clientId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      client: jsonSerialization['client'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_ilor8upl.ClientRow>(
              jsonSerialization['client'],
            ),
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
      revokedAt: jsonSerialization['revokedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['revokedAt']),
    );
  }

  static final t = ApiTokenRowTable();

  static const db = ApiTokenRowRepository._();

  @override
  int? id;

  /// The hex SHA-256 of the whole token.
  String tokenHash;

  _is.UuidValue clientId;

  _ilor8upl.ClientRow? client;

  DateTime createdAt;

  DateTime? lastUsedAt;

  DateTime? revokedAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [ApiTokenRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  ApiTokenRow copyWith({
    int? id,
    String? tokenHash,
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedApiTokenRow$client(),
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
    DateTime? revokedAt = const _is.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ApiTokenRow',
      if (id != null) 'id': id,
      'tokenHash': tokenHash,
      'clientId': clientId.toJson(),
      if (client != null) 'client': client?.toJson(),
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
      if (revokedAt != null) 'revokedAt': revokedAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static ApiTokenRowInclude include({_ilor8upl.ClientRowInclude? client}) {
    return ApiTokenRowInclude._(client: client);
  }

  static ApiTokenRowIncludeList includeList({
    _is.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    ApiTokenRowInclude? include,
  }) {
    return ApiTokenRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedApiTokenRow$client extends _is.UndefinedSentinel
    implements _ilor8upl.ClientRow {
  const _UndefinedApiTokenRow$client();
}

class _ApiTokenRowImpl extends ApiTokenRow {
  _ApiTokenRowImpl({
    int? id,
    required String tokenHash,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    DateTime? revokedAt,
  }) : super._(
         id: id,
         tokenHash: tokenHash,
         clientId: clientId,
         client: client,
         createdAt: createdAt,
         lastUsedAt: lastUsedAt,
         revokedAt: revokedAt,
       );

  /// Returns a shallow copy of this [ApiTokenRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  ApiTokenRow copyWith({
    Object? id = _Undefined,
    String? tokenHash,
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedApiTokenRow$client(),
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
    DateTime? revokedAt = const _is.$UndefinedDateTime(),
  }) {
    return ApiTokenRow(
      id: id is int? ? id : this.id,
      tokenHash: tokenHash ?? this.tokenHash,
      clientId: clientId ?? this.clientId,
      client: client is _is.UndefinedSentinel
          ? this.client?.copyWith()
          : client,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is _is.UndefinedSentinel
          ? this.lastUsedAt
          : lastUsedAt,
      revokedAt: revokedAt is _is.UndefinedSentinel
          ? this.revokedAt
          : revokedAt,
    );
  }
}

class ApiTokenRowUpdateTable extends _is.UpdateTable<ApiTokenRowTable> {
  ApiTokenRowUpdateTable(super.table);

  _is.ColumnValue<String, String> tokenHash(String value) =>
      _is.ColumnValue(table.tokenHash, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> clientId(_is.UuidValue value) =>
      _is.ColumnValue(table.clientId, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime? value) =>
      _is.ColumnValue(table.lastUsedAt, value);

  _is.ColumnValue<DateTime, DateTime> revokedAt(DateTime? value) =>
      _is.ColumnValue(table.revokedAt, value);
}

class ApiTokenRowTable extends _is.Table<int?> {
  ApiTokenRowTable({super.tableRelation}) : super(tableName: 'api_token') {
    updateTable = ApiTokenRowUpdateTable(this);
    tokenHash = _is.ColumnString('tokenHash', this);
    clientId = _is.ColumnUuid('clientId', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    lastUsedAt = _is.ColumnDateTime('lastUsedAt', this);
    revokedAt = _is.ColumnDateTime('revokedAt', this);
  }

  late final ApiTokenRowUpdateTable updateTable;

  /// The hex SHA-256 of the whole token.
  late final _is.ColumnString tokenHash;

  late final _is.ColumnUuid clientId;

  _ilor8upl.ClientRowTable? _client;

  late final _is.ColumnDateTime createdAt;

  late final _is.ColumnDateTime lastUsedAt;

  late final _is.ColumnDateTime revokedAt;

  _ilor8upl.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _is.createRelationTable(
      relationFieldName: 'client',
      field: ApiTokenRow.t.clientId,
      foreignField: _ilor8upl.ClientRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _ilor8upl.ClientRowTable(tableRelation: foreignTableRelation),
    );
    return _client!;
  }

  @override
  List<_is.Column> get columns => [
    id,
    tokenHash,
    clientId,
    createdAt,
    lastUsedAt,
    revokedAt,
  ];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class ApiTokenRowInclude extends _is.IncludeObject {
  ApiTokenRowInclude._({_ilor8upl.ClientRowInclude? client}) {
    _client = client;
  }

  _ilor8upl.ClientRowInclude? _client;

  @override
  Map<String, _is.Include?> get includes => {'client': _client};

  @override
  _is.Table<int?> get table => ApiTokenRow.t;
}

class ApiTokenRowIncludeList extends _is.IncludeList {
  ApiTokenRowIncludeList._({
    _is.WhereExpressionBuilder<ApiTokenRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(ApiTokenRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => ApiTokenRow.t;
}

class ApiTokenRowRepository {
  const ApiTokenRowRepository._();

  final attachRow = const ApiTokenRowAttachRowRepository._();

  /// Returns a list of [ApiTokenRow]s matching the given query parameters.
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
  Future<List<ApiTokenRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _is.Transaction? transaction,
    ApiTokenRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [ApiTokenRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `ApiTokenRow.t`.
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
  _ida.Stream<List<ApiTokenRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    ApiTokenRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [ApiTokenRow] matching the given query parameters.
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
  Future<ApiTokenRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? offset,
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _is.Transaction? transaction,
    ApiTokenRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [ApiTokenRow] by its [id] or null if no such row exists.
  Future<ApiTokenRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    ApiTokenRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<ApiTokenRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [ApiTokenRow]s in the list and returns the inserted rows.
  ///
  /// The returned [ApiTokenRow]s will have their `id` fields set.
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
  Future<List<ApiTokenRow>> insert(
    _is.DatabaseSession session,
    List<ApiTokenRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<ApiTokenRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [ApiTokenRow] and returns the inserted row.
  ///
  /// The returned [ApiTokenRow] will have its `id` field set.
  Future<ApiTokenRow> insertRow(
    _is.DatabaseSession session,
    ApiTokenRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<ApiTokenRow>(row, transaction: transaction);
  }

  /// Upserts all [ApiTokenRow]s in the list and returns the resulting rows.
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
  /// The returned [ApiTokenRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ApiTokenRow>> upsert(
    _is.DatabaseSession session,
    List<ApiTokenRow> rows, {
    required _is.ColumnSelections<ApiTokenRowTable> conflictColumns,
    _is.ColumnSelections<ApiTokenRowTable>? updateColumns,
    _is.WhereExpressionBuilder<ApiTokenRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<ApiTokenRow>(
      rows,
      conflictColumns: conflictColumns(ApiTokenRow.t),
      updateColumns: updateColumns?.call(ApiTokenRow.t),
      updateWhere: updateWhere?.call(ApiTokenRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [ApiTokenRow] and returns the resulting row.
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
  /// The returned [ApiTokenRow] will have its `id` field set.
  Future<ApiTokenRow?> upsertRow(
    _is.DatabaseSession session,
    ApiTokenRow row, {
    required _is.ColumnSelections<ApiTokenRowTable> conflictColumns,
    _is.ColumnSelections<ApiTokenRowTable>? updateColumns,
    _is.WhereExpressionBuilder<ApiTokenRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<ApiTokenRow>(
      row,
      conflictColumns: conflictColumns(ApiTokenRow.t),
      updateColumns: updateColumns?.call(ApiTokenRow.t),
      updateWhere: updateWhere?.call(ApiTokenRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [ApiTokenRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ApiTokenRow>> update(
    _is.DatabaseSession session,
    List<ApiTokenRow> rows, {
    _is.ColumnSelections<ApiTokenRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<ApiTokenRow>(
      rows,
      columns: columns?.call(ApiTokenRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [ApiTokenRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<ApiTokenRow> updateRow(
    _is.DatabaseSession session,
    ApiTokenRow row, {
    _is.ColumnSelections<ApiTokenRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<ApiTokenRow>(
      row,
      columns: columns?.call(ApiTokenRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [ApiTokenRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<ApiTokenRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<ApiTokenRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<ApiTokenRow>(
      id,
      columnValues: columnValues(ApiTokenRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [ApiTokenRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ApiTokenRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<ApiTokenRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<ApiTokenRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<ApiTokenRow>(
      columnValues: columnValues(ApiTokenRow.t.updateTable),
      where: where(ApiTokenRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [ApiTokenRow]s in the list and returns the deleted rows.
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
  Future<List<ApiTokenRow>> delete(
    _is.DatabaseSession session,
    List<ApiTokenRow> rows, {
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<ApiTokenRow>(
      rows,
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [ApiTokenRow].
  Future<ApiTokenRow> deleteRow(
    _is.DatabaseSession session,
    ApiTokenRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<ApiTokenRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ApiTokenRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<ApiTokenRowTable> where,
    _is.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _is.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<ApiTokenRow>(
      where: where(ApiTokenRow.t),
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [ApiTokenRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<ApiTokenRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<ApiTokenRow>(
      where: where(ApiTokenRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class ApiTokenRowAttachRowRepository {
  const ApiTokenRowAttachRowRepository._();

  /// Creates a relation between the given [ApiTokenRow] and [ClientRow]
  /// by setting the [ApiTokenRow]'s foreign key `clientId` to refer to the [ClientRow].
  Future<void> client(
    _is.DatabaseSession session,
    ApiTokenRow apiTokenRow,
    _ilor8upl.ClientRow client, {
    _is.Transaction? transaction,
  }) async {
    if (apiTokenRow.id == null) {
      throw ArgumentError.notNull('apiTokenRow.id');
    }
    if (client.id == null) {
      throw ArgumentError.notNull('client.id');
    }

    var $apiTokenRow = apiTokenRow.copyWith(clientId: client.id);
    await session.db.updateRow<ApiTokenRow>(
      $apiTokenRow,
      columns: [ApiTokenRow.t.clientId],
      transaction: transaction,
    );
  }
}
