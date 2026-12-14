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

/// An invite link (GH-53). Only the SHA-256 of the code is stored. It
/// works one time, until `expiresAt`.
abstract class InviteRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
  InviteRow._({
    this.id,
    required this.codeHash,
    required this.note,
    this.accountId,
    this.createdBy,
    required this.createdAt,
    required this.expiresAt,
    this.usedAt,
    this.canceledAt,
  });

  factory InviteRow({
    _is.UuidValue? id,
    required String codeHash,
    required String note,
    _is.UuidValue? accountId,
    _is.UuidValue? createdBy,
    required DateTime createdAt,
    required DateTime expiresAt,
    DateTime? usedAt,
    DateTime? canceledAt,
  }) = _InviteRowImpl;

  factory InviteRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return InviteRow(
      id: jsonSerialization['id'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      codeHash: jsonSerialization['codeHash'] as String,
      note: jsonSerialization['note'] as String,
      accountId: jsonSerialization['accountId'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['accountId']),
      createdBy: jsonSerialization['createdBy'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['createdBy']),
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      expiresAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['expiresAt'],
      ),
      usedAt: jsonSerialization['usedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['usedAt']),
      canceledAt: jsonSerialization['canceledAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['canceledAt']),
    );
  }

  static final t = InviteRowTable();

  static const db = InviteRowRepository._();

  @override
  _is.UuidValue? id;

  /// The hex SHA-256 of the code.
  String codeHash;

  /// A note for the admin, such as the name of the person.
  String note;

  /// The account that gets one new passkey: a recovery invite. Null for
  /// an invite that makes a new account.
  _is.UuidValue? accountId;

  /// The admin account that made it.
  _is.UuidValue? createdBy;

  DateTime createdAt;

  DateTime expiresAt;

  DateTime? usedAt;

  DateTime? canceledAt;

  @override
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [InviteRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  InviteRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    String? codeHash,
    String? note,
    _is.UuidValue? accountId = const _is.$UndefinedUuidValue(),
    _is.UuidValue? createdBy = const _is.$UndefinedUuidValue(),
    DateTime? createdAt,
    DateTime? expiresAt,
    DateTime? usedAt = const _is.$UndefinedDateTime(),
    DateTime? canceledAt = const _is.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'InviteRow',
      if (id != null) 'id': id?.toJson(),
      'codeHash': codeHash,
      'note': note,
      if (accountId != null) 'accountId': accountId?.toJson(),
      if (createdBy != null) 'createdBy': createdBy?.toJson(),
      'createdAt': createdAt.toJson(),
      'expiresAt': expiresAt.toJson(),
      if (usedAt != null) 'usedAt': usedAt?.toJson(),
      if (canceledAt != null) 'canceledAt': canceledAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static InviteRowInclude include() {
    return InviteRowInclude._();
  }

  static InviteRowIncludeList includeList({
    _is.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    InviteRowInclude? include,
  }) {
    return InviteRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _InviteRowImpl extends InviteRow {
  _InviteRowImpl({
    _is.UuidValue? id,
    required String codeHash,
    required String note,
    _is.UuidValue? accountId,
    _is.UuidValue? createdBy,
    required DateTime createdAt,
    required DateTime expiresAt,
    DateTime? usedAt,
    DateTime? canceledAt,
  }) : super._(
         id: id,
         codeHash: codeHash,
         note: note,
         accountId: accountId,
         createdBy: createdBy,
         createdAt: createdAt,
         expiresAt: expiresAt,
         usedAt: usedAt,
         canceledAt: canceledAt,
       );

  /// Returns a shallow copy of this [InviteRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  InviteRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    String? codeHash,
    String? note,
    _is.UuidValue? accountId = const _is.$UndefinedUuidValue(),
    _is.UuidValue? createdBy = const _is.$UndefinedUuidValue(),
    DateTime? createdAt,
    DateTime? expiresAt,
    DateTime? usedAt = const _is.$UndefinedDateTime(),
    DateTime? canceledAt = const _is.$UndefinedDateTime(),
  }) {
    return InviteRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      codeHash: codeHash ?? this.codeHash,
      note: note ?? this.note,
      accountId: accountId is _is.UndefinedSentinel
          ? this.accountId
          : accountId,
      createdBy: createdBy is _is.UndefinedSentinel
          ? this.createdBy
          : createdBy,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      usedAt: usedAt is _is.UndefinedSentinel ? this.usedAt : usedAt,
      canceledAt: canceledAt is _is.UndefinedSentinel
          ? this.canceledAt
          : canceledAt,
    );
  }
}

class InviteRowUpdateTable extends _is.UpdateTable<InviteRowTable> {
  InviteRowUpdateTable(super.table);

  _is.ColumnValue<String, String> codeHash(String value) =>
      _is.ColumnValue(table.codeHash, value);

