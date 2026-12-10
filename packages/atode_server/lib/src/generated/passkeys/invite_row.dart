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

import 'package:serverpod/serverpod.dart' as _i1;

/// An invite link (GH-53). Only the SHA-256 of the code is stored. It
/// works one time, until `expiresAt`.
abstract class InviteRow
    implements _i1.TableRow<_i1.UuidValue?>, _i1.ProtocolSerialization {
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
    _i1.UuidValue? id,
    required String codeHash,
    required String note,
    _i1.UuidValue? accountId,
    _i1.UuidValue? createdBy,
    required DateTime createdAt,
    required DateTime expiresAt,
    DateTime? usedAt,
    DateTime? canceledAt,
  }) = _InviteRowImpl;

  factory InviteRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return InviteRow(
      id: jsonSerialization['id'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      codeHash: jsonSerialization['codeHash'] as String,
      note: jsonSerialization['note'] as String,
      accountId: jsonSerialization['accountId'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['accountId']),
      createdBy: jsonSerialization['createdBy'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['createdBy']),
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      expiresAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['expiresAt'],
      ),
      usedAt: jsonSerialization['usedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['usedAt']),
      canceledAt: jsonSerialization['canceledAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['canceledAt']),
    );
  }

  static final t = InviteRowTable();

  static const db = InviteRowRepository._();

  @override
  _i1.UuidValue? id;

  /// The hex SHA-256 of the code.
  String codeHash;

  /// A note for the admin, such as the name of the person.
  String note;

  /// The account that gets one new passkey: a recovery invite. Null for
  /// an invite that makes a new account.
  _i1.UuidValue? accountId;

  /// The admin account that made it.
  _i1.UuidValue? createdBy;

  DateTime createdAt;

  DateTime expiresAt;

  DateTime? usedAt;

  DateTime? canceledAt;

  @override
  _i1.Table<_i1.UuidValue?> get table => t;

  /// Returns a shallow copy of this [InviteRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  InviteRow copyWith({
    _i1.UuidValue? id,
    String? codeHash,
    String? note,
    _i1.UuidValue? accountId,
    _i1.UuidValue? createdBy,
    DateTime? createdAt,
    DateTime? expiresAt,
    DateTime? usedAt,
    DateTime? canceledAt,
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
    _i1.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<InviteRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<InviteRowTable>? orderByList,
    InviteRowInclude? include,
  }) {
    return InviteRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(InviteRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(InviteRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _InviteRowImpl extends InviteRow {
  _InviteRowImpl({
    _i1.UuidValue? id,
    required String codeHash,
    required String note,
    _i1.UuidValue? accountId,
    _i1.UuidValue? createdBy,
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
  @_i1.useResult
  @override
  InviteRow copyWith({
    Object? id = _Undefined,
    String? codeHash,
    String? note,
    Object? accountId = _Undefined,
    Object? createdBy = _Undefined,
    DateTime? createdAt,
    DateTime? expiresAt,
    Object? usedAt = _Undefined,
    Object? canceledAt = _Undefined,
  }) {
    return InviteRow(
      id: id is _i1.UuidValue? ? id : this.id,
      codeHash: codeHash ?? this.codeHash,
      note: note ?? this.note,
      accountId: accountId is _i1.UuidValue? ? accountId : this.accountId,
      createdBy: createdBy is _i1.UuidValue? ? createdBy : this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      usedAt: usedAt is DateTime? ? usedAt : this.usedAt,
      canceledAt: canceledAt is DateTime? ? canceledAt : this.canceledAt,
    );
  }
}

class InviteRowUpdateTable extends _i1.UpdateTable<InviteRowTable> {
  InviteRowUpdateTable(super.table);

  _i1.ColumnValue<String, String> codeHash(String value) =>
      _i1.ColumnValue(table.codeHash, value);

  _i1.ColumnValue<String, String> note(String value) =>
      _i1.ColumnValue(table.note, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue? value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> createdBy(
    _i1.UuidValue? value,
  ) => _i1.ColumnValue(table.createdBy, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> expiresAt(DateTime value) =>
      _i1.ColumnValue(table.expiresAt, value);

  _i1.ColumnValue<DateTime, DateTime> usedAt(DateTime? value) =>
      _i1.ColumnValue(table.usedAt, value);

  _i1.ColumnValue<DateTime, DateTime> canceledAt(DateTime? value) =>
      _i1.ColumnValue(table.canceledAt, value);
}

class InviteRowTable extends _i1.Table<_i1.UuidValue?> {
  InviteRowTable({super.tableRelation}) : super(tableName: 'invite') {
    updateTable = InviteRowUpdateTable(this);
    codeHash = _i1.ColumnString('codeHash', this);
    note = _i1.ColumnString('note', this);
    accountId = _i1.ColumnUuid('accountId', this);
    createdBy = _i1.ColumnUuid('createdBy', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    expiresAt = _i1.ColumnDateTime('expiresAt', this);
    usedAt = _i1.ColumnDateTime('usedAt', this);
    canceledAt = _i1.ColumnDateTime('canceledAt', this);
  }

  late final InviteRowUpdateTable updateTable;

  /// The hex SHA-256 of the code.
  late final _i1.ColumnString codeHash;

  /// A note for the admin, such as the name of the person.
  late final _i1.ColumnString note;

  /// The account that gets one new passkey: a recovery invite. Null for
  /// an invite that makes a new account.
  late final _i1.ColumnUuid accountId;

  /// The admin account that made it.
  late final _i1.ColumnUuid createdBy;

  late final _i1.ColumnDateTime createdAt;

  late final _i1.ColumnDateTime expiresAt;

  late final _i1.ColumnDateTime usedAt;

  late final _i1.ColumnDateTime canceledAt;

  @override
  List<_i1.Column> get columns => [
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

class InviteRowInclude extends _i1.IncludeObject {
  InviteRowInclude._();

  @override
  Map<String, _i1.Include?> get includes => {};

  @override
  _i1.Table<_i1.UuidValue?> get table => InviteRow.t;
}

class InviteRowIncludeList extends _i1.IncludeList {
  InviteRowIncludeList._({
    _i1.WhereExpressionBuilder<InviteRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(InviteRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<_i1.UuidValue?> get table => InviteRow.t;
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<InviteRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<InviteRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<InviteRow>(
      where: where?.call(InviteRow.t),
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<InviteRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<InviteRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<InviteRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<InviteRow>(
      where: where?.call(InviteRow.t),
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [InviteRow] by its [id] or null if no such row exists.
  Future<InviteRow?> findById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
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
  Future<List<InviteRow>> insert(
    _i1.DatabaseSession session,
    List<InviteRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<InviteRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [InviteRow] and returns the inserted row.
  ///
  /// The returned [InviteRow] will have its `id` field set.
  Future<InviteRow> insertRow(
    _i1.DatabaseSession session,
    InviteRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<InviteRow>(row, transaction: transaction);
  }

  /// Updates all [InviteRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<InviteRow>> update(
    _i1.DatabaseSession session,
    List<InviteRow> rows, {
    _i1.ColumnSelections<InviteRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<InviteRow>(
      rows,
      columns: columns?.call(InviteRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [InviteRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<InviteRow> updateRow(
    _i1.DatabaseSession session,
    InviteRow row, {
    _i1.ColumnSelections<InviteRowTable>? columns,
    _i1.Transaction? transaction,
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
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    required _i1.ColumnValueListBuilder<InviteRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<InviteRow>(
      id,
      columnValues: columnValues(InviteRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [InviteRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<InviteRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<InviteRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<InviteRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<InviteRowTable>? orderBy,
    _i1.OrderByListBuilder<InviteRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<InviteRow>(
      columnValues: columnValues(InviteRow.t.updateTable),
      where: where(InviteRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(InviteRow.t),
      orderByList: orderByList?.call(InviteRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [InviteRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<InviteRow>> delete(
    _i1.DatabaseSession session,
    List<InviteRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<InviteRow>(rows, transaction: transaction);
  }

  /// Deletes a single [InviteRow].
  Future<InviteRow> deleteRow(
    _i1.DatabaseSession session,
    InviteRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<InviteRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<InviteRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<InviteRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<InviteRow>(
      where: where(InviteRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<InviteRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<InviteRow>(
      where: where?.call(InviteRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [InviteRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<InviteRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<InviteRow>(
      where: where(InviteRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
