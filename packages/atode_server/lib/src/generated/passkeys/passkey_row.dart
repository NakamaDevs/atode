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

/// A passkey of an account (GH-53): the public half of a WebAuthn
/// credential. The server never has the private key.
abstract class PasskeyRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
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
    _is.UuidValue? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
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
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      credentialId: jsonSerialization['credentialId'] as String,
      publicKey: jsonSerialization['publicKey'] as String,
      algorithm: jsonSerialization['algorithm'] as int,
      signCount: jsonSerialization['signCount'] as int,
      backupEligible: _is.BoolJsonExtension.fromJson(
        jsonSerialization['backupEligible'],
      ),
      backupState: _is.BoolJsonExtension.fromJson(
        jsonSerialization['backupState'],
      ),
      label: jsonSerialization['label'] as String,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      lastUsedAt: jsonSerialization['lastUsedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['lastUsedAt']),
    );
  }

  static final t = PasskeyRowTable();

  static const db = PasskeyRowRepository._();

  @override
  _is.UuidValue? id;

  _is.UuidValue accountId;

  _iivzj9fr.AccountRow? account;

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
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [PasskeyRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  PasskeyRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedPasskeyRow$account(),
    String? credentialId,
    String? publicKey,
    int? algorithm,
    int? signCount,
    bool? backupEligible,
    bool? backupState,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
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

  static PasskeyRowInclude include({_iivzj9fr.AccountRowInclude? account}) {
    return PasskeyRowInclude._(account: account);
  }

  static PasskeyRowIncludeList includeList({
    _is.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    PasskeyRowInclude? include,
  }) {
    return PasskeyRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _UndefinedPasskeyRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedPasskeyRow$account();
}

class _PasskeyRowImpl extends PasskeyRow {
  _PasskeyRowImpl({
    _is.UuidValue? id,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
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
  @_is.useResult
  @override
  PasskeyRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedPasskeyRow$account(),
    String? credentialId,
    String? publicKey,
    int? algorithm,
    int? signCount,
    bool? backupEligible,
    bool? backupState,
    String? label,
    DateTime? createdAt,
    DateTime? lastUsedAt = const _is.$UndefinedDateTime(),
  }) {
    return PasskeyRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      credentialId: credentialId ?? this.credentialId,
      publicKey: publicKey ?? this.publicKey,
      algorithm: algorithm ?? this.algorithm,
      signCount: signCount ?? this.signCount,
      backupEligible: backupEligible ?? this.backupEligible,
      backupState: backupState ?? this.backupState,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt is _is.UndefinedSentinel
          ? this.lastUsedAt
          : lastUsedAt,
    );
  }
}

class PasskeyRowUpdateTable extends _is.UpdateTable<PasskeyRowTable> {
  PasskeyRowUpdateTable(super.table);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> credentialId(String value) =>
      _is.ColumnValue(table.credentialId, value);

  _is.ColumnValue<String, String> publicKey(String value) =>
      _is.ColumnValue(table.publicKey, value);

  _is.ColumnValue<int, int> algorithm(int value) =>
      _is.ColumnValue(table.algorithm, value);

  _is.ColumnValue<int, int> signCount(int value) =>
      _is.ColumnValue(table.signCount, value);

  _is.ColumnValue<bool, bool> backupEligible(bool value) =>
      _is.ColumnValue(table.backupEligible, value);

  _is.ColumnValue<bool, bool> backupState(bool value) =>
      _is.ColumnValue(table.backupState, value);

  _is.ColumnValue<String, String> label(String value) =>
      _is.ColumnValue(table.label, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);

  _is.ColumnValue<DateTime, DateTime> lastUsedAt(DateTime? value) =>
      _is.ColumnValue(table.lastUsedAt, value);
}

class PasskeyRowTable extends _is.Table<_is.UuidValue?> {
  PasskeyRowTable({super.tableRelation}) : super(tableName: 'passkey') {
    updateTable = PasskeyRowUpdateTable(this);
    accountId = _is.ColumnUuid('accountId', this);
    credentialId = _is.ColumnString('credentialId', this);
    publicKey = _is.ColumnString('publicKey', this);
    algorithm = _is.ColumnInt('algorithm', this);
    signCount = _is.ColumnInt('signCount', this);
    backupEligible = _is.ColumnBool('backupEligible', this);
    backupState = _is.ColumnBool('backupState', this);
    label = _is.ColumnString('label', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
    lastUsedAt = _is.ColumnDateTime('lastUsedAt', this);
  }

  late final PasskeyRowUpdateTable updateTable;

  late final _is.ColumnUuid accountId;

  _iivzj9fr.AccountRowTable? _account;

  /// The credential ID, as base64url without padding.
  late final _is.ColumnString credentialId;

  /// The COSE public key, as base64url without padding.
  late final _is.ColumnString publicKey;

  /// The COSE algorithm: -7 (ES256) or -257 (RS256).
  late final _is.ColumnInt algorithm;

  /// The signature counter of the last sign-in. Synced passkeys send 0.
  late final _is.ColumnInt signCount;

  /// The BE flag: the passkey can be synced. It never changes.
  late final _is.ColumnBool backupEligible;

  /// The BS flag at the last use: the passkey is synced.
  late final _is.ColumnBool backupState;

  /// The name that the person gave it, such as "MacBook".
  late final _is.ColumnString label;

  late final _is.ColumnDateTime createdAt;

  late final _is.ColumnDateTime lastUsedAt;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: PasskeyRow.t.accountId,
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
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    return null;
  }
}

