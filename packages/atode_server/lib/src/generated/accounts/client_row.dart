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

/// A client (device) of an account, such as "Chrome on MacBook" (M8).
abstract class ClientRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
  ClientRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.label,
    required this.createdAt,
    this.revokedAt,
    this.seedHash,
    this.kind,
    this.installationId,
    this.method,
    this.oauthClientId,
  });

  factory ClientRow({
    _is.UuidValue? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String label,
    required DateTime createdAt,
    DateTime? revokedAt,
    String? seedHash,
    String? kind,
    String? installationId,
    String? method,
    String? oauthClientId,
  }) = _ClientRowImpl;

  factory ClientRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return ClientRow(
      id: jsonSerialization['id'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      label: jsonSerialization['label'] as String,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      revokedAt: jsonSerialization['revokedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['revokedAt']),
      seedHash: jsonSerialization['seedHash'] as String?,
      kind: jsonSerialization['kind'] as String?,
      installationId: jsonSerialization['installationId'] as String?,
      method: jsonSerialization['method'] as String?,
      oauthClientId: jsonSerialization['oauthClientId'] as String?,
    );
  }

  static final t = ClientRowTable();

  static const db = ClientRowRepository._();

  @override
  _is.UuidValue? id;

  _is.UuidValue accountId;

  _iivzj9fr.AccountRow? account;

  String label;

  DateTime createdAt;

  DateTime? revokedAt;

  /// The hash of the M7 token that the server gave this client at start.
  /// It stays after the token is traded, revoked, or cleaned up, so a
  /// later start does not make the token again (GH-54). The cleanup keeps
  /// a client that has it.
  String? seedHash;

  /// The `client_id` of the browser hand-off that made it, such as
  /// `atode-cli` (GH-53). Null for a client from the web app.
  String? kind;

  /// The installation that signed in (GH-53). The same installation gets
  /// the same row again.
  String? installationId;

  /// How the person signed in for it: `passkey`, `github`, or `token`.
  String? method;

  /// The `client_id` of the MCP client of an MCP session (GH-51). Null
  /// for every other client.
  String? oauthClientId;

  @override
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [ClientRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  ClientRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedClientRow$account(),
    String? label,
    DateTime? createdAt,
    DateTime? revokedAt = const _is.$UndefinedDateTime(),
    String? seedHash,
    String? kind,
    String? installationId,
    String? method,
    String? oauthClientId,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ClientRow',
      if (id != null) 'id': id?.toJson(),
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'label': label,
      'createdAt': createdAt.toJson(),
      if (revokedAt != null) 'revokedAt': revokedAt?.toJson(),
      if (seedHash != null) 'seedHash': seedHash,
      if (kind != null) 'kind': kind,
      if (installationId != null) 'installationId': installationId,
      if (method != null) 'method': method,
      if (oauthClientId != null) 'oauthClientId': oauthClientId,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static ClientRowInclude include({_iivzj9fr.AccountRowInclude? account}) {
    return ClientRowInclude._(account: account);
  }

  static ClientRowIncludeList includeList({
    _is.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    ClientRowInclude? include,
  }) {
    return ClientRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedClientRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedClientRow$account();
}

class _ClientRowImpl extends ClientRow {
  _ClientRowImpl({
    _is.UuidValue? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required String label,
    required DateTime createdAt,
    DateTime? revokedAt,
    String? seedHash,
    String? kind,
    String? installationId,
    String? method,
    String? oauthClientId,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         label: label,
         createdAt: createdAt,
         revokedAt: revokedAt,
         seedHash: seedHash,
         kind: kind,
         installationId: installationId,
         method: method,
         oauthClientId: oauthClientId,
       );

  /// Returns a shallow copy of this [ClientRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  ClientRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedClientRow$account(),
    String? label,
    DateTime? createdAt,
    DateTime? revokedAt = const _is.$UndefinedDateTime(),
    Object? seedHash = _Undefined,
    Object? kind = _Undefined,
    Object? installationId = _Undefined,
    Object? method = _Undefined,
    Object? oauthClientId = _Undefined,
  }) {
    return ClientRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      revokedAt: revokedAt is _is.UndefinedSentinel
          ? this.revokedAt
          : revokedAt,
      seedHash: seedHash is String? ? seedHash : this.seedHash,
      kind: kind is String? ? kind : this.kind,
      installationId: installationId is String?
          ? installationId
          : this.installationId,
      method: method is String? ? method : this.method,
      oauthClientId: oauthClientId is String?
          ? oauthClientId
          : this.oauthClientId,
    );
  }
}

