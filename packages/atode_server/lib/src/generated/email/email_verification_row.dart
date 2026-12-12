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

/// An email address that waits for its check (GH-55). Only the SHA-256
/// of the code of the link is stored. An account has at most one.
abstract class EmailVerificationRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
  EmailVerificationRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.email,
    required this.codeHash,
    required this.createdAt,
    required this.expiresAt,
  });

  factory EmailVerificationRow({
    int? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String email,
    required String codeHash,
    required DateTime createdAt,
    required DateTime expiresAt,
  }) = _EmailVerificationRowImpl;

  factory EmailVerificationRow.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return EmailVerificationRow(
      id: jsonSerialization['id'] as int?,
      accountId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _i3.Protocol().deserialize<_i2.AccountRow>(
              jsonSerialization['account'],
            ),
      email: jsonSerialization['email'] as String,
      codeHash: jsonSerialization['codeHash'] as String,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      expiresAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['expiresAt'],
      ),
    );
  }

  static final t = EmailVerificationRowTable();

  static const db = EmailVerificationRowRepository._();

  @override
  int? id;

  _i1.UuidValue accountId;

  _i2.AccountRow? account;

  /// The address, in lower case.
  String email;

  /// The hex SHA-256 of the code.
  String codeHash;

  DateTime createdAt;

  DateTime expiresAt;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [EmailVerificationRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  EmailVerificationRow copyWith({
    int? id,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
    String? email,
    String? codeHash,
    DateTime? createdAt,
    DateTime? expiresAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'EmailVerificationRow',
      if (id != null) 'id': id,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'email': email,
      'codeHash': codeHash,
      'createdAt': createdAt.toJson(),
      'expiresAt': expiresAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static EmailVerificationRowInclude include({_i2.AccountRowInclude? account}) {
    return EmailVerificationRowInclude._(account: account);
  }

  static EmailVerificationRowIncludeList includeList({
    _i1.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    EmailVerificationRowInclude? include,
  }) {
    return EmailVerificationRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(EmailVerificationRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _EmailVerificationRowImpl extends EmailVerificationRow {
  _EmailVerificationRowImpl({
    int? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String email,
    required String codeHash,
    required DateTime createdAt,
    required DateTime expiresAt,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         email: email,
         codeHash: codeHash,
         createdAt: createdAt,
         expiresAt: expiresAt,
       );

  /// Returns a shallow copy of this [EmailVerificationRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  EmailVerificationRow copyWith({
    Object? id = _Undefined,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    String? email,
    String? codeHash,
    DateTime? createdAt,
    DateTime? expiresAt,
  }) {
    return EmailVerificationRow(
      id: id is int? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      email: email ?? this.email,
      codeHash: codeHash ?? this.codeHash,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }
}

class EmailVerificationRowUpdateTable
    extends _i1.UpdateTable<EmailVerificationRowTable> {
  EmailVerificationRowUpdateTable(super.table);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> email(String value) =>
      _i1.ColumnValue(table.email, value);

  _i1.ColumnValue<String, String> codeHash(String value) =>
      _i1.ColumnValue(table.codeHash, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> expiresAt(DateTime value) =>
      _i1.ColumnValue(table.expiresAt, value);
}

class EmailVerificationRowTable extends _i1.Table<int?> {
  EmailVerificationRowTable({super.tableRelation})
    : super(tableName: 'email_verification') {
    updateTable = EmailVerificationRowUpdateTable(this);
    accountId = _i1.ColumnUuid('accountId', this);
    email = _i1.ColumnString('email', this);
    codeHash = _i1.ColumnString('codeHash', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    expiresAt = _i1.ColumnDateTime('expiresAt', this);
  }

  late final EmailVerificationRowUpdateTable updateTable;

  late final _i1.ColumnUuid accountId;

  _i2.AccountRowTable? _account;

  /// The address, in lower case.
  late final _i1.ColumnString email;

  /// The hex SHA-256 of the code.
  late final _i1.ColumnString codeHash;

  late final _i1.ColumnDateTime createdAt;

  late final _i1.ColumnDateTime expiresAt;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: EmailVerificationRow.t.accountId,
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
    email,
    codeHash,
    createdAt,
    expiresAt,
  ];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class EmailVerificationRowInclude extends _i1.IncludeObject {
  EmailVerificationRowInclude._({_i2.AccountRowInclude? account}) {
    _account = account;
  }

  _i2.AccountRowInclude? _account;

  @override
  Map<String, _i1.Include?> get includes => {'account': _account};

  @override
  _i1.Table<int?> get table => EmailVerificationRow.t;
}

class EmailVerificationRowIncludeList extends _i1.IncludeList {
  EmailVerificationRowIncludeList._({
    _i1.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(EmailVerificationRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => EmailVerificationRow.t;
}

class EmailVerificationRowRepository {
  const EmailVerificationRowRepository._();

  final attachRow = const EmailVerificationRowAttachRowRepository._();

  /// Returns a list of [EmailVerificationRow]s matching the given query parameters.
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
  Future<List<EmailVerificationRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _i1.Transaction? transaction,
    EmailVerificationRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [EmailVerificationRow] matching the given query parameters.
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
  Future<EmailVerificationRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    _i1.Transaction? transaction,
    EmailVerificationRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [EmailVerificationRow] by its [id] or null if no such row exists.
  Future<EmailVerificationRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    EmailVerificationRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<EmailVerificationRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [EmailVerificationRow]s in the list and returns the inserted rows.
  ///
  /// The returned [EmailVerificationRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<EmailVerificationRow>> insert(
    _i1.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<EmailVerificationRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [EmailVerificationRow] and returns the inserted row.
  ///
  /// The returned [EmailVerificationRow] will have its `id` field set.
  Future<EmailVerificationRow> insertRow(
    _i1.DatabaseSession session,
    EmailVerificationRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<EmailVerificationRow>(
      row,
      transaction: transaction,
    );
  }

  /// Updates all [EmailVerificationRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<EmailVerificationRow>> update(
    _i1.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    _i1.ColumnSelections<EmailVerificationRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<EmailVerificationRow>(
      rows,
      columns: columns?.call(EmailVerificationRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [EmailVerificationRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<EmailVerificationRow> updateRow(
    _i1.DatabaseSession session,
    EmailVerificationRow row, {
    _i1.ColumnSelections<EmailVerificationRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<EmailVerificationRow>(
      row,
      columns: columns?.call(EmailVerificationRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [EmailVerificationRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<EmailVerificationRow?> updateById(
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<EmailVerificationRowUpdateTable>
    columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<EmailVerificationRow>(
      id,
      columnValues: columnValues(EmailVerificationRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [EmailVerificationRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<EmailVerificationRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<EmailVerificationRowUpdateTable>
    columnValues,
    required _i1.WhereExpressionBuilder<EmailVerificationRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<EmailVerificationRowTable>? orderBy,
    _i1.OrderByListBuilder<EmailVerificationRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<EmailVerificationRow>(
      columnValues: columnValues(EmailVerificationRow.t.updateTable),
      where: where(EmailVerificationRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(EmailVerificationRow.t),
      orderByList: orderByList?.call(EmailVerificationRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [EmailVerificationRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<EmailVerificationRow>> delete(
    _i1.DatabaseSession session,
    List<EmailVerificationRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<EmailVerificationRow>(
      rows,
      transaction: transaction,
    );
  }

  /// Deletes a single [EmailVerificationRow].
  Future<EmailVerificationRow> deleteRow(
    _i1.DatabaseSession session,
    EmailVerificationRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<EmailVerificationRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<EmailVerificationRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<EmailVerificationRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<EmailVerificationRow>(
      where: where(EmailVerificationRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<EmailVerificationRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<EmailVerificationRow>(
      where: where?.call(EmailVerificationRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [EmailVerificationRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<EmailVerificationRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<EmailVerificationRow>(
      where: where(EmailVerificationRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class EmailVerificationRowAttachRowRepository {
  const EmailVerificationRowAttachRowRepository._();

  /// Creates a relation between the given [EmailVerificationRow] and [AccountRow]
  /// by setting the [EmailVerificationRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _i1.DatabaseSession session,
    EmailVerificationRow emailVerificationRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
  }) async {
    if (emailVerificationRow.id == null) {
      throw ArgumentError.notNull('emailVerificationRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $emailVerificationRow = emailVerificationRow.copyWith(
      accountId: account.id,
    );
    await session.db.updateRow<EmailVerificationRow>(
      $emailVerificationRow,
      columns: [EmailVerificationRow.t.accountId],
      transaction: transaction,
    );
  }
}
