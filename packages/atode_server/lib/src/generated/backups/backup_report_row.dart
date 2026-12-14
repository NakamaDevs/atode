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

/// The last backup report of one client (GH-71). One row for each client:
/// a newer report changes the row. It never holds link data.
abstract class BackupReportRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
  BackupReportRow._({
    this.id,
    required this.clientId,
    this.client,
    required this.accountId,
    required this.device,
    required this.at,
    required this.ok,
    required this.linkCount,
    this.error,
    required this.appVersion,
    required this.formatVersion,
    this.name,
    this.linksSha256,
    required this.receivedAt,
  });

  factory BackupReportRow({
    _is.UuidValue? id,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
    required _is.UuidValue accountId,
    required String device,
    required DateTime at,
    required bool ok,
    required int linkCount,
    String? error,
    required String appVersion,
    required int formatVersion,
    String? name,
    String? linksSha256,
    required DateTime receivedAt,
  }) = _BackupReportRowImpl;

  factory BackupReportRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return BackupReportRow(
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
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      device: jsonSerialization['device'] as String,
      at: _is.DateTimeJsonExtension.fromJson(jsonSerialization['at']),
      ok: _is.BoolJsonExtension.fromJson(jsonSerialization['ok']),
      linkCount: jsonSerialization['linkCount'] as int,
      error: jsonSerialization['error'] as String?,
      appVersion: jsonSerialization['appVersion'] as String,
      formatVersion: jsonSerialization['formatVersion'] as int,
      name: jsonSerialization['name'] as String?,
      linksSha256: jsonSerialization['linksSha256'] as String?,
      receivedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['receivedAt'],
      ),
    );
  }

  static final t = BackupReportRowTable();

  static const db = BackupReportRowRepository._();

  @override
  _is.UuidValue? id;

  _is.UuidValue clientId;

  _ilor8upl.ClientRow? client;

  /// The account of the client, for the list of the web app.
  _is.UuidValue accountId;

  /// The device part of the folder name, such as `desktop-macos`.
  String device;

  /// When the backup ran, by the clock of the device.
  DateTime at;

  bool ok;

  int linkCount;

  /// Why the backup failed, or null.
  String? error;

  String appVersion;

  int formatVersion;

  /// The folder name of a good backup.
  String? name;

  /// The hex SHA-256 of links.json of a good backup.
  String? linksSha256;

  /// When the server got the report.
  DateTime receivedAt;

  @override
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [BackupReportRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  BackupReportRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedBackupReportRow$client(),
    _is.UuidValue? accountId,
    String? device,
    DateTime? at,
    bool? ok,
    int? linkCount,
    String? error,
    String? appVersion,
    int? formatVersion,
    String? name,
    String? linksSha256,
    DateTime? receivedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BackupReportRow',
      if (id != null) 'id': id?.toJson(),
      'clientId': clientId.toJson(),
      if (client != null) 'client': client?.toJson(),
      'accountId': accountId.toJson(),
      'device': device,
      'at': at.toJson(),
      'ok': ok,
      'linkCount': linkCount,
      if (error != null) 'error': error,
      'appVersion': appVersion,
      'formatVersion': formatVersion,
      if (name != null) 'name': name,
      if (linksSha256 != null) 'linksSha256': linksSha256,
      'receivedAt': receivedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static BackupReportRowInclude include({_ilor8upl.ClientRowInclude? client}) {
    return BackupReportRowInclude._(client: client);
  }

  static BackupReportRowIncludeList includeList({
    _is.WhereExpressionBuilder<BackupReportRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    BackupReportRowInclude? include,
  }) {
    return BackupReportRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedBackupReportRow$client extends _is.UndefinedSentinel
    implements _ilor8upl.ClientRow {
  const _UndefinedBackupReportRow$client();
}

class _BackupReportRowImpl extends BackupReportRow {
  _BackupReportRowImpl({
    _is.UuidValue? id,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
    required _is.UuidValue accountId,
    required String device,
    required DateTime at,
    required bool ok,
    required int linkCount,
    String? error,
    required String appVersion,
    required int formatVersion,
    String? name,
    String? linksSha256,
    required DateTime receivedAt,
  }) : super._(
         id: id,
         clientId: clientId,
         client: client,
         accountId: accountId,
         device: device,
         at: at,
         ok: ok,
         linkCount: linkCount,
         error: error,
         appVersion: appVersion,
         formatVersion: formatVersion,
         name: name,
         linksSha256: linksSha256,
         receivedAt: receivedAt,
       );

  /// Returns a shallow copy of this [BackupReportRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  BackupReportRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedBackupReportRow$client(),
    _is.UuidValue? accountId,
    String? device,
    DateTime? at,
    bool? ok,
    int? linkCount,
    Object? error = _Undefined,
    String? appVersion,
    int? formatVersion,
    Object? name = _Undefined,
    Object? linksSha256 = _Undefined,
    DateTime? receivedAt,
  }) {
    return BackupReportRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      clientId: clientId ?? this.clientId,
      client: client is _is.UndefinedSentinel
          ? this.client?.copyWith()
          : client,
      accountId: accountId ?? this.accountId,
      device: device ?? this.device,
      at: at ?? this.at,
      ok: ok ?? this.ok,
      linkCount: linkCount ?? this.linkCount,
      error: error is String? ? error : this.error,
      appVersion: appVersion ?? this.appVersion,
      formatVersion: formatVersion ?? this.formatVersion,
      name: name is String? ? name : this.name,
      linksSha256: linksSha256 is String? ? linksSha256 : this.linksSha256,
      receivedAt: receivedAt ?? this.receivedAt,
    );
  }
}

