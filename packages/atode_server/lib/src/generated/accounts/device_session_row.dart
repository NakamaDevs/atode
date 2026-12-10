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

/// The session of one signed-in device (GH-54). One row for each device:
/// a rotation changes the row and adds none. Only SHA-256 hashes of the
/// tokens are stored. The row has no expiry time: it is valid while it
/// exists and its last use is inside the idle limit.
abstract class DeviceSessionRow
    implements _i1.TableRow<_i1.UuidValue?>, _i1.ProtocolSerialization {
  DeviceSessionRow._({
    this.id,
    required this.clientId,
    this.client,
    required this.refreshHash,
    this.previousRefreshHash,
    this.rotatedAt,
    required this.accessHash,
    required this.accessIssuedAt,
    required this.createdAt,
    required this.lastUsedAt,
  });

  factory DeviceSessionRow({
    _i1.UuidValue? id,
    required _i1.UuidValue clientId,
    _i2.ClientRow? client,
    required String refreshHash,
    String? previousRefreshHash,
    DateTime? rotatedAt,
    required String accessHash,
    required DateTime accessIssuedAt,
    required DateTime createdAt,
    required DateTime lastUsedAt,
  }) = _DeviceSessionRowImpl;

  factory DeviceSessionRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return DeviceSessionRow(
      id: jsonSerialization['id'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      clientId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      client: jsonSerialization['client'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.ClientRow>(
              jsonSerialization['client'],
            ),
      refreshHash: jsonSerialization['refreshHash'] as String,
      previousRefreshHash: jsonSerialization['previousRefreshHash'] as String?,
      rotatedAt: jsonSerialization['rotatedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['rotatedAt']),
      accessHash: jsonSerialization['accessHash'] as String,
      accessIssuedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['accessIssuedAt'],
      ),
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['lastUsedAt'],
      ),
    );
  }

  static final t = DeviceSessionRowTable();

  static const db = DeviceSessionRowRepository._();

  @override
  _i1.UuidValue? id;

  _i1.UuidValue clientId;

  _i2.ClientRow? client;

  /// The hex SHA-256 of the current refresh token.
  String refreshHash;

  /// The hash of the refresh token before the current one, for the grace
  /// time and for nothing else.
  String? previousRefreshHash;

  /// When the last rotation was.
  DateTime? rotatedAt;

  /// The hex SHA-256 of the current access token.
  String accessHash;

  /// When the current access token was issued. It works for
  /// `accessLifetime` after this time.
  DateTime accessIssuedAt;

  DateTime createdAt;

  /// The last use of the access token or the last refresh, to the minute.
  DateTime lastUsedAt;

  @override
  _i1.Table<_i1.UuidValue?> get table => t;

  /// Returns a shallow copy of this [DeviceSessionRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  DeviceSessionRow copyWith({
    _i1.UuidValue? id,
    _i1.UuidValue? clientId,
    _i2.ClientRow? client,
    String? refreshHash,
    String? previousRefreshHash,
    DateTime? rotatedAt,
    String? accessHash,
    DateTime? accessIssuedAt,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'DeviceSessionRow',
      if (id != null) 'id': id?.toJson(),
      'clientId': clientId.toJson(),
      if (client != null) 'client': client?.toJson(),
      'refreshHash': refreshHash,
      if (previousRefreshHash != null)
        'previousRefreshHash': previousRefreshHash,
      if (rotatedAt != null) 'rotatedAt': rotatedAt?.toJson(),
      'accessHash': accessHash,
      'accessIssuedAt': accessIssuedAt.toJson(),
      'createdAt': createdAt.toJson(),
      'lastUsedAt': lastUsedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static DeviceSessionRowInclude include({_i2.ClientRowInclude? client}) {
    return DeviceSessionRowInclude._(client: client);
  }

  static DeviceSessionRowIncludeList includeList({
    _i1.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    DeviceSessionRowInclude? include,
  }) {
    return DeviceSessionRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(DeviceSessionRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _DeviceSessionRowImpl extends DeviceSessionRow {
  _DeviceSessionRowImpl({
    _i1.UuidValue? id,
    required _i1.UuidValue clientId,
    _i2.ClientRow? client,
    required String refreshHash,
    String? previousRefreshHash,
    DateTime? rotatedAt,
    required String accessHash,
    required DateTime accessIssuedAt,
    required DateTime createdAt,
    required DateTime lastUsedAt,
  }) : super._(
         id: id,
         clientId: clientId,
         client: client,
         refreshHash: refreshHash,
         previousRefreshHash: previousRefreshHash,
         rotatedAt: rotatedAt,
         accessHash: accessHash,
         accessIssuedAt: accessIssuedAt,
         createdAt: createdAt,
         lastUsedAt: lastUsedAt,
       );

  /// Returns a shallow copy of this [DeviceSessionRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  DeviceSessionRow copyWith({
    Object? id = _Undefined,
    _i1.UuidValue? clientId,
    Object? client = _Undefined,
    String? refreshHash,
    Object? previousRefreshHash = _Undefined,
    Object? rotatedAt = _Undefined,
    String? accessHash,
    DateTime? accessIssuedAt,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  }) {
    return DeviceSessionRow(
      id: id is _i1.UuidValue? ? id : this.id,
      clientId: clientId ?? this.clientId,
      client: client is _i2.ClientRow? ? client : this.client?.copyWith(),
      refreshHash: refreshHash ?? this.refreshHash,
      previousRefreshHash: previousRefreshHash is String?
          ? previousRefreshHash
          : this.previousRefreshHash,
      rotatedAt: rotatedAt is DateTime? ? rotatedAt : this.rotatedAt,
      accessHash: accessHash ?? this.accessHash,
      accessIssuedAt: accessIssuedAt ?? this.accessIssuedAt,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }
}

class DeviceSessionRowUpdateTable
    extends _i1.UpdateTable<DeviceSessionRowTable> {
  DeviceSessionRowUpdateTable(super.table);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> clientId(_i1.UuidValue value) =>
      _i1.ColumnValue(table.clientId, value);

  _i1.ColumnValue<String, String> refreshHash(String value) =>
      _i1.ColumnValue(table.refreshHash, value);

  _i1.ColumnValue<String, String> previousRefreshHash(String? value) =>
      _i1.ColumnValue(table.previousRefreshHash, value);

  _i1.ColumnValue<DateTime, DateTime> rotatedAt(DateTime? value) =>
      _i1.ColumnValue(table.rotatedAt, value);

  _i1.ColumnValue<String, String> accessHash(String value) =>
      _i1.ColumnValue(table.accessHash, value);

  _i1.ColumnValue<DateTime, DateTime> accessIssuedAt(DateTime value) =>
      _i1.ColumnValue(table.accessIssuedAt, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime value) =>
      _i1.ColumnValue(table.lastUsedAt, value);
}

class DeviceSessionRowTable extends _i1.Table<_i1.UuidValue?> {
  DeviceSessionRowTable({super.tableRelation})
    : super(tableName: 'device_session') {
    updateTable = DeviceSessionRowUpdateTable(this);
    clientId = _i1.ColumnUuid('clientId', this);
    refreshHash = _i1.ColumnString('refreshHash', this);
    previousRefreshHash = _i1.ColumnString('previousRefreshHash', this);
    rotatedAt = _i1.ColumnDateTime('rotatedAt', this);
    accessHash = _i1.ColumnString('accessHash', this);
    accessIssuedAt = _i1.ColumnDateTime('accessIssuedAt', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    lastUsedAt = _i1.ColumnDateTime('lastUsedAt', this);
  }

  late final DeviceSessionRowUpdateTable updateTable;

  late final _i1.ColumnUuid clientId;

  _i2.ClientRowTable? _client;

  /// The hex SHA-256 of the current refresh token.
  late final _i1.ColumnString refreshHash;

  /// The hash of the refresh token before the current one, for the grace
  /// time and for nothing else.
  late final _i1.ColumnString previousRefreshHash;

  /// When the last rotation was.
  late final _i1.ColumnDateTime rotatedAt;

  /// The hex SHA-256 of the current access token.
  late final _i1.ColumnString accessHash;

  /// When the current access token was issued. It works for
  /// `accessLifetime` after this time.
  late final _i1.ColumnDateTime accessIssuedAt;

  late final _i1.ColumnDateTime createdAt;

  /// The last use of the access token or the last refresh, to the minute.
  late final _i1.ColumnDateTime lastUsedAt;

  _i2.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _i1.createRelationTable(
      relationFieldName: 'client',
      field: DeviceSessionRow.t.clientId,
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
    clientId,
    refreshHash,
    previousRefreshHash,
    rotatedAt,
    accessHash,
    accessIssuedAt,
    createdAt,
    lastUsedAt,
  ];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class DeviceSessionRowInclude extends _i1.IncludeObject {
  DeviceSessionRowInclude._({_i2.ClientRowInclude? client}) {
    _client = client;
  }

  _i2.ClientRowInclude? _client;

  @override
  Map<String, _i1.Include?> get includes => {'client': _client};

  @override
  _i1.Table<_i1.UuidValue?> get table => DeviceSessionRow.t;
}

class DeviceSessionRowIncludeList extends _i1.IncludeList {
  DeviceSessionRowIncludeList._({
    _i1.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(DeviceSessionRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<_i1.UuidValue?> get table => DeviceSessionRow.t;
}

class DeviceSessionRowRepository {
  const DeviceSessionRowRepository._();

  final attachRow = const DeviceSessionRowAttachRowRepository._();

  /// Returns a list of [DeviceSessionRow]s matching the given query parameters.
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
  Future<List<DeviceSessionRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _i1.Transaction? transaction,
    DeviceSessionRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [DeviceSessionRow] matching the given query parameters.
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
  Future<DeviceSessionRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _i1.Transaction? transaction,
    DeviceSessionRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [DeviceSessionRow] by its [id] or null if no such row exists.
  Future<DeviceSessionRow?> findById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    _i1.Transaction? transaction,
    DeviceSessionRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<DeviceSessionRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [DeviceSessionRow]s in the list and returns the inserted rows.
  ///
  /// The returned [DeviceSessionRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<DeviceSessionRow>> insert(
    _i1.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<DeviceSessionRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [DeviceSessionRow] and returns the inserted row.
  ///
  /// The returned [DeviceSessionRow] will have its `id` field set.
  Future<DeviceSessionRow> insertRow(
    _i1.DatabaseSession session,
    DeviceSessionRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<DeviceSessionRow>(
      row,
      transaction: transaction,
    );
  }

  /// Updates all [DeviceSessionRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<DeviceSessionRow>> update(
    _i1.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    _i1.ColumnSelections<DeviceSessionRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<DeviceSessionRow>(
      rows,
      columns: columns?.call(DeviceSessionRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [DeviceSessionRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<DeviceSessionRow> updateRow(
    _i1.DatabaseSession session,
    DeviceSessionRow row, {
    _i1.ColumnSelections<DeviceSessionRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<DeviceSessionRow>(
      row,
      columns: columns?.call(DeviceSessionRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [DeviceSessionRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<DeviceSessionRow?> updateById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    required _i1.ColumnValueListBuilder<DeviceSessionRowUpdateTable>
    columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<DeviceSessionRow>(
      id,
      columnValues: columnValues(DeviceSessionRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [DeviceSessionRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<DeviceSessionRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<DeviceSessionRowUpdateTable>
    columnValues,
    required _i1.WhereExpressionBuilder<DeviceSessionRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _i1.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<DeviceSessionRow>(
      columnValues: columnValues(DeviceSessionRow.t.updateTable),
      where: where(DeviceSessionRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [DeviceSessionRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<DeviceSessionRow>> delete(
    _i1.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<DeviceSessionRow>(rows, transaction: transaction);
  }

  /// Deletes a single [DeviceSessionRow].
  Future<DeviceSessionRow> deleteRow(
    _i1.DatabaseSession session,
    DeviceSessionRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<DeviceSessionRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<DeviceSessionRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<DeviceSessionRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<DeviceSessionRow>(
      where: where(DeviceSessionRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [DeviceSessionRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<DeviceSessionRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<DeviceSessionRow>(
      where: where(DeviceSessionRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class DeviceSessionRowAttachRowRepository {
  const DeviceSessionRowAttachRowRepository._();

  /// Creates a relation between the given [DeviceSessionRow] and [ClientRow]
  /// by setting the [DeviceSessionRow]'s foreign key `clientId` to refer to the [ClientRow].
  Future<void> client(
    _i1.DatabaseSession session,
    DeviceSessionRow deviceSessionRow,
    _i2.ClientRow client, {
    _i1.Transaction? transaction,
  }) async {
    if (deviceSessionRow.id == null) {
      throw ArgumentError.notNull('deviceSessionRow.id');
    }
    if (client.id == null) {
      throw ArgumentError.notNull('client.id');
    }

    var $deviceSessionRow = deviceSessionRow.copyWith(clientId: client.id);
    await session.db.updateRow<DeviceSessionRow>(
      $deviceSessionRow,
      columns: [DeviceSessionRow.t.clientId],
      transaction: transaction,
    );
  }
}
