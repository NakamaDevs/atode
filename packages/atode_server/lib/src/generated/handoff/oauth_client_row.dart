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

import 'package:atode_server/src/generated/protocol.dart' as _it724jr0;
import 'package:serverpod/serverpod.dart' as _is;

/// One MCP client (GH-51): what it said about itself in its Client ID
/// Metadata Document or in its registration. Nobody checked the name.
abstract class OauthClientRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
  OauthClientRow._({
    this.id,
    required this.clientId,
    required this.source,
    required this.name,
    required this.redirectUris,
    this.fetchedAt,
    this.addressHash,
    required this.createdAt,
  });

  factory OauthClientRow({
    _is.UuidValue? id,
    required String clientId,
    required String source,
    required String name,
    required List<String> redirectUris,
    DateTime? fetchedAt,
    String? addressHash,
    required DateTime createdAt,
  }) = _OauthClientRowImpl;

  factory OauthClientRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return OauthClientRow(
      id: jsonSerialization['id'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      clientId: jsonSerialization['clientId'] as String,
      source: jsonSerialization['source'] as String,
      name: jsonSerialization['name'] as String,
      redirectUris: _it724jr0.Protocol().deserialize<List<String>>(
        jsonSerialization['redirectUris'],
      ),
      fetchedAt: jsonSerialization['fetchedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['fetchedAt']),
      addressHash: jsonSerialization['addressHash'] as String?,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = OauthClientRowTable();

  static const db = OauthClientRowRepository._();

  @override
  _is.UuidValue? id;

  /// The `client_id`: the URL of the metadata document, or
  /// `atode-dcr-` and 43 characters for a registered client.
  String clientId;

  /// `cimd` or `dcr`.
  String source;

  String name;

  List<String> redirectUris;

  /// When the server last got the metadata document. Null for a
  /// registered client.
  DateTime? fetchedAt;

  /// The hex SHA-256 of the client address that registered it, for the
  /// limit of registrations of one address.
  String? addressHash;

  DateTime createdAt;

  @override
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [OauthClientRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  OauthClientRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    String? clientId,
    String? source,
    String? name,
    List<String>? redirectUris,
    DateTime? fetchedAt = const _is.$UndefinedDateTime(),
    String? addressHash,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'OauthClientRow',
      if (id != null) 'id': id?.toJson(),
      'clientId': clientId,
      'source': source,
      'name': name,
      'redirectUris': redirectUris.toJson(),
      if (fetchedAt != null) 'fetchedAt': fetchedAt?.toJson(),
      if (addressHash != null) 'addressHash': addressHash,
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static OauthClientRowInclude include() {
    return OauthClientRowInclude._();
  }

  static OauthClientRowIncludeList includeList({
    _is.WhereExpressionBuilder<OauthClientRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    OauthClientRowInclude? include,
  }) {
    return OauthClientRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _OauthClientRowImpl extends OauthClientRow {
  _OauthClientRowImpl({
    _is.UuidValue? id,
    required String clientId,
    required String source,
    required String name,
    required List<String> redirectUris,
    DateTime? fetchedAt,
    String? addressHash,
    required DateTime createdAt,
  }) : super._(
         id: id,
         clientId: clientId,
         source: source,
         name: name,
         redirectUris: redirectUris,
         fetchedAt: fetchedAt,
         addressHash: addressHash,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [OauthClientRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  OauthClientRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    String? clientId,
    String? source,
    String? name,
    List<String>? redirectUris,
    DateTime? fetchedAt = const _is.$UndefinedDateTime(),
    Object? addressHash = _Undefined,
    DateTime? createdAt,
  }) {
    return OauthClientRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      clientId: clientId ?? this.clientId,
      source: source ?? this.source,
      name: name ?? this.name,
      redirectUris: redirectUris ?? this.redirectUris.map((e0) => e0).toList(),
      fetchedAt: fetchedAt is _is.UndefinedSentinel
          ? this.fetchedAt
          : fetchedAt,
      addressHash: addressHash is String? ? addressHash : this.addressHash,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class OauthClientRowUpdateTable extends _is.UpdateTable<OauthClientRowTable> {
  OauthClientRowUpdateTable(super.table);

  _is.ColumnValue<String, String> clientId(String value) =>
      _is.ColumnValue(table.clientId, value);

  _is.ColumnValue<String, String> source(String value) =>
      _is.ColumnValue(table.source, value);

  _is.ColumnValue<String, String> name(String value) =>
      _is.ColumnValue(table.name, value);

  _is.ColumnValue<List<String>, List<String>> redirectUris(
    List<String> value,
  ) => _is.ColumnValue(table.redirectUris, value);

  _is.ColumnValue<DateTime, DateTime> fetchedAt(DateTime? value) =>
      _is.ColumnValue(table.fetchedAt, value);

  _is.ColumnValue<String, String> addressHash(String? value) =>
      _is.ColumnValue(table.addressHash, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);
}

class OauthClientRowTable extends _is.Table<_is.UuidValue?> {
  OauthClientRowTable({super.tableRelation})
    : super(tableName: 'oauth_client') {
    updateTable = OauthClientRowUpdateTable(this);
    clientId = _is.ColumnString('clientId', this);
    source = _is.ColumnString('source', this);
    name = _is.ColumnString('name', this);
    redirectUris = _is.ColumnSerializable<List<String>>('redirectUris', this);
    fetchedAt = _is.ColumnDateTime('fetchedAt', this);
    addressHash = _is.ColumnString('addressHash', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
  }

  late final OauthClientRowUpdateTable updateTable;

  /// The `client_id`: the URL of the metadata document, or
  /// `atode-dcr-` and 43 characters for a registered client.
  late final _is.ColumnString clientId;

  /// `cimd` or `dcr`.
  late final _is.ColumnString source;

  late final _is.ColumnString name;

  late final _is.ColumnSerializable<List<String>> redirectUris;

  /// When the server last got the metadata document. Null for a
  /// registered client.
  late final _is.ColumnDateTime fetchedAt;

  /// The hex SHA-256 of the client address that registered it, for the
  /// limit of registrations of one address.
  late final _is.ColumnString addressHash;

  late final _is.ColumnDateTime createdAt;

  @override
  List<_is.Column> get columns => [
    id,
    clientId,
    source,
    name,
    redirectUris,
    fetchedAt,
    addressHash,
    createdAt,
  ];
}

class OauthClientRowInclude extends _is.IncludeObject {
  OauthClientRowInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<_is.UuidValue?> get table => OauthClientRow.t;
}

class OauthClientRowIncludeList extends _is.IncludeList {
  OauthClientRowIncludeList._({
    _is.WhereExpressionBuilder<OauthClientRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(OauthClientRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => OauthClientRow.t;
}

class OauthClientRowRepository {
  const OauthClientRowRepository._();

  /// Returns a list of [OauthClientRow]s matching the given query parameters.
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
  Future<List<OauthClientRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<OauthClientRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<OauthClientRow>(
      where: where?.call(OauthClientRow.t),
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [OauthClientRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `OauthClientRow.t`.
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
  _ida.Stream<List<OauthClientRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<OauthClientRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<OauthClientRow>(
      where: where?.call(OauthClientRow.t),
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [OauthClientRow] matching the given query parameters.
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
  Future<OauthClientRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<OauthClientRowTable>? where,
    int? offset,
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<OauthClientRow>(
      where: where?.call(OauthClientRow.t),
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [OauthClientRow] by its [id] or null if no such row exists.
  Future<OauthClientRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<OauthClientRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [OauthClientRow]s in the list and returns the inserted rows.
  ///
  /// The returned [OauthClientRow]s will have their `id` fields set.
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
  Future<List<OauthClientRow>> insert(
    _is.DatabaseSession session,
    List<OauthClientRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<OauthClientRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [OauthClientRow] and returns the inserted row.
  ///
  /// The returned [OauthClientRow] will have its `id` field set.
  Future<OauthClientRow> insertRow(
    _is.DatabaseSession session,
    OauthClientRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<OauthClientRow>(row, transaction: transaction);
  }

  /// Upserts all [OauthClientRow]s in the list and returns the resulting rows.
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
  /// The returned [OauthClientRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<OauthClientRow>> upsert(
    _is.DatabaseSession session,
    List<OauthClientRow> rows, {
    required _is.ColumnSelections<OauthClientRowTable> conflictColumns,
    _is.ColumnSelections<OauthClientRowTable>? updateColumns,
    _is.WhereExpressionBuilder<OauthClientRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<OauthClientRow>(
      rows,
      conflictColumns: conflictColumns(OauthClientRow.t),
      updateColumns: updateColumns?.call(OauthClientRow.t),
      updateWhere: updateWhere?.call(OauthClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [OauthClientRow] and returns the resulting row.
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
  /// The returned [OauthClientRow] will have its `id` field set.
  Future<OauthClientRow?> upsertRow(
    _is.DatabaseSession session,
    OauthClientRow row, {
    required _is.ColumnSelections<OauthClientRowTable> conflictColumns,
    _is.ColumnSelections<OauthClientRowTable>? updateColumns,
    _is.WhereExpressionBuilder<OauthClientRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<OauthClientRow>(
      row,
      conflictColumns: conflictColumns(OauthClientRow.t),
      updateColumns: updateColumns?.call(OauthClientRow.t),
      updateWhere: updateWhere?.call(OauthClientRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [OauthClientRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<OauthClientRow>> update(
    _is.DatabaseSession session,
    List<OauthClientRow> rows, {
    _is.ColumnSelections<OauthClientRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<OauthClientRow>(
      rows,
      columns: columns?.call(OauthClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [OauthClientRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<OauthClientRow> updateRow(
    _is.DatabaseSession session,
    OauthClientRow row, {
    _is.ColumnSelections<OauthClientRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<OauthClientRow>(
      row,
      columns: columns?.call(OauthClientRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [OauthClientRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<OauthClientRow?> updateById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<OauthClientRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<OauthClientRow>(
      id,
      columnValues: columnValues(OauthClientRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [OauthClientRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<OauthClientRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<OauthClientRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<OauthClientRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<OauthClientRow>(
      columnValues: columnValues(OauthClientRow.t.updateTable),
      where: where(OauthClientRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [OauthClientRow]s in the list and returns the deleted rows.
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
  Future<List<OauthClientRow>> delete(
    _is.DatabaseSession session,
    List<OauthClientRow> rows, {
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<OauthClientRow>(
      rows,
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [OauthClientRow].
  Future<OauthClientRow> deleteRow(
    _is.DatabaseSession session,
    OauthClientRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<OauthClientRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<OauthClientRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<OauthClientRowTable> where,
    _is.OrderByBuilder<OauthClientRowTable>? orderBy,
    _is.OrderByListBuilder<OauthClientRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<OauthClientRow>(
      where: where(OauthClientRow.t),
      orderBy: orderBy?.call(OauthClientRow.t),
      orderByList: orderByList?.call(OauthClientRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<OauthClientRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<OauthClientRow>(
      where: where?.call(OauthClientRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [OauthClientRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<OauthClientRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<OauthClientRow>(
      where: where(OauthClientRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