class BackupReportRowUpdateTable extends _is.UpdateTable<BackupReportRowTable> {
  BackupReportRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> clientId(_is.UuidValue value) =>
      _is.ColumnValue(table.clientId, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> device(String value) =>
      _is.ColumnValue(table.device, value);

  _is.ColumnValue<DateTime, DateTime> at(DateTime value) =>
      _is.ColumnValue(table.at, value);

  _is.ColumnValue<bool, bool> ok(bool value) =>
      _is.ColumnValue(table.ok, value);

  _is.ColumnValue<int, int> linkCount(int value) =>
      _is.ColumnValue(table.linkCount, value);

  _is.ColumnValue<String, String> error(String? value) =>
      _is.ColumnValue(table.error, value);

  _is.ColumnValue<String, String> appVersion(String value) =>
      _is.ColumnValue(table.appVersion, value);

  _is.ColumnValue<int, int> formatVersion(int value) =>
      _is.ColumnValue(table.formatVersion, value);

  _is.ColumnValue<String, String> name(String? value) =>
      _is.ColumnValue(table.name, value);

  _is.ColumnValue<String, String> linksSha256(String? value) =>
      _is.ColumnValue(table.linksSha256, value);

  _is.ColumnValue<DateTime, DateTime> receivedAt(DateTime value) =>
      _is.ColumnValue(table.receivedAt, value);
}

class BackupReportRowTable extends _is.Table<_is.UuidValue?> {
  BackupReportRowTable({super.tableRelation})
    : super(tableName: 'backup_report') {
    updateTable = BackupReportRowUpdateTable(this);
    clientId = _is.ColumnUuid('clientId', this);
    accountId = _is.ColumnUuid('accountId', this);
    device = _is.ColumnString('device', this);
    at = _is.ColumnDateTime('at', this);
    ok = _is.ColumnBool('ok', this);
    linkCount = _is.ColumnInt('linkCount', this);
    error = _is.ColumnString('error', this);
    appVersion = _is.ColumnString('appVersion', this);
    formatVersion = _is.ColumnInt('formatVersion', this);
    name = _is.ColumnString('name', this);
    linksSha256 = _is.ColumnString('linksSha256', this);
    receivedAt = _is.ColumnDateTime('receivedAt', this);
  }

  late final BackupReportRowUpdateTable updateTable;

  late final _is.ColumnUuid clientId;

  _ilor8upl.ClientRowTable? _client;

  /// The account of the client, for the list of the web app.
  late final _is.ColumnUuid accountId;

  /// The device part of the folder name, such as `desktop-macos`.
  late final _is.ColumnString device;

  /// When the backup ran, by the clock of the device.
  late final _is.ColumnDateTime at;

  late final _is.ColumnBool ok;

  late final _is.ColumnInt linkCount;

  /// Why the backup failed, or null.
  late final _is.ColumnString error;

  late final _is.ColumnString appVersion;

  late final _is.ColumnInt formatVersion;

  /// The folder name of a good backup.
  late final _is.ColumnString name;

  /// The hex SHA-256 of links.json of a good backup.
  late final _is.ColumnString linksSha256;

  /// When the server got the report.
  late final _is.ColumnDateTime receivedAt;