class PasskeyRowInclude extends _is.IncludeObject {
  PasskeyRowInclude._({_iivzj9fr.AccountRowInclude? account}) {
    _account = account;
  }

  _iivzj9fr.AccountRowInclude? _account;

  @override
  Map<String, _is.Include?> get includes => {'account': _account};

  @override
  _is.Table<_is.UuidValue?> get table => PasskeyRow.t;
}

class PasskeyRowIncludeList extends _is.IncludeList {
  PasskeyRowIncludeList._({
    _is.WhereExpressionBuilder<PasskeyRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(PasskeyRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => PasskeyRow.t;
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _is.Transaction? transaction,
    PasskeyRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [PasskeyRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `PasskeyRow.t`.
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
  _ida.Stream<List<PasskeyRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    PasskeyRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? offset,
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _is.Transaction? transaction,
    PasskeyRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [PasskeyRow] by its [id] or null if no such row exists.
  Future<PasskeyRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    PasskeyRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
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
  ///
  /// If [noReturn] is set to `true`, the inserted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<PasskeyRow>> insert(
    _is.DatabaseSession session,
    List<PasskeyRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<PasskeyRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [PasskeyRow] and returns the inserted row.
  ///
  /// The returned [PasskeyRow] will have its `id` field set.
  Future<PasskeyRow> insertRow(
    _is.DatabaseSession session,
    PasskeyRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<PasskeyRow>(row, transaction: transaction);
  }

  /// Upserts all [PasskeyRow]s in the list and returns the resulting rows.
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
  /// The returned [PasskeyRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<PasskeyRow>> upsert(
    _is.DatabaseSession session,
    List<PasskeyRow> rows, {
    required _is.ColumnSelections<PasskeyRowTable> conflictColumns,
    _is.ColumnSelections<PasskeyRowTable>? updateColumns,
    _is.WhereExpressionBuilder<PasskeyRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<PasskeyRow>(
      rows,
      conflictColumns: conflictColumns(PasskeyRow.t),
      updateColumns: updateColumns?.call(PasskeyRow.t),
      updateWhere: updateWhere?.call(PasskeyRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [PasskeyRow] and returns the resulting row.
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
  /// The returned [PasskeyRow] will have its `id` field set.
  Future<PasskeyRow?> upsertRow(
    _is.DatabaseSession session,
    PasskeyRow row, {
    required _is.ColumnSelections<PasskeyRowTable> conflictColumns,
    _is.ColumnSelections<PasskeyRowTable>? updateColumns,
    _is.WhereExpressionBuilder<PasskeyRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<PasskeyRow>(
      row,
      conflictColumns: conflictColumns(PasskeyRow.t),
      updateColumns: updateColumns?.call(PasskeyRow.t),
      updateWhere: updateWhere?.call(PasskeyRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [PasskeyRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<PasskeyRow>> update(
    _is.DatabaseSession session,
    List<PasskeyRow> rows, {
    _is.ColumnSelections<PasskeyRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<PasskeyRow>(
      rows,
      columns: columns?.call(PasskeyRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [PasskeyRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<PasskeyRow> updateRow(
    _is.DatabaseSession session,
    PasskeyRow row, {
    _is.ColumnSelections<PasskeyRowTable>? columns,
    _is.Transaction? transaction,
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
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<PasskeyRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<PasskeyRow>(
      id,
      columnValues: columnValues(PasskeyRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [PasskeyRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<PasskeyRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<PasskeyRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<PasskeyRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<PasskeyRow>(
      columnValues: columnValues(PasskeyRow.t.updateTable),
      where: where(PasskeyRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [PasskeyRow]s in the list and returns the deleted rows.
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
  Future<List<PasskeyRow>> delete(
    _is.DatabaseSession session,
    List<PasskeyRow> rows, {
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<PasskeyRow>(
      rows,
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [PasskeyRow].
  Future<PasskeyRow> deleteRow(
    _is.DatabaseSession session,
    PasskeyRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<PasskeyRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<PasskeyRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<PasskeyRowTable> where,
    _is.OrderByBuilder<PasskeyRowTable>? orderBy,
    _is.OrderByListBuilder<PasskeyRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<PasskeyRow>(
      where: where(PasskeyRow.t),
      orderBy: orderBy?.call(PasskeyRow.t),
      orderByList: orderByList?.call(PasskeyRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<PasskeyRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<PasskeyRow>(
      where: where?.call(PasskeyRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [PasskeyRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<PasskeyRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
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
    _is.DatabaseSession session,
    PasskeyRow passkeyRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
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