  _is.ColumnValue<String, String> note(String value) =>
      _is.ColumnValue(table.note, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue? value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> createdBy(
    _is.UuidValue? value,
  ) => _is.ColumnValue(table.createdBy, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> expiresAt(DateTime value) =>
      _is.ColumnValue(table.expiresAt, value);

  _is.ColumnValue<DateTime, DateTime> usedAt(DateTime? value) =>
      _is.ColumnValue(table.usedAt, value);

  _is.ColumnValue<DateTime, DateTime> canceledAt(DateTime? value) =>
      _is.ColumnValue(table.canceledAt, value);
}

class InviteRowTable extends _is.Table<_is.UuidValue?> {
  InviteRowTable({super.tableRelation}) : super(tableName: 'invite') {
    updateTable = InviteRowUpdateTable(this);
    codeHash = _is.ColumnString('codeHash', this);
    note = _is.ColumnString('note', this);
    accountId = _is.ColumnUuid('accountId', this);
    createdBy = _is.ColumnUuid('createdBy', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    expiresAt = _is.ColumnDateTime('expiresAt', this);
    usedAt = _is.ColumnDateTime('usedAt', this);
    canceledAt = _is.ColumnDateTime('canceledAt', this);
  }

  late final InviteRowUpdateTable updateTable;

  /// The hex SHA-256 of the code.
  late final _is.ColumnString codeHash;

  /// A note for the admin, such as the name of the person.
  late final _is.ColumnString note;

  /// The account that gets one new passkey: a recovery invite. Null for
  /// an invite that makes a new account.
  late final _is.ColumnUuid accountId;

  /// The admin account that made it.
  late final _is.ColumnUuid createdBy;

  late final _is.ColumnDateTime createdAt;

  late final _is.ColumnDateTime expiresAt;

  late final _is.ColumnDateTime usedAt;

  late final _is.ColumnDateTime canceledAt;

  @override
  List<_is.Column> get columns => [
    id,
    codeHash,
    note,
    accountId,
    createdBy,
    createdAt,
    expiresAt,
    usedAt,
    canceledAt,
  ];
}

class InviteRowInclude extends _is.IncludeObject {
  InviteRowInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<_is.UuidValue?> get table => InviteRow.t;
}

class InviteRowIncludeList extends _is.IncludeList {
  InviteRowIncludeList._({
    _is.WhereExpressionBuilder<InviteRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(InviteRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => InviteRow.t;
}

class InviteRowRepository {
  const InviteRowRepository._();

  /// Returns a list of [InviteRow]s matching the given query parameters.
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
  Future<List<InviteRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<InviteRow>(
      where: where?.call(InviteRow.t),
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [InviteRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `InviteRow.t`.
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
  _ida.Stream<List<InviteRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<InviteRow>(
      where: where?.call(InviteRow.t),
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [InviteRow] matching the given query parameters.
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
  Future<InviteRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<InviteRowTable>? where,
    int? offset,
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<InviteRow>(
      where: where?.call(InviteRow.t),
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [InviteRow] by its [id] or null if no such row exists.
  Future<InviteRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<InviteRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [InviteRow]s in the list and returns the inserted rows.
  ///
  /// The returned [InviteRow]s will have their `id` fields set.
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
  Future<List<InviteRow>> insert(
    _is.DatabaseSession session,
    List<InviteRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<InviteRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [InviteRow] and returns the inserted row.
  ///
  /// The returned [InviteRow] will have its `id` field set.
  Future<InviteRow> insertRow(
    _is.DatabaseSession session,
    InviteRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<InviteRow>(row, transaction: transaction);
  }

  /// Upserts all [InviteRow]s in the list and returns the resulting rows.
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
  /// The returned [InviteRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<InviteRow>> upsert(
    _is.DatabaseSession session,
    List<InviteRow> rows, {
    required _is.ColumnSelections<InviteRowTable> conflictColumns,
    _is.ColumnSelections<InviteRowTable>? updateColumns,
    _is.WhereExpressionBuilder<InviteRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<InviteRow>(
      rows,
      conflictColumns: conflictColumns(InviteRow.t),
      updateColumns: updateColumns?.call(InviteRow.t),
      updateWhere: updateWhere?.call(InviteRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [InviteRow] and returns the resulting row.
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
  /// The returned [InviteRow] will have its `id` field set.
  Future<InviteRow?> upsertRow(
    _is.DatabaseSession session,
    InviteRow row, {
    required _is.ColumnSelections<InviteRowTable> conflictColumns,
    _is.ColumnSelections<InviteRowTable>? updateColumns,
    _is.WhereExpressionBuilder<InviteRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<InviteRow>(
      row,
      conflictColumns: conflictColumns(InviteRow.t),
      updateColumns: updateColumns?.call(InviteRow.t),
      updateWhere: updateWhere?.call(InviteRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [InviteRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<InviteRow>> update(
    _is.DatabaseSession session,
    List<InviteRow> rows, {
    _is.ColumnSelections<InviteRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<InviteRow>(
      rows,
      columns: columns?.call(InviteRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [InviteRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<InviteRow> updateRow(
    _is.DatabaseSession session,
    InviteRow row, {
    _is.ColumnSelections<InviteRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<InviteRow>(
      row,
      columns: columns?.call(InviteRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [InviteRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<InviteRow?> updateById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<InviteRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<InviteRow>(
      id,
      columnValues: columnValues(InviteRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [InviteRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<InviteRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<InviteRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<InviteRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<InviteRow>(
      columnValues: columnValues(InviteRow.t.updateTable),
      where: where(InviteRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [InviteRow]s in the list and returns the deleted rows.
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
  Future<List<InviteRow>> delete(
    _is.DatabaseSession session,
    List<InviteRow> rows, {
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<InviteRow>(
      rows,
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [InviteRow].
  Future<InviteRow> deleteRow(
    _is.DatabaseSession session,
    InviteRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<InviteRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<InviteRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<InviteRowTable> where,
    _is.OrderByBuilder<InviteRowTable>? orderBy,
    _is.OrderByListBuilder<InviteRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<InviteRow>(
      where: where(InviteRow.t),
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<InviteRow>(
      where: where?.call(InviteRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [InviteRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<InviteRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<InviteRow>(
      where: where(InviteRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