  _ilor8upl.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _is.createRelationTable(
      relationFieldName: 'client',
      field: BackupReportRow.t.clientId,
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
    accountId,
    device,
    at,
    ok,
    linkCount,
    error,
    appVersion,
    formatVersion,
    name,
    linksSha256,
    receivedAt,
  ];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class BackupReportRowInclude extends _is.IncludeObject {
  BackupReportRowInclude._({_ilor8upl.ClientRowInclude? client}) {
    _client = client;
  }

  _ilor8upl.ClientRowInclude? _client;

  @override
  Map<String, _is.Include?> get includes => {'client': _client};

  @override
  _is.Table<_is.UuidValue?> get table => BackupReportRow.t;
}

class BackupReportRowIncludeList extends _is.IncludeList {
  BackupReportRowIncludeList._({
    _is.WhereExpressionBuilder<BackupReportRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(BackupReportRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => BackupReportRow.t;
}

class BackupReportRowRepository {
  const BackupReportRowRepository._();

  final attachRow = const BackupReportRowAttachRowRepository._();

  /// Returns a list of [BackupReportRow]s matching the given query parameters.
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
  Future<List<BackupReportRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BackupReportRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    _is.Transaction? transaction,
    BackupReportRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<BackupReportRow>(
      where: where?.call(BackupReportRow.t),
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [BackupReportRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `BackupReportRow.t`.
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
  _ida.Stream<List<BackupReportRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BackupReportRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    BackupReportRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<BackupReportRow>(
      where: where?.call(BackupReportRow.t),
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [BackupReportRow] matching the given query parameters.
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
  Future<BackupReportRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BackupReportRowTable>? where,
    int? offset,
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    _is.Transaction? transaction,
    BackupReportRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<BackupReportRow>(
      where: where?.call(BackupReportRow.t),
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [BackupReportRow] by its [id] or null if no such row exists.
  Future<BackupReportRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    BackupReportRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<BackupReportRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [BackupReportRow]s in the list and returns the inserted rows.
  ///
  /// The returned [BackupReportRow]s will have their `id` fields set.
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
  Future<List<BackupReportRow>> insert(
    _is.DatabaseSession session,
    List<BackupReportRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<BackupReportRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [BackupReportRow] and returns the inserted row.
  ///
  /// The returned [BackupReportRow] will have its `id` field set.
  Future<BackupReportRow> insertRow(
    _is.DatabaseSession session,
    BackupReportRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<BackupReportRow>(row, transaction: transaction);
  }

  /// Upserts all [BackupReportRow]s in the list and returns the resulting rows.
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
  /// The returned [BackupReportRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BackupReportRow>> upsert(
    _is.DatabaseSession session,
    List<BackupReportRow> rows, {
    required _is.ColumnSelections<BackupReportRowTable> conflictColumns,
    _is.ColumnSelections<BackupReportRowTable>? updateColumns,
    _is.WhereExpressionBuilder<BackupReportRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<BackupReportRow>(
      rows,
      conflictColumns: conflictColumns(BackupReportRow.t),
      updateColumns: updateColumns?.call(BackupReportRow.t),
      updateWhere: updateWhere?.call(BackupReportRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [BackupReportRow] and returns the resulting row.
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
  /// The returned [BackupReportRow] will have its `id` field set.
  Future<BackupReportRow?> upsertRow(
    _is.DatabaseSession session,
    BackupReportRow row, {
    required _is.ColumnSelections<BackupReportRowTable> conflictColumns,
    _is.ColumnSelections<BackupReportRowTable>? updateColumns,
    _is.WhereExpressionBuilder<BackupReportRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<BackupReportRow>(
      row,
      conflictColumns: conflictColumns(BackupReportRow.t),
      updateColumns: updateColumns?.call(BackupReportRow.t),
      updateWhere: updateWhere?.call(BackupReportRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [BackupReportRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BackupReportRow>> update(
    _is.DatabaseSession session,
    List<BackupReportRow> rows, {
    _is.ColumnSelections<BackupReportRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<BackupReportRow>(
      rows,
      columns: columns?.call(BackupReportRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [BackupReportRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<BackupReportRow> updateRow(
    _is.DatabaseSession session,
    BackupReportRow row, {
    _is.ColumnSelections<BackupReportRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<BackupReportRow>(
      row,
      columns: columns?.call(BackupReportRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [BackupReportRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<BackupReportRow?> updateById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<BackupReportRowUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<BackupReportRow>(
      id,
      columnValues: columnValues(BackupReportRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [BackupReportRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BackupReportRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<BackupReportRowUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<BackupReportRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<BackupReportRow>(
      columnValues: columnValues(BackupReportRow.t.updateTable),
      where: where(BackupReportRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [BackupReportRow]s in the list and returns the deleted rows.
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
  Future<List<BackupReportRow>> delete(
    _is.DatabaseSession session,
    List<BackupReportRow> rows, {
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<BackupReportRow>(
      rows,
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [BackupReportRow].
  Future<BackupReportRow> deleteRow(
    _is.DatabaseSession session,
    BackupReportRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<BackupReportRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<BackupReportRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<BackupReportRowTable> where,
    _is.OrderByBuilder<BackupReportRowTable>? orderBy,
    _is.OrderByListBuilder<BackupReportRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<BackupReportRow>(
      where: where(BackupReportRow.t),
      orderBy: orderBy?.call(BackupReportRow.t),
      orderByList: orderByList?.call(BackupReportRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<BackupReportRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<BackupReportRow>(
      where: where?.call(BackupReportRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [BackupReportRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<BackupReportRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<BackupReportRow>(
      where: where(BackupReportRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class BackupReportRowAttachRowRepository {
  const BackupReportRowAttachRowRepository._();

  /// Creates a relation between the given [BackupReportRow] and [ClientRow]
  /// by setting the [BackupReportRow]'s foreign key `clientId` to refer to the [ClientRow].
  Future<void> client(
    _is.DatabaseSession session,
    BackupReportRow backupReportRow,
    _ilor8upl.ClientRow client, {
    _is.Transaction? transaction,
  }) async {
    if (backupReportRow.id == null) {
      throw ArgumentError.notNull('backupReportRow.id');
    }
    if (client.id == null) {
      throw ArgumentError.notNull('client.id');
    }

    var $backupReportRow = backupReportRow.copyWith(clientId: client.id);
    await session.db.updateRow<BackupReportRow>(
      $backupReportRow,
      columns: [BackupReportRow.t.clientId],
      transaction: transaction,
    );
  }
}
