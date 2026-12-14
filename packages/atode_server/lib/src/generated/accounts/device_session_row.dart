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

/// The session of one signed-in device (GH-54). One row for each device:
/// a rotation changes the row and adds none. Only SHA-256 hashes of the
/// tokens are stored. The row has no expiry time: it is valid while it
/// exists and its last use is inside the idle limit.
abstract class DeviceSessionRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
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
    _is.UuidValue? id,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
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
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      clientId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      client: jsonSerialization['client'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_ilor8upl.ClientRow>(
              jsonSerialization['client'],
            ),
      refreshHash: jsonSerialization['refreshHash'] as String,
      previousRefreshHash: jsonSerialization['previousRefreshHash'] as String?,
      rotatedAt: jsonSerialization['rotatedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['rotatedAt']),
      accessHash: jsonSerialization['accessHash'] as String,
      accessIssuedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['accessIssuedAt'],
      ),
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['lastUsedAt'],
      ),
    );
  }

  static final t = DeviceSessionRowTable();

  static const db = DeviceSessionRowRepository._();

  @override
  _is.UuidValue? id;

  _is.UuidValue clientId;

  _ilor8upl.ClientRow? client;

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
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [DeviceSessionRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  DeviceSessionRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedDeviceSessionRow$client(),
    String? refreshHash,
    String? previousRefreshHash,
    DateTime? rotatedAt = const _is.$UndefinedDateTime(),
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

  static DeviceSessionRowInclude include({_ilor8upl.ClientRowInclude? client}) {
    return DeviceSessionRowInclude._(client: client);
  }

  static DeviceSessionRowIncludeList includeList({
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    DeviceSessionRowInclude? include,
  }) {
    return DeviceSessionRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedDeviceSessionRow$client extends _is.UndefinedSentinel
    implements _ilor8upl.ClientRow {
  const _UndefinedDeviceSessionRow$client();
}

class _DeviceSessionRowImpl extends DeviceSessionRow {
  _DeviceSessionRowImpl({
    _is.UuidValue? id,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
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
  @_is.useResult
  @override
  DeviceSessionRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedDeviceSessionRow$client(),
    String? refreshHash,
    Object? previousRefreshHash = _Undefined,
    DateTime? rotatedAt = const _is.$UndefinedDateTime(),
    String? accessHash,
    DateTime? accessIssuedAt,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  }) {
    return DeviceSessionRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      clientId: clientId ?? this.clientId,
      client: client is _is.UndefinedSentinel
          ? this.client?.copyWith()
          : client,
      refreshHash: refreshHash ?? this.refreshHash,
      previousRefreshHash: previousRefreshHash is String?
          ? previousRefreshHash
          : this.previousRefreshHash,
      rotatedAt: rotatedAt is _is.UndefinedSentinel
          ? this.rotatedAt
          : rotatedAt,
      accessHash: accessHash ?? this.accessHash,
      accessIssuedAt: accessIssuedAt ?? this.accessIssuedAt,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }
}

class DeviceSessionRowUpdateTable
    extends _is.UpdateTable<DeviceSessionRowTable> {
  DeviceSessionRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> clientId(_is.UuidValue value) =>
      _is.ColumnValue(table.clientId, value);

  _is.ColumnValue<String, String> refreshHash(String value) =>
      _is.ColumnValue(table.refreshHash, value);

  _is.ColumnValue<String, String> previousRefreshHash(String? value) =>
      _is.ColumnValue(table.previousRefreshHash, value);

  _is.ColumnValue<DateTime, DateTime> rotatedAt(DateTime? value) =>
      _is.ColumnValue(table.rotatedAt, value);

  _is.ColumnValue<String, String> accessHash(String value) =>
      _is.ColumnValue(table.accessHash, value);

  _is.ColumnValue<DateTime, DateTime> accessIssuedAt(DateTime value) =>
      _is.ColumnValue(table.accessIssuedAt, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime value) =>
      _is.ColumnValue(table.lastUsedAt, value);
}

class DeviceSessionRowTable extends _is.Table<_is.UuidValue?> {
  DeviceSessionRowTable({super.tableRelation})
    : super(tableName: 'device_session') {
    updateTable = DeviceSessionRowUpdateTable(this);
    clientId = _is.ColumnUuid('clientId', this);
    refreshHash = _is.ColumnString('refreshHash', this);
    previousRefreshHash = _is.ColumnString('previousRefreshHash', this);
    rotatedAt = _is.ColumnDateTime('rotatedAt', this);
    accessHash = _is.ColumnString('accessHash', this);
    accessIssuedAt = _is.ColumnDateTime('accessIssuedAt', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    lastUsedAt = _is.ColumnDateTime('lastUsedAt', this);
  }

  late final DeviceSessionRowUpdateTable updateTable;

  late final _is.ColumnUuid clientId;

  _ilor8upl.ClientRowTable? _client;

  /// The hex SHA-256 of the current refresh token.
  late final _is.ColumnString refreshHash;

  /// The hash of the refresh token before the current one, for the grace
  /// time and for nothing else.
  late final _is.ColumnString previousRefreshHash;

  /// When the last rotation was.
  late final _is.ColumnDateTime rotatedAt;

  /// The hex SHA-256 of the current access token.
  late final _is.ColumnString accessHash;

  /// When the current access token was issued. It works for
  /// `accessLifetime` after this time.
  late final _is.ColumnDateTime accessIssuedAt;

  late final _is.ColumnDateTime createdAt;

  /// The last use of the access token or the last refresh, to the minute.
  late final _is.ColumnDateTime lastUsedAt;

  _ilor8upl.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _is.createRelationTable(
      relationFieldName: 'client',
      field: DeviceSessionRow.t.clientId,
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
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class DeviceSessionRowInclude extends _is.IncludeObject {
  DeviceSessionRowInclude._({_ilor8upl.ClientRowInclude? client}) {
    _client = client;
  }

  _ilor8upl.ClientRowInclude? _client;

  @override
  Map<String, _is.Include?> get includes => {'client': _client};

  @override
  _is.Table<_is.UuidValue?> get table => DeviceSessionRow.t;
}

class DeviceSessionRowIncludeList extends _is.IncludeList {
  DeviceSessionRowIncludeList._({
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(DeviceSessionRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => DeviceSessionRow.t;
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    DeviceSessionRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [DeviceSessionRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `DeviceSessionRow.t`.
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
  _ida.Stream<List<DeviceSessionRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    DeviceSessionRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? offset,
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    DeviceSessionRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [DeviceSessionRow] by its [id] or null if no such row exists.
  Future<DeviceSessionRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    DeviceSessionRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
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
  ///
  /// If [noReturn] is set to `true`, the inserted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<DeviceSessionRow>> insert(
    _is.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<DeviceSessionRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [DeviceSessionRow] and returns the inserted row.
  ///
  /// The returned [DeviceSessionRow] will have its `id` field set.
  Future<DeviceSessionRow> insertRow(
    _is.DatabaseSession session,
    DeviceSessionRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<DeviceSessionRow>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [DeviceSessionRow]s in the list and returns the resulting rows.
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
  /// The returned [DeviceSessionRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<DeviceSessionRow>> upsert(
    _is.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    required _is.ColumnSelections<DeviceSessionRowTable> conflictColumns,
    _is.ColumnSelections<DeviceSessionRowTable>? updateColumns,
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<DeviceSessionRow>(
      rows,
      conflictColumns: conflictColumns(DeviceSessionRow.t),
      updateColumns: updateColumns?.call(DeviceSessionRow.t),
      updateWhere: updateWhere?.call(DeviceSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [DeviceSessionRow] and returns the resulting row.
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
  /// The returned [DeviceSessionRow] will have its `id` field set.
  Future<DeviceSessionRow?> upsertRow(
    _is.DatabaseSession session,
    DeviceSessionRow row, {
    required _is.ColumnSelections<DeviceSessionRowTable> conflictColumns,
    _is.ColumnSelections<DeviceSessionRowTable>? updateColumns,
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<DeviceSessionRow>(
      row,
      conflictColumns: conflictColumns(DeviceSessionRow.t),
      updateColumns: updateColumns?.call(DeviceSessionRow.t),
      updateWhere: updateWhere?.call(DeviceSessionRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [DeviceSessionRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<DeviceSessionRow>> update(
    _is.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    _is.ColumnSelections<DeviceSessionRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<DeviceSessionRow>(
      rows,
      columns: columns?.call(DeviceSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [DeviceSessionRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<DeviceSessionRow> updateRow(
    _is.DatabaseSession session,
    DeviceSessionRow row, {
    _is.ColumnSelections<DeviceSessionRowTable>? columns,
    _is.Transaction? transaction,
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
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<DeviceSessionRowUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<DeviceSessionRow>(
      id,
      columnValues: columnValues(DeviceSessionRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [DeviceSessionRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<DeviceSessionRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<DeviceSessionRowUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<DeviceSessionRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<DeviceSessionRow>(
      columnValues: columnValues(DeviceSessionRow.t.updateTable),
      where: where(DeviceSessionRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [DeviceSessionRow]s in the list and returns the deleted rows.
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
  Future<List<DeviceSessionRow>> delete(
    _is.DatabaseSession session,
    List<DeviceSessionRow> rows, {
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<DeviceSessionRow>(
      rows,
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [DeviceSessionRow].
  Future<DeviceSessionRow> deleteRow(
    _is.DatabaseSession session,
    DeviceSessionRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<DeviceSessionRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<DeviceSessionRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<DeviceSessionRowTable> where,
    _is.OrderByBuilder<DeviceSessionRowTable>? orderBy,
    _is.OrderByListBuilder<DeviceSessionRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<DeviceSessionRow>(
      where: where(DeviceSessionRow.t),
      orderBy: orderBy?.call(DeviceSessionRow.t),
      orderByList: orderByList?.call(DeviceSessionRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<DeviceSessionRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<DeviceSessionRow>(
      where: where?.call(DeviceSessionRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [DeviceSessionRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<DeviceSessionRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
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
    _is.DatabaseSession session,
    DeviceSessionRow deviceSessionRow,
    _ilor8upl.ClientRow client, {
    _is.Transaction? transaction,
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