class ClientRowUpdateTable extends _is.UpdateTable<ClientRowTable> {
  ClientRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> label(String value) =>
      _is.ColumnValue(table.label, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> revokedAt(DateTime? value) =>
      _is.ColumnValue(table.revokedAt, value);

  _is.ColumnValue<String, String> seedHash(String? value) =>
      _is.ColumnValue(table.seedHash, value);

  _is.ColumnValue<String, String> kind(String? value) =>
      _is.ColumnValue(table.kind, value);

  _is.ColumnValue<String, String> installationId(String? value) =>
      _is.ColumnValue(table.installationId, value);

  _is.ColumnValue<String, String> method(String? value) =>
      _is.ColumnValue(table.method, value);

  _is.ColumnValue<String, String> oauthClientId(String? value) =>
      _is.ColumnValue(table.oauthClientId, value);
}

class ClientRowTable extends _is.Table<_is.UuidValue?> {
  ClientRowTable({super.tableRelation}) : super(tableName: 'client') {
    updateTable = ClientRowUpdateTable(this);
    accountId = _is.ColumnUuid('accountId', this);
    label = _is.ColumnString('label', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    revokedAt = _is.ColumnDateTime('revokedAt', this);
    seedHash = _is.ColumnString('seedHash', this);
    kind = _is.ColumnString('kind', this);
    installationId = _is.ColumnString('installationId', this);
    method = _is.ColumnString('method', this);
    oauthClientId = _is.ColumnString('oauthClientId', this);
  }

  late final ClientRowUpdateTable updateTable;

  late final _is.ColumnUuid accountId;

  _iivzj9fr.AccountRowTable? _account;

  late final _is.ColumnString label;

  late final _is.ColumnDateTime createdAt;

  late final _is.ColumnDateTime revokedAt;

  /// The hash of the M7 token that the server gave this client at start.
  /// It stays after the token is traded, revoked, or cleaned up, so a
  /// later start does not make the token again (GH-54). The cleanup keeps
  /// a client that has it.
  late final _is.ColumnString seedHash;

  /// The `client_id` of the browser hand-off that made it, such as
  /// `atode-cli` (GH-53). Null for a client from the web app.
  late final _is.ColumnString kind;

  /// The installation that signed in (GH-53). The same installation gets
  /// the same row again.
  late final _is.ColumnString installationId;

  /// How the person signed in for it: `passkey`, `github`, or `token`.
  late final _is.ColumnString method;

  /// The `client_id` of the MCP client of an MCP session (GH-51). Null
  /// for every other client.
  late final _is.ColumnString oauthClientId;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: ClientRow.t.accountId,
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
    accountId,
    label,
    createdAt,
    revokedAt,
    seedHash,
    kind,
    installationId,
    method,
    oauthClientId,
  ];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class ClientRowInclude extends _is.IncludeObject {
  ClientRowInclude._({_iivzj9fr.AccountRowInclude? account}) {
    _account = account;
  }

  _iivzj9fr.AccountRowInclude? _account;

  @override
  Map<String, _is.Include?> get includes => {'account': _account};

  @override
  _is.Table<_is.UuidValue?> get table => ClientRow.t;
}

class ClientRowIncludeList extends _is.IncludeList {
  ClientRowIncludeList._({
    _is.WhereExpressionBuilder<ClientRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(ClientRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => ClientRow.t;
}

class ClientRowRepository {
  const ClientRowRepository._();

  final attachRow = const ClientRowAttachRowRepository._();

  /// Returns a list of [ClientRow]s matching the given query parameters.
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
  Future<List<ClientRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    _is.Transaction? transaction,
    ClientRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<ClientRow>(
      where: where?.call(ClientRow.t),
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [ClientRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `ClientRow.t`.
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
  _ida.Stream<List<ClientRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    ClientRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<ClientRow>(
      where: where?.call(ClientRow.t),
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [ClientRow] matching the given query parameters.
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
  Future<ClientRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ClientRowTable>? where,
    int? offset,
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    _is.Transaction? transaction,
    ClientRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<ClientRow>(
      where: where?.call(ClientRow.t),
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [ClientRow] by its [id] or null if no such row exists.
  Future<ClientRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    ClientRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<ClientRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [ClientRow]s in the list and returns the inserted rows.
  ///
  /// The returned [ClientRow]s will have their `id` fields set.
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
  Future<List<ClientRow>> insert(
    _is.DatabaseSession session,
    List<ClientRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<ClientRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [ClientRow] and returns the inserted row.
  ///
  /// The returned [ClientRow] will have its `id` field set.
  Future<ClientRow> insertRow(
    _is.DatabaseSession session,
    ClientRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<ClientRow>(row, transaction: transaction);
  }

  /// Upserts all [ClientRow]s in the list and returns the resulting rows.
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
  /// The returned [ClientRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ClientRow>> upsert(
    _is.DatabaseSession session,
    List<ClientRow> rows, {
    required _is.ColumnSelections<ClientRowTable> conflictColumns,
    _is.ColumnSelections<ClientRowTable>? updateColumns,
    _is.WhereExpressionBuilder<ClientRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<ClientRow>(
      rows,
      conflictColumns: conflictColumns(ClientRow.t),
      updateColumns: updateColumns?.call(ClientRow.t),
      updateWhere: updateWhere?.call(ClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [ClientRow] and returns the resulting row.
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
  /// The returned [ClientRow] will have its `id` field set.
  Future<ClientRow?> upsertRow(
    _is.DatabaseSession session,
    ClientRow row, {
    required _is.ColumnSelections<ClientRowTable> conflictColumns,
    _is.ColumnSelections<ClientRowTable>? updateColumns,
    _is.WhereExpressionBuilder<ClientRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<ClientRow>(
      row,
      conflictColumns: conflictColumns(ClientRow.t),
      updateColumns: updateColumns?.call(ClientRow.t),
      updateWhere: updateWhere?.call(ClientRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [ClientRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ClientRow>> update(
    _is.DatabaseSession session,
    List<ClientRow> rows, {
    _is.ColumnSelections<ClientRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<ClientRow>(
      rows,
      columns: columns?.call(ClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [ClientRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<ClientRow> updateRow(
    _is.DatabaseSession session,
    ClientRow row, {
    _is.ColumnSelections<ClientRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<ClientRow>(
      row,
      columns: columns?.call(ClientRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [ClientRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<ClientRow?> updateById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<ClientRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<ClientRow>(
      id,
      columnValues: columnValues(ClientRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [ClientRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ClientRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<ClientRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<ClientRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<ClientRow>(
      columnValues: columnValues(ClientRow.t.updateTable),
      where: where(ClientRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [ClientRow]s in the list and returns the deleted rows.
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
  Future<List<ClientRow>> delete(
    _is.DatabaseSession session,
    List<ClientRow> rows, {
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<ClientRow>(
      rows,
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [ClientRow].
  Future<ClientRow> deleteRow(
    _is.DatabaseSession session,
    ClientRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<ClientRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ClientRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<ClientRowTable> where,
    _is.OrderByBuilder<ClientRowTable>? orderBy,
    _is.OrderByListBuilder<ClientRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<ClientRow>(
      where: where(ClientRow.t),
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<ClientRow>(
      where: where?.call(ClientRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [ClientRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<ClientRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<ClientRow>(
      where: where(ClientRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class ClientRowAttachRowRepository {
  const ClientRowAttachRowRepository._();

  /// Creates a relation between the given [ClientRow] and [AccountRow]
  /// by setting the [ClientRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _is.DatabaseSession session,
    ClientRow clientRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
  }) async {
    if (clientRow.id == null) {
      throw ArgumentError.notNull('clientRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $clientRow = clientRow.copyWith(accountId: account.id);
    await session.db.updateRow<ClientRow>(
      $clientRow,
      columns: [ClientRow.t.accountId],
      transaction: transaction,
    );
  }
}
