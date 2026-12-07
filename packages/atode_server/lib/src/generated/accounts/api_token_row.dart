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

import '../accounts/client_row.dart' as _i2;

import 'package:atode_server/src/generated/protocol.dart' as _i3;

/// An API token of a client. Only the SHA-256 of the token is stored (M8).
abstract class ApiTokenRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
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
    required _i1.UuidValue clientId,
    _i2.ClientRow? client,
    required DateTime createdAt,
    DateTime? lastUsedAt,
    DateTime? revokedAt,
  }) = _ApiTokenRowImpl;

  factory ApiTokenRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return ApiTokenRow(
      id: jsonSerialization['id'] as int?,
      tokenHash: jsonSerialization['tokenHash'] as String,
      clientId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      client: jsonSerialization['client'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.ClientRow>(
              jsonSerialization['client'],
            ),
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
      revokedAt: jsonSerialization['revokedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['revokedAt']),
    );
  }

  static final t = ApiTokenRowTable();

  static const db = ApiTokenRowRepository._();

  @override
  int? id;

  /// The hex SHA-256 of the whole token.
  String tokenHash;

  _i1.UuidValue clientId;

  _i2.ClientRow? client;

  DateTime createdAt;

  DateTime? lastUsedAt;

  DateTime? revokedAt;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [ApiTokenRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  ApiTokenRow copyWith({
    int? id,
    String? tokenHash,
    _i1.UuidValue? clientId,
    _i2.ClientRow? client,
    DateTime? createdAt,
    DateTime? lastUsedAt,
    DateTime? revokedAt,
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

  static ApiTokenRowInclude include({_i2.ClientRowInclude? client}) {
    return ApiTokenRowInclude._(client: client);
  }

  static ApiTokenRowIncludeList includeList({
    _i1.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<ApiTokenRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    ApiTokenRowInclude? include,
  }) {
    return ApiTokenRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(ApiTokenRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _ApiTokenRowImpl extends ApiTokenRow {
  _ApiTokenRowImpl({
    int? id,
    required String tokenHash,
    required _i1.UuidValue clientId,
    _i2.ClientRow? client,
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
  @_i1.useResult
  @override
  ApiTokenRow copyWith({
    Object? id = _Undefined,
    String? tokenHash,
    _i1.UuidValue? clientId,
    Object? client = _Undefined,
    DateTime? createdAt,
    Object? lastUsedAt = _Undefined,
    Object? revokedAt = _Undefined,
  }) {
    return ApiTokenRow(
      id: id is int? ? id : this.id,
      tokenHash: tokenHash ?? this.tokenHash,
      clientId: clientId ?? this.clientId,
      client: client is _i2.ClientRow? ? client : this.client?.copyWith(),
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is DateTime? ? lastUsedAt : this.lastUsedAt,
      revokedAt: revokedAt is DateTime? ? revokedAt : this.revokedAt,
    );
  }
}

class ApiTokenRowUpdateTable extends _i1.UpdateTable<ApiTokenRowTable> {
  ApiTokenRowUpdateTable(super.table);

  _i1.ColumnValue<String, String> tokenHash(String value) =>
      _i1.ColumnValue(table.tokenHash, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> clientId(_i1.UuidValue value) =>
      _i1.ColumnValue(table.clientId, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime? value) =>
      _i1.ColumnValue(table.lastUsedAt, value);

  _i1.ColumnValue<DateTime, DateTime> revokedAt(DateTime? value) =>
      _i1.ColumnValue(table.revokedAt, value);
}

class ApiTokenRowTable extends _i1.Table<int?> {
  ApiTokenRowTable({super.tableRelation}) : super(tableName: 'api_token') {
    updateTable = ApiTokenRowUpdateTable(this);
    tokenHash = _i1.ColumnString('tokenHash', this);
    clientId = _i1.ColumnUuid('clientId', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    lastUsedAt = _i1.ColumnDateTime('lastUsedAt', this);
    revokedAt = _i1.ColumnDateTime('revokedAt', this);
  }

  late final ApiTokenRowUpdateTable updateTable;

  /// The hex SHA-256 of the whole token.
  late final _i1.ColumnString tokenHash;

  late final _i1.ColumnUuid clientId;

  _i2.ClientRowTable? _client;

  late final _i1.ColumnDateTime createdAt;

  late final _i1.ColumnDateTime lastUsedAt;

  late final _i1.ColumnDateTime revokedAt;

  _i2.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _i1.createRelationTable(
      relationFieldName: 'client',
      field: ApiTokenRow.t.clientId,
      foreignField: _i2.ClientRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _i2.ClientRowTable(tableRelation: foreignTableRelation),
    );
    return _client!;
  }

  @override
  List<_i1.Column> get columns => [
    id,
    tokenHash,
    clientId,
    createdAt,
    lastUsedAt,
    revokedAt,
  ];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class ApiTokenRowInclude extends _i1.IncludeObject {
  ApiTokenRowInclude._({_i2.ClientRowInclude? client}) {
    _client = client;
  }

  _i2.ClientRowInclude? _client;

  @override
  Map<String, _i1.Include?> get includes => {'client': _client};

  @override
  _i1.Table<int?> get table => ApiTokenRow.t;
}

class ApiTokenRowIncludeList extends _i1.IncludeList {
  ApiTokenRowIncludeList._({
    _i1.WhereExpressionBuilder<ApiTokenRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(ApiTokenRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => ApiTokenRow.t;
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<ApiTokenRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _i1.Transaction? transaction,
    ApiTokenRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<ApiTokenRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    _i1.Transaction? transaction,
    ApiTokenRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [ApiTokenRow] by its [id] or null if no such row exists.
  Future<ApiTokenRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    ApiTokenRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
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
  Future<List<ApiTokenRow>> insert(
    _i1.DatabaseSession session,
    List<ApiTokenRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<ApiTokenRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [ApiTokenRow] and returns the inserted row.
  ///
  /// The returned [ApiTokenRow] will have its `id` field set.
  Future<ApiTokenRow> insertRow(
    _i1.DatabaseSession session,
    ApiTokenRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<ApiTokenRow>(row, transaction: transaction);
  }

  /// Updates all [ApiTokenRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<ApiTokenRow>> update(
    _i1.DatabaseSession session,
    List<ApiTokenRow> rows, {
    _i1.ColumnSelections<ApiTokenRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<ApiTokenRow>(
      rows,
      columns: columns?.call(ApiTokenRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [ApiTokenRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<ApiTokenRow> updateRow(
    _i1.DatabaseSession session,
    ApiTokenRow row, {
    _i1.ColumnSelections<ApiTokenRowTable>? columns,
    _i1.Transaction? transaction,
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
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<ApiTokenRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<ApiTokenRow>(
      id,
      columnValues: columnValues(ApiTokenRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [ApiTokenRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<ApiTokenRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<ApiTokenRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<ApiTokenRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<ApiTokenRowTable>? orderBy,
    _i1.OrderByListBuilder<ApiTokenRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<ApiTokenRow>(
      columnValues: columnValues(ApiTokenRow.t.updateTable),
      where: where(ApiTokenRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ApiTokenRow.t),
      orderByList: orderByList?.call(ApiTokenRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [ApiTokenRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<ApiTokenRow>> delete(
    _i1.DatabaseSession session,
    List<ApiTokenRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<ApiTokenRow>(rows, transaction: transaction);
  }

  /// Deletes a single [ApiTokenRow].
  Future<ApiTokenRow> deleteRow(
    _i1.DatabaseSession session,
    ApiTokenRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<ApiTokenRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<ApiTokenRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<ApiTokenRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<ApiTokenRow>(
      where: where(ApiTokenRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<ApiTokenRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<ApiTokenRow>(
      where: where?.call(ApiTokenRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [ApiTokenRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<ApiTokenRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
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
    _i1.DatabaseSession session,
    ApiTokenRow apiTokenRow,
    _i2.ClientRow client, {
    _i1.Transaction? transaction,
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
