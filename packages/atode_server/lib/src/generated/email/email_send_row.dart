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

/// One message that the server sent (GH-55). It holds no address. The
/// limits count these rows, and the cleanup deletes them after one day.
abstract class EmailSendRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
  EmailSendRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.kind,
    required this.createdAt,
  });

  factory EmailSendRow({
    int? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String kind,
    required DateTime createdAt,
  }) = _EmailSendRowImpl;

  factory EmailSendRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return EmailSendRow(
      id: jsonSerialization['id'] as int?,
      accountId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.AccountRow>(
              jsonSerialization['account'],
            ),
      kind: jsonSerialization['kind'] as String,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = EmailSendRowTable();

  static const db = EmailSendRowRepository._();

  @override
  int? id;

  _i1.UuidValue accountId;

  _i2.AccountRow? account;

  /// `verify` or `recover`.
  String kind;

  DateTime createdAt;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [EmailSendRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  EmailSendRow copyWith({
    int? id,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
    String? kind,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'EmailSendRow',
      if (id != null) 'id': id,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'kind': kind,
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static EmailSendRowInclude include({_i2.AccountRowInclude? account}) {
    return EmailSendRowInclude._(account: account);
  }

  static EmailSendRowIncludeList includeList({
    _i1.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<EmailSendRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<EmailSendRowTable>? orderByList,
    EmailSendRowInclude? include,
  }) {
    return EmailSendRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailSendRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(EmailSendRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _EmailSendRowImpl extends EmailSendRow {
  _EmailSendRowImpl({
    int? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String kind,
    required DateTime createdAt,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         kind: kind,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [EmailSendRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  EmailSendRow copyWith({
    Object? id = _Undefined,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    String? kind,
    DateTime? createdAt,
  }) {
    return EmailSendRow(
      id: id is int? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      kind: kind ?? this.kind,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class EmailSendRowUpdateTable extends _i1.UpdateTable<EmailSendRowTable> {
  EmailSendRowUpdateTable(super.table);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> kind(String value) =>
      _i1.ColumnValue(table.kind, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);
}

class EmailSendRowTable extends _i1.Table<int?> {
  EmailSendRowTable({super.tableRelation}) : super(tableName: 'email_send') {
    updateTable = EmailSendRowUpdateTable(this);
    accountId = _i1.ColumnUuid('accountId', this);
    kind = _i1.ColumnString('kind', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
  }

  late final EmailSendRowUpdateTable updateTable;

  late final _i1.ColumnUuid accountId;

  _i2.AccountRowTable? _account;

  /// `verify` or `recover`.
  late final _i1.ColumnString kind;

  late final _i1.ColumnDateTime createdAt;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: EmailSendRow.t.accountId,
      foreignField: _i2.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _i2.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  @override
  List<_i1.Column> get columns => [id, accountId, kind, createdAt];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class EmailSendRowInclude extends _i1.IncludeObject {
  EmailSendRowInclude._({_i2.AccountRowInclude? account}) {
    _account = account;
  }

  _i2.AccountRowInclude? _account;

  @override
  Map<String, _i1.Include?> get includes => {'account': _account};

  @override
  _i1.Table<int?> get table => EmailSendRow.t;
}

class EmailSendRowIncludeList extends _i1.IncludeList {
  EmailSendRowIncludeList._({
    _i1.WhereExpressionBuilder<EmailSendRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(EmailSendRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => EmailSendRow.t;
}

class EmailSendRowRepository {
  const EmailSendRowRepository._();

  final attachRow = const EmailSendRowAttachRowRepository._();

  /// Returns a list of [EmailSendRow]s matching the given query parameters.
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
  Future<List<EmailSendRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<EmailSendRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _i1.Transaction? transaction,
    EmailSendRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [EmailSendRow] matching the given query parameters.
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
  Future<EmailSendRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<EmailSendRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<EmailSendRowTable>? orderByList,
    _i1.Transaction? transaction,
    EmailSendRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [EmailSendRow] by its [id] or null if no such row exists.
  Future<EmailSendRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    EmailSendRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<EmailSendRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [EmailSendRow]s in the list and returns the inserted rows.
  ///
  /// The returned [EmailSendRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<EmailSendRow>> insert(
    _i1.DatabaseSession session,
    List<EmailSendRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<EmailSendRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [EmailSendRow] and returns the inserted row.
  ///
  /// The returned [EmailSendRow] will have its `id` field set.
  Future<EmailSendRow> insertRow(
    _i1.DatabaseSession session,
    EmailSendRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<EmailSendRow>(row, transaction: transaction);
  }

  /// Updates all [EmailSendRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<EmailSendRow>> update(
    _i1.DatabaseSession session,
    List<EmailSendRow> rows, {
    _i1.ColumnSelections<EmailSendRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<EmailSendRow>(
      rows,
      columns: columns?.call(EmailSendRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [EmailSendRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<EmailSendRow> updateRow(
    _i1.DatabaseSession session,
    EmailSendRow row, {
    _i1.ColumnSelections<EmailSendRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<EmailSendRow>(
      row,
      columns: columns?.call(EmailSendRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [EmailSendRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<EmailSendRow?> updateById(
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<EmailSendRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<EmailSendRow>(
      id,
      columnValues: columnValues(EmailSendRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [EmailSendRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<EmailSendRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<EmailSendRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<EmailSendRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<EmailSendRowTable>? orderBy,
    _i1.OrderByListBuilder<EmailSendRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<EmailSendRow>(
      columnValues: columnValues(EmailSendRow.t.updateTable),
      where: where(EmailSendRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailSendRow.t),
      orderByList: orderByList?.call(EmailSendRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [EmailSendRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<EmailSendRow>> delete(
    _i1.DatabaseSession session,
    List<EmailSendRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<EmailSendRow>(rows, transaction: transaction);
  }

  /// Deletes a single [EmailSendRow].
  Future<EmailSendRow> deleteRow(
    _i1.DatabaseSession session,
    EmailSendRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<EmailSendRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<EmailSendRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<EmailSendRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<EmailSendRow>(
      where: where(EmailSendRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<EmailSendRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<EmailSendRow>(
      where: where?.call(EmailSendRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [EmailSendRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<EmailSendRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<EmailSendRow>(
      where: where(EmailSendRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class EmailSendRowAttachRowRepository {
  const EmailSendRowAttachRowRepository._();

  /// Creates a relation between the given [EmailSendRow] and [AccountRow]
  /// by setting the [EmailSendRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _i1.DatabaseSession session,
    EmailSendRow emailSendRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
  }) async {
    if (emailSendRow.id == null) {
      throw ArgumentError.notNull('emailSendRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $emailSendRow = emailSendRow.copyWith(accountId: account.id);
    await session.db.updateRow<EmailSendRow>(
      $emailSendRow,
      columns: [EmailSendRow.t.accountId],
      transaction: transaction,
    );
  }
}
