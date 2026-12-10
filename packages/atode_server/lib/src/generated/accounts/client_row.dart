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

/// A client (device) of an account, such as "Chrome on MacBook" (M8).
abstract class ClientRow
    implements _i1.TableRow<_i1.UuidValue?>, _i1.ProtocolSerialization {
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
  });

  factory ClientRow({
    _i1.UuidValue? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String label,
    required DateTime createdAt,
    DateTime? revokedAt,
    String? seedHash,
    String? kind,
    String? installationId,
    String? method,
  }) = _ClientRowImpl;

  factory ClientRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return ClientRow(
      id: jsonSerialization['id'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      accountId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.AccountRow>(
              jsonSerialization['account'],
            ),
      label: jsonSerialization['label'] as String,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      revokedAt: jsonSerialization['revokedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['revokedAt']),
      seedHash: jsonSerialization['seedHash'] as String?,
      kind: jsonSerialization['kind'] as String?,
      installationId: jsonSerialization['installationId'] as String?,
      method: jsonSerialization['method'] as String?,
    );
  }

  static final t = ClientRowTable();

  static const db = ClientRowRepository._();

  @override
  _i1.UuidValue? id;

  _i1.UuidValue accountId;

  _i2.AccountRow? account;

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

  @override
  _i1.Table<_i1.UuidValue?> get table => t;

  /// Returns a shallow copy of this [ClientRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  ClientRow copyWith({
    _i1.UuidValue? id,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
    String? label,
    DateTime? createdAt,
    DateTime? revokedAt,
    String? seedHash,
    String? kind,
    String? installationId,
    String? method,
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
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static ClientRowInclude include({_i2.AccountRowInclude? account}) {
    return ClientRowInclude._(account: account);
  }

  static ClientRowIncludeList includeList({
    _i1.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<ClientRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<ClientRowTable>? orderByList,
    ClientRowInclude? include,
  }) {
    return ClientRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ClientRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(ClientRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _ClientRowImpl extends ClientRow {
  _ClientRowImpl({
    _i1.UuidValue? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String label,
    required DateTime createdAt,
    DateTime? revokedAt,
    String? seedHash,
    String? kind,
    String? installationId,
    String? method,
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
       );

  /// Returns a shallow copy of this [ClientRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  ClientRow copyWith({
    Object? id = _Undefined,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    String? label,
    DateTime? createdAt,
    Object? revokedAt = _Undefined,
    Object? seedHash = _Undefined,
    Object? kind = _Undefined,
    Object? installationId = _Undefined,
    Object? method = _Undefined,
  }) {
    return ClientRow(
      id: id is _i1.UuidValue? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      revokedAt: revokedAt is DateTime? ? revokedAt : this.revokedAt,
      seedHash: seedHash is String? ? seedHash : this.seedHash,
      kind: kind is String? ? kind : this.kind,
      installationId: installationId is String?
          ? installationId
          : this.installationId,
      method: method is String? ? method : this.method,
    );
  }
}

class ClientRowUpdateTable extends _i1.UpdateTable<ClientRowTable> {
  ClientRowUpdateTable(super.table);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> label(String value) =>
      _i1.ColumnValue(table.label, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> revokedAt(DateTime? value) =>
      _i1.ColumnValue(table.revokedAt, value);

  _i1.ColumnValue<String, String> seedHash(String? value) =>
      _i1.ColumnValue(table.seedHash, value);

  _i1.ColumnValue<String, String> kind(String? value) =>
      _i1.ColumnValue(table.kind, value);

  _i1.ColumnValue<String, String> installationId(String? value) =>
      _i1.ColumnValue(table.installationId, value);

  _i1.ColumnValue<String, String> method(String? value) =>
      _i1.ColumnValue(table.method, value);
}

class ClientRowTable extends _i1.Table<_i1.UuidValue?> {
  ClientRowTable({super.tableRelation}) : super(tableName: 'client') {
    updateTable = ClientRowUpdateTable(this);
    accountId = _i1.ColumnUuid('accountId', this);
    label = _i1.ColumnString('label', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    revokedAt = _i1.ColumnDateTime('revokedAt', this);
    seedHash = _i1.ColumnString('seedHash', this);
    kind = _i1.ColumnString('kind', this);
    installationId = _i1.ColumnString('installationId', this);
    method = _i1.ColumnString('method', this);
  }

  late final ClientRowUpdateTable updateTable;

  late final _i1.ColumnUuid accountId;

  _i2.AccountRowTable? _account;

  late final _i1.ColumnString label;

  late final _i1.ColumnDateTime createdAt;

  late final _i1.ColumnDateTime revokedAt;

  /// The hash of the M7 token that the server gave this client at start.
  /// It stays after the token is traded, revoked, or cleaned up, so a
  /// later start does not make the token again (GH-54). The cleanup keeps
  /// a client that has it.
  late final _i1.ColumnString seedHash;

  /// The `client_id` of the browser hand-off that made it, such as
  /// `atode-cli` (GH-53). Null for a client from the web app.
  late final _i1.ColumnString kind;

  /// The installation that signed in (GH-53). The same installation gets
  /// the same row again.
  late final _i1.ColumnString installationId;

  /// How the person signed in for it: `passkey`, `github`, or `token`.
  late final _i1.ColumnString method;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: ClientRow.t.accountId,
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
    accountId,
    label,
    createdAt,
    revokedAt,
    seedHash,
    kind,
    installationId,
    method,
  ];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class ClientRowInclude extends _i1.IncludeObject {
  ClientRowInclude._({_i2.AccountRowInclude? account}) {
    _account = account;
  }

  _i2.AccountRowInclude? _account;

  @override
  Map<String, _i1.Include?> get includes => {'account': _account};

  @override
  _i1.Table<_i1.UuidValue?> get table => ClientRow.t;
}

class ClientRowIncludeList extends _i1.IncludeList {
  ClientRowIncludeList._({
    _i1.WhereExpressionBuilder<ClientRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(ClientRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<_i1.UuidValue?> get table => ClientRow.t;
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<ClientRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<ClientRowTable>? orderByList,
    _i1.Transaction? transaction,
    ClientRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<ClientRow>(
      where: where?.call(ClientRow.t),
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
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
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<ClientRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<ClientRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<ClientRowTable>? orderByList,
    _i1.Transaction? transaction,
    ClientRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<ClientRow>(
      where: where?.call(ClientRow.t),
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [ClientRow] by its [id] or null if no such row exists.
  Future<ClientRow?> findById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    _i1.Transaction? transaction,
    ClientRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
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
  Future<List<ClientRow>> insert(
    _i1.DatabaseSession session,
    List<ClientRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<ClientRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [ClientRow] and returns the inserted row.
  ///
  /// The returned [ClientRow] will have its `id` field set.
  Future<ClientRow> insertRow(
    _i1.DatabaseSession session,
    ClientRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<ClientRow>(row, transaction: transaction);
  }

  /// Updates all [ClientRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<ClientRow>> update(
    _i1.DatabaseSession session,
    List<ClientRow> rows, {
    _i1.ColumnSelections<ClientRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<ClientRow>(
      rows,
      columns: columns?.call(ClientRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [ClientRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<ClientRow> updateRow(
    _i1.DatabaseSession session,
    ClientRow row, {
    _i1.ColumnSelections<ClientRowTable>? columns,
    _i1.Transaction? transaction,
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
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    required _i1.ColumnValueListBuilder<ClientRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<ClientRow>(
      id,
      columnValues: columnValues(ClientRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [ClientRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<ClientRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<ClientRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<ClientRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<ClientRowTable>? orderBy,
    _i1.OrderByListBuilder<ClientRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<ClientRow>(
      columnValues: columnValues(ClientRow.t.updateTable),
      where: where(ClientRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ClientRow.t),
      orderByList: orderByList?.call(ClientRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [ClientRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<ClientRow>> delete(
    _i1.DatabaseSession session,
    List<ClientRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<ClientRow>(rows, transaction: transaction);
  }

  /// Deletes a single [ClientRow].
  Future<ClientRow> deleteRow(
    _i1.DatabaseSession session,
    ClientRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<ClientRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<ClientRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<ClientRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<ClientRow>(
      where: where(ClientRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<ClientRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<ClientRow>(
      where: where?.call(ClientRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [ClientRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<ClientRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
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
    _i1.DatabaseSession session,
    ClientRow clientRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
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
