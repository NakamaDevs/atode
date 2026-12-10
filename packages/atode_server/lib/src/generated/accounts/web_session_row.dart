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

/// A web app session. Only the SHA-256 of the cookie value is stored (M8).
/// It has no expiry time: it is valid while its last use is inside the
/// idle limit (GH-54). An admin session ends a fixed time after `createdAt`.
abstract class WebSessionRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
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
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) = _WebSessionRowImpl;

  factory WebSessionRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return WebSessionRow(
      id: jsonSerialization['id'] as int?,
      sessionHash: jsonSerialization['sessionHash'] as String,
      accountId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.AccountRow>(
              jsonSerialization['account'],
            ),
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
    );
  }

  static final t = WebSessionRowTable();

  static const db = WebSessionRowRepository._();

  @override
  int? id;

  /// The hex SHA-256 of the atode_session cookie value.
  String sessionHash;

  _i1.UuidValue accountId;

  _i2.AccountRow? account;

  DateTime createdAt;

  /// The last use, to the day. Null means no use after `createdAt`.
  DateTime? lastUsedAt;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [WebSessionRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  WebSessionRow copyWith({
    int? id,
    String? sessionHash,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
    DateTime? createdAt,
    DateTime? lastUsedAt,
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

  static WebSessionRowInclude include({_i2.AccountRowInclude? account}) {
    return WebSessionRowInclude._(account: account);
  }

  static WebSessionRowIncludeList includeList({
    _i1.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<WebSessionRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<WebSessionRowTable>? orderByList,
    WebSessionRowInclude? include,
  }) {
    return WebSessionRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(WebSessionRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(WebSessionRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _WebSessionRowImpl extends WebSessionRow {
  _WebSessionRowImpl({
    int? id,
    required String sessionHash,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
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
  @_i1.useResult
  @override
  WebSessionRow copyWith({
    Object? id = _Undefined,
    String? sessionHash,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    DateTime? createdAt,
    Object? lastUsedAt = _Undefined,
  }) {
    return WebSessionRow(
      id: id is int? ? id : this.id,
      sessionHash: sessionHash ?? this.sessionHash,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is DateTime? ? lastUsedAt : this.lastUsedAt,
    );
  }
}

class WebSessionRowUpdateTable extends _i1.UpdateTable<WebSessionRowTable> {
  WebSessionRowUpdateTable(super.table);

  _i1.ColumnValue<String, String> sessionHash(String value) =>
      _i1.ColumnValue(table.sessionHash, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime? value) =>
      _i1.ColumnValue(table.lastUsedAt, value);
}

class WebSessionRowTable extends _i1.Table<int?> {
  WebSessionRowTable({super.tableRelation}) : super(tableName: 'web_session') {
    updateTable = WebSessionRowUpdateTable(this);
    sessionHash = _i1.ColumnString('sessionHash', this);
    accountId = _i1.ColumnUuid('accountId', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    lastUsedAt = _i1.ColumnDateTime('lastUsedAt', this);
  }

  late final WebSessionRowUpdateTable updateTable;

  /// The hex SHA-256 of the atode_session cookie value.
  late final _i1.ColumnString sessionHash;

  late final _i1.ColumnUuid accountId;

  _i2.AccountRowTable? _account;

  late final _i1.ColumnDateTime createdAt;

  /// The last use, to the day. Null means no use after `createdAt`.
  late final _i1.ColumnDateTime lastUsedAt;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: WebSessionRow.t.accountId,
      foreignField: _i2.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _i2.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  @override
  List<_i1.Column> get columns => [
    id,
    sessionHash,
    accountId,
    createdAt,
    lastUsedAt,
  ];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class WebSessionRowInclude extends _i1.IncludeObject {
  WebSessionRowInclude._({_i2.AccountRowInclude? account}) {
    _account = account;
  }

  _i2.AccountRowInclude? _account;

  @override
  Map<String, _i1.Include?> get includes => {'account': _account};

  @override
  _i1.Table<int?> get table => WebSessionRow.t;
}

class WebSessionRowIncludeList extends _i1.IncludeList {
  WebSessionRowIncludeList._({
    _i1.WhereExpressionBuilder<WebSessionRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(WebSessionRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => WebSessionRow.t;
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<WebSessionRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _i1.Transaction? transaction,
    WebSessionRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<WebSessionRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<WebSessionRowTable>? orderByList,
    _i1.Transaction? transaction,
    WebSessionRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [WebSessionRow] by its [id] or null if no such row exists.
  Future<WebSessionRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    WebSessionRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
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
  Future<List<WebSessionRow>> insert(
    _i1.DatabaseSession session,
    List<WebSessionRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<WebSessionRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [WebSessionRow] and returns the inserted row.
  ///
  /// The returned [WebSessionRow] will have its `id` field set.
  Future<WebSessionRow> insertRow(
    _i1.DatabaseSession session,
    WebSessionRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<WebSessionRow>(row, transaction: transaction);
  }

  /// Updates all [WebSessionRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<WebSessionRow>> update(
    _i1.DatabaseSession session,
    List<WebSessionRow> rows, {
    _i1.ColumnSelections<WebSessionRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<WebSessionRow>(
      rows,
      columns: columns?.call(WebSessionRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [WebSessionRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<WebSessionRow> updateRow(
    _i1.DatabaseSession session,
    WebSessionRow row, {
    _i1.ColumnSelections<WebSessionRowTable>? columns,
    _i1.Transaction? transaction,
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
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<WebSessionRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<WebSessionRow>(
      id,
      columnValues: columnValues(WebSessionRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [WebSessionRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<WebSessionRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<WebSessionRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<WebSessionRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<WebSessionRowTable>? orderBy,
    _i1.OrderByListBuilder<WebSessionRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<WebSessionRow>(
      columnValues: columnValues(WebSessionRow.t.updateTable),
      where: where(WebSessionRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(WebSessionRow.t),
      orderByList: orderByList?.call(WebSessionRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [WebSessionRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<WebSessionRow>> delete(
    _i1.DatabaseSession session,
    List<WebSessionRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<WebSessionRow>(rows, transaction: transaction);
  }

  /// Deletes a single [WebSessionRow].
  Future<WebSessionRow> deleteRow(
    _i1.DatabaseSession session,
    WebSessionRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<WebSessionRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<WebSessionRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<WebSessionRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<WebSessionRow>(
      where: where(WebSessionRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<WebSessionRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<WebSessionRow>(
      where: where?.call(WebSessionRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [WebSessionRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<WebSessionRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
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
    _i1.DatabaseSession session,
    WebSessionRow webSessionRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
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
