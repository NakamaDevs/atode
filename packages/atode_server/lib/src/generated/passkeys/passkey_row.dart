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

/// A passkey of an account (GH-53): the public half of a WebAuthn
/// credential. The server never has the private key.
abstract class PasskeyRow
    implements _i1.TableRow<_i1.UuidValue?>, _i1.ProtocolSerialization {
  PasskeyRow._({
    this.id,
    required this.accountId,
    this.account,
    required this.credentialId,
    required this.publicKey,
    required this.algorithm,
    required this.signCount,
    required this.backupEligible,
    required this.backupState,
    required this.label,
    required this.createdAt,
    this.lastUsedAt,
  });

  factory PasskeyRow({
    _i1.UuidValue? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String credentialId,
    required String publicKey,
    required int algorithm,
    required int signCount,
    required bool backupEligible,
    required bool backupState,
    required String label,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) = _PasskeyRowImpl;

  factory PasskeyRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return PasskeyRow(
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
      credentialId: jsonSerialization['credentialId'] as String,
      publicKey: jsonSerialization['publicKey'] as String,
      algorithm: jsonSerialization['algorithm'] as int,
      signCount: jsonSerialization['signCount'] as int,
      backupEligible: _i1.BoolJsonExtension.fromJson(
        jsonSerialization['backupEligible'],
      ),
      backupState: _i1.BoolJsonExtension.fromJson(
        jsonSerialization['backupState'],
      ),
      label: jsonSerialization['label'] as String,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
    );
  }

  static final t = PasskeyRowTable();

  static const db = PasskeyRowRepository._();

  @override
  _i1.UuidValue? id;

  _i1.UuidValue accountId;

  _i2.AccountRow? account;

  /// The credential ID, as base64url without padding.
  String credentialId;

  /// The COSE public key, as base64url without padding.
  String publicKey;

  /// The COSE algorithm: -7 (ES256) or -257 (RS256).
  int algorithm;

  /// The signature counter of the last sign-in. Synced passkeys send 0.
  int signCount;

  /// The BE flag: the passkey can be synced. It never changes.
  bool backupEligible;

  /// The BS flag at the last use: the passkey is synced.
  bool backupState;

  /// The name that the person gave it, such as "MacBook".
  String label;

  DateTime createdAt;

  DateTime? lastUsedAt;

  @override
  _i1.Table<_i1.UuidValue?> get table => t;

  /// Returns a shallow copy of this [PasskeyRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  PasskeyRow copyWith({
    _i1.UuidValue? id,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
    String? credentialId,
    String? publicKey,
    int? algorithm,
    int? signCount,
    bool? backupEligible,
    bool? backupState,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'PasskeyRow',
      if (id != null) 'id': id?.toJson(),
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'credentialId': credentialId,
      'publicKey': publicKey,
      'algorithm': algorithm,
      'signCount': signCount,
      'backupEligible': backupEligible,
      'backupState': backupState,
      'label': label,
      'createdAt': createdAt.toJson(),
      if (lastUsedAt != null) 'lastUsedAt': lastUsedAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static PasskeyRowInclude include({_i2.AccountRowInclude? account}) {
    return PasskeyRowInclude._(account: account);
  }

  static PasskeyRowIncludeList includeList({
    _i1.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<PasskeyRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<PasskeyRowTable>? orderByList,
    PasskeyRowInclude? include,
  }) {
    return PasskeyRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(PasskeyRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(PasskeyRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _PasskeyRowImpl extends PasskeyRow {
  _PasskeyRowImpl({
    _i1.UuidValue? id,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required String credentialId,
    required String publicKey,
    required int algorithm,
    required int signCount,
    required bool backupEligible,
    required bool backupState,
    required String label,
    required DateTime createdAt,
    DateTime? lastUsedAt,
  }) : super._(
         id: id,
         accountId: accountId,
         account: account,
         credentialId: credentialId,
         publicKey: publicKey,
         algorithm: algorithm,
         signCount: signCount,
         backupEligible: backupEligible,
         backupState: backupState,
         label: label,
         createdAt: createdAt,
         lastUsedAt: lastUsedAt,
       );

  /// Returns a shallow copy of this [PasskeyRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  PasskeyRow copyWith({
    Object? id = _Undefined,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    String? credentialId,
    String? publicKey,
    int? algorithm,
    int? signCount,
    bool? backupEligible,
    bool? backupState,
    String? label,
    DateTime? createdAt,
    Object? lastUsedAt = _Undefined,
  }) {
    return PasskeyRow(
      id: id is _i1.UuidValue? ? id : this.id,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      credentialId: credentialId ?? this.credentialId,
      publicKey: publicKey ?? this.publicKey,
      algorithm: algorithm ?? this.algorithm,
      signCount: signCount ?? this.signCount,
      backupEligible: backupEligible ?? this.backupEligible,
      backupState: backupState ?? this.backupState,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is DateTime? ? lastUsedAt : this.lastUsedAt,
    );
  }
}

class PasskeyRowUpdateTable extends _i1.UpdateTable<PasskeyRowTable> {
  PasskeyRowUpdateTable(super.table);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> credentialId(String value) =>
      _i1.ColumnValue(table.credentialId, value);

  _i1.ColumnValue<String, String> publicKey(String value) =>
      _i1.ColumnValue(table.publicKey, value);

  _i1.ColumnValue<int, int> algorithm(int value) =>
      _i1.ColumnValue(table.algorithm, value);

  _i1.ColumnValue<int, int> signCount(int value) =>
      _i1.ColumnValue(table.signCount, value);

  _i1.ColumnValue<bool, bool> backupEligible(bool value) =>
      _i1.ColumnValue(table.backupEligible, value);

  _i1.ColumnValue<bool, bool> backupState(bool value) =>
      _i1.ColumnValue(table.backupState, value);

  _i1.ColumnValue<String, String> label(String value) =>
      _i1.ColumnValue(table.label, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime? value) =>
      _i1.ColumnValue(table.lastUsedAt, value);
}

class PasskeyRowTable extends _i1.Table<_i1.UuidValue?> {
  PasskeyRowTable({super.tableRelation}) : super(tableName: 'passkey') {
    updateTable = PasskeyRowUpdateTable(this);
    accountId = _i1.ColumnUuid('accountId', this);
    credentialId = _i1.ColumnString('credentialId', this);
    publicKey = _i1.ColumnString('publicKey', this);
    algorithm = _i1.ColumnInt('algorithm', this);
    signCount = _i1.ColumnInt('signCount', this);
    backupEligible = _i1.ColumnBool('backupEligible', this);
    backupState = _i1.ColumnBool('backupState', this);
    label = _i1.ColumnString('label', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    lastUsedAt = _i1.ColumnDateTime('lastUsedAt', this);
  }

  late final PasskeyRowUpdateTable updateTable;

  late final _i1.ColumnUuid accountId;

  _i2.AccountRowTable? _account;

  /// The credential ID, as base64url without padding.
  late final _i1.ColumnString credentialId;

  /// The COSE public key, as base64url without padding.
  late final _i1.ColumnString publicKey;

  /// The COSE algorithm: -7 (ES256) or -257 (RS256).
  late final _i1.ColumnInt algorithm;

  /// The signature counter of the last sign-in. Synced passkeys send 0.
  late final _i1.ColumnInt signCount;

  /// The BE flag: the passkey can be synced. It never changes.
  late final _i1.ColumnBool backupEligible;

  /// The BS flag at the last use: the passkey is synced.
  late final _i1.ColumnBool backupState;

  /// The name that the person gave it, such as "MacBook".
  late final _i1.ColumnString label;

  late final _i1.ColumnDateTime createdAt;

  late final _i1.ColumnDateTime lastUsedAt;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: PasskeyRow.t.accountId,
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
    credentialId,
    publicKey,
    algorithm,
    signCount,
    backupEligible,
    backupState,
    label,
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

class PasskeyRowInclude extends _i1.IncludeObject {
  PasskeyRowInclude._({_i2.AccountRowInclude? account}) {
    _account = account;
  }

  _i2.AccountRowInclude? _account;

  @override
  Map<String, _i1.Include?> get includes => {'account': _account};

  @override
  _i1.Table<_i1.UuidValue?> get table => PasskeyRow.t;
}

class PasskeyRowIncludeList extends _i1.IncludeList {
  PasskeyRowIncludeList._({
    _i1.WhereExpressionBuilder<PasskeyRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(PasskeyRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<_i1.UuidValue?> get table => PasskeyRow.t;
}

class PasskeyRowRepository {
  const PasskeyRowRepository._();

  final attachRow = const PasskeyRowAttachRowRepository._();

  /// Returns a list of [PasskeyRow]s matching the given query parameters.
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
  Future<List<PasskeyRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<PasskeyRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _i1.Transaction? transaction,
    PasskeyRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [PasskeyRow] matching the given query parameters.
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
  Future<PasskeyRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<PasskeyRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _i1.Transaction? transaction,
    PasskeyRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [PasskeyRow] by its [id] or null if no such row exists.
  Future<PasskeyRow?> findById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    _i1.Transaction? transaction,
    PasskeyRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<PasskeyRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [PasskeyRow]s in the list and returns the inserted rows.
  ///
  /// The returned [PasskeyRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<PasskeyRow>> insert(
    _i1.DatabaseSession session,
    List<PasskeyRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<PasskeyRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [PasskeyRow] and returns the inserted row.
  ///
  /// The returned [PasskeyRow] will have its `id` field set.
  Future<PasskeyRow> insertRow(
    _i1.DatabaseSession session,
    PasskeyRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<PasskeyRow>(row, transaction: transaction);
  }

  /// Updates all [PasskeyRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<PasskeyRow>> update(
    _i1.DatabaseSession session,
    List<PasskeyRow> rows, {
    _i1.ColumnSelections<PasskeyRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<PasskeyRow>(
      rows,
      columns: columns?.call(PasskeyRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [PasskeyRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<PasskeyRow> updateRow(
    _i1.DatabaseSession session,
    PasskeyRow row, {
    _i1.ColumnSelections<PasskeyRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<PasskeyRow>(
      row,
      columns: columns?.call(PasskeyRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [PasskeyRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<PasskeyRow?> updateById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    required _i1.ColumnValueListBuilder<PasskeyRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<PasskeyRow>(
      id,
      columnValues: columnValues(PasskeyRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [PasskeyRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<PasskeyRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<PasskeyRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<PasskeyRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<PasskeyRowTable>? orderBy,
    _i1.OrderByListBuilder<PasskeyRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<PasskeyRow>(
      columnValues: columnValues(PasskeyRow.t.updateTable),
      where: where(PasskeyRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [PasskeyRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<PasskeyRow>> delete(
    _i1.DatabaseSession session,
    List<PasskeyRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<PasskeyRow>(rows, transaction: transaction);
  }

  /// Deletes a single [PasskeyRow].
  Future<PasskeyRow> deleteRow(
    _i1.DatabaseSession session,
    PasskeyRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<PasskeyRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<PasskeyRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<PasskeyRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<PasskeyRow>(
      where: where(PasskeyRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [PasskeyRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<PasskeyRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<PasskeyRow>(
      where: where(PasskeyRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class PasskeyRowAttachRowRepository {
  const PasskeyRowAttachRowRepository._();

  /// Creates a relation between the given [PasskeyRow] and [AccountRow]
  /// by setting the [PasskeyRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _i1.DatabaseSession session,
    PasskeyRow passkeyRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
  }) async {
    if (passkeyRow.id == null) {
      throw ArgumentError.notNull('passkeyRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $passkeyRow = passkeyRow.copyWith(accountId: account.id);
    await session.db.updateRow<PasskeyRow>(
      $passkeyRow,
      columns: [PasskeyRow.t.accountId],
      transaction: transaction,
    );
  }
}
