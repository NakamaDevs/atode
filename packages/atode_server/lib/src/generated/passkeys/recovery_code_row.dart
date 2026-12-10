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
// ignore_for_file: unnecessary_null_comparison

import 'package:serverpod/serverpod.dart' as _i1;

import '../accounts/account_row.dart' as _i2;

import 'package:atode_server/src/generated/protocol.dart' as _i3;

/// The saved recovery code of an account (GH-53). Only the SHA-256 of
/// the code is stored. An account has at most one.
abstract class RecoveryCodeRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
  RecoveryCodeRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.codeHash,
    required this.createdAt,
  });

  factory RecoveryCodeRow({
    int? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String codeHash,
    required DateTime createdAt,
  }) = _RecoveryCodeRowImpl;

  factory RecoveryCodeRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return RecoveryCodeRow(
      id: jsonSerialization['id'] as int?,
      accountId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.AccountRow>(
              jsonSerialization['account'],
            ),
      codeHash: jsonSerialization['codeHash'] as String,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = RecoveryCodeRowTable();

  static const db = RecoveryCodeRowRepository._();

  @override
  int? id;

  _i1.UuidValue accountId;

  _i2.AccountRow? account;

  /// The hex SHA-256 of the code, without its hyphens, in upper case.
  String codeHash;

  DateTime createdAt;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [RecoveryCodeRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  RecoveryCodeRow copyWith({
    int? id,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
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

  static RecoveryCodeRowInclude include({_i2.AccountRowInclude? account}) {
    return RecoveryCodeRowInclude._(account: account);
  }

  static RecoveryCodeRowIncludeList includeList({
    _i1.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    RecoveryCodeRowInclude? include,
  }) {
    return RecoveryCodeRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _RecoveryCodeRowImpl extends RecoveryCodeRow {
  _RecoveryCodeRowImpl({
    int? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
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
  @_i1.useResult
  @override
  RecoveryCodeRow copyWith({
    Object? id = _Undefined,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    String? codeHash,
    DateTime? createdAt,
  }) {
    return RecoveryCodeRow(
      id: id is int? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      codeHash: codeHash ?? this.codeHash,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class RecoveryCodeRowUpdateTable extends _i1.UpdateTable<RecoveryCodeRowTable> {
  RecoveryCodeRowUpdateTable(super.table);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> codeHash(String value) =>
      _i1.ColumnValue(table.codeHash, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);
}

class RecoveryCodeRowTable extends _i1.Table<int?> {
  RecoveryCodeRowTable({super.tableRelation})
    : super(tableName: 'recovery_code') {
    updateTable = RecoveryCodeRowUpdateTable(this);
    accountId = _i1.ColumnUuid('accountId', this);
    codeHash = _i1.ColumnString('codeHash', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
  }

  late final RecoveryCodeRowUpdateTable updateTable;

  late final _i1.ColumnUuid accountId;

  _i2.AccountRowTable? _account;

  /// The hex SHA-256 of the code, without its hyphens, in upper case.
  late final _i1.ColumnString codeHash;

  late final _i1.ColumnDateTime createdAt;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: RecoveryCodeRow.t.accountId,
      foreignField: _i2.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _i2.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  @override
  List<_i1.Column> get columns => [id, accountId, codeHash, createdAt];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class RecoveryCodeRowInclude extends _i1.IncludeObject {
  RecoveryCodeRowInclude._({_i2.AccountRowInclude? account}) {
    _account = account;
  }

  _i2.AccountRowInclude? _account;

  @override
  Map<String, _i1.Include?> get includes => {'account': _account};

  @override
  _i1.Table<int?> get table => RecoveryCodeRow.t;
}

class RecoveryCodeRowIncludeList extends _i1.IncludeList {
  RecoveryCodeRowIncludeList._({
    _i1.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(RecoveryCodeRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => RecoveryCodeRow.t;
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _i1.Transaction? transaction,
    RecoveryCodeRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    _i1.Transaction? transaction,
    RecoveryCodeRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [RecoveryCodeRow] by its [id] or null if no such row exists.
  Future<RecoveryCodeRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    RecoveryCodeRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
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
  Future<List<RecoveryCodeRow>> insert(
    _i1.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<RecoveryCodeRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [RecoveryCodeRow] and returns the inserted row.
  ///
  /// The returned [RecoveryCodeRow] will have its `id` field set.
  Future<RecoveryCodeRow> insertRow(
    _i1.DatabaseSession session,
    RecoveryCodeRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<RecoveryCodeRow>(row, transaction: transaction);
  }

  /// Updates all [RecoveryCodeRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<RecoveryCodeRow>> update(
    _i1.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    _i1.ColumnSelections<RecoveryCodeRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<RecoveryCodeRow>(
      rows,
      columns: columns?.call(RecoveryCodeRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [RecoveryCodeRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<RecoveryCodeRow> updateRow(
    _i1.DatabaseSession session,
    RecoveryCodeRow row, {
    _i1.ColumnSelections<RecoveryCodeRowTable>? columns,
    _i1.Transaction? transaction,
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
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<RecoveryCodeRowUpdateTable>
    columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<RecoveryCodeRow>(
      id,
      columnValues: columnValues(RecoveryCodeRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [RecoveryCodeRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<RecoveryCodeRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<RecoveryCodeRowUpdateTable>
    columnValues,
    required _i1.WhereExpressionBuilder<RecoveryCodeRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<RecoveryCodeRowTable>? orderBy,
    _i1.OrderByListBuilder<RecoveryCodeRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<RecoveryCodeRow>(
      columnValues: columnValues(RecoveryCodeRow.t.updateTable),
      where: where(RecoveryCodeRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(RecoveryCodeRow.t),
      orderByList: orderByList?.call(RecoveryCodeRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [RecoveryCodeRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<RecoveryCodeRow>> delete(
    _i1.DatabaseSession session,
    List<RecoveryCodeRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<RecoveryCodeRow>(rows, transaction: transaction);
  }

  /// Deletes a single [RecoveryCodeRow].
  Future<RecoveryCodeRow> deleteRow(
    _i1.DatabaseSession session,
    RecoveryCodeRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<RecoveryCodeRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<RecoveryCodeRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<RecoveryCodeRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<RecoveryCodeRow>(
      where: where(RecoveryCodeRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<RecoveryCodeRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<RecoveryCodeRow>(
      where: where?.call(RecoveryCodeRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [RecoveryCodeRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<RecoveryCodeRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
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
    _i1.DatabaseSession session,
    RecoveryCodeRow recoveryCodeRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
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
