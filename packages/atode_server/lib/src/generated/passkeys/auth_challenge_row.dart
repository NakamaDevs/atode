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

import 'package:serverpod/serverpod.dart' as _i1;

/// A WebAuthn challenge that the server issued (GH-53). Only the SHA-256
/// of the challenge is stored. It works one time, for a short time.
abstract class AuthChallengeRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
  AuthChallengeRow._({
    this.id,
    required this.challengeHash,
    required this.purpose,
    this.grant,
    this.grantHash,
    this.accountId,
    this.userHandle,
    this.displayName,
    this.requestId,
    required this.createdAt,
  });

  factory AuthChallengeRow({
    int? id,
    required String challengeHash,
    required String purpose,
    String? grant,
    String? grantHash,
    _i1.UuidValue? accountId,
    String? userHandle,
    String? displayName,
    _i1.UuidValue? requestId,
    required DateTime createdAt,
  }) = _AuthChallengeRowImpl;

  factory AuthChallengeRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return AuthChallengeRow(
      id: jsonSerialization['id'] as int?,
      challengeHash: jsonSerialization['challengeHash'] as String,
      purpose: jsonSerialization['purpose'] as String,
      grant: jsonSerialization['grant'] as String?,
      grantHash: jsonSerialization['grantHash'] as String?,
      accountId: jsonSerialization['accountId'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['accountId']),
      userHandle: jsonSerialization['userHandle'] as String?,
      displayName: jsonSerialization['displayName'] as String?,
      requestId: jsonSerialization['requestId'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['requestId']),
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = AuthChallengeRowTable();

  static const db = AuthChallengeRowRepository._();

  @override
  int? id;

  /// The hex SHA-256 of the base64url challenge text.
  String challengeHash;

  /// `register` or `sign-in`.
  String purpose;

  /// What lets a registration happen: `session`, `invite`, or `recovery`.
  String? grant;

  /// The hash of the invite code or the recovery code of the grant.
  String? grantHash;

  /// The account that gets the passkey. Null for a new account.
  _i1.UuidValue? accountId;

  /// The user handle in the options, as base64url.
  String? userHandle;

  /// The display name of a new account.
  String? displayName;

  /// The pending hand-off that this sign-in allows.
  _i1.UuidValue? requestId;

  DateTime createdAt;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [AuthChallengeRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  AuthChallengeRow copyWith({
    int? id,
    String? challengeHash,
    String? purpose,
    String? grant,
    String? grantHash,
    _i1.UuidValue? accountId,
    String? userHandle,
    String? displayName,
    _i1.UuidValue? requestId,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AuthChallengeRow',
      if (id != null) 'id': id,
      'challengeHash': challengeHash,
      'purpose': purpose,
      if (grant != null) 'grant': grant,
      if (grantHash != null) 'grantHash': grantHash,
      if (accountId != null) 'accountId': accountId?.toJson(),
      if (userHandle != null) 'userHandle': userHandle,
      if (displayName != null) 'displayName': displayName,
      if (requestId != null) 'requestId': requestId?.toJson(),
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static AuthChallengeRowInclude include() {
    return AuthChallengeRowInclude._();
  }

  static AuthChallengeRowIncludeList includeList({
    _i1.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    AuthChallengeRowInclude? include,
  }) {
    return AuthChallengeRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(AuthChallengeRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _AuthChallengeRowImpl extends AuthChallengeRow {
  _AuthChallengeRowImpl({
    int? id,
    required String challengeHash,
    required String purpose,
    String? grant,
    String? grantHash,
    _i1.UuidValue? accountId,
    String? userHandle,
    String? displayName,
    _i1.UuidValue? requestId,
    required DateTime createdAt,
  }) : super._(
         id: id,
         challengeHash: challengeHash,
         purpose: purpose,
         grant: grant,
         grantHash: grantHash,
         accountId: accountId,
         userHandle: userHandle,
         displayName: displayName,
         requestId: requestId,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [AuthChallengeRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  AuthChallengeRow copyWith({
    Object? id = _Undefined,
    String? challengeHash,
    String? purpose,
    Object? grant = _Undefined,
    Object? grantHash = _Undefined,
    Object? accountId = _Undefined,
    Object? userHandle = _Undefined,
    Object? displayName = _Undefined,
    Object? requestId = _Undefined,
    DateTime? createdAt,
  }) {
    return AuthChallengeRow(
      id: id is int? ? id : this.id,
      challengeHash: challengeHash ?? this.challengeHash,
      purpose: purpose ?? this.purpose,
      grant: grant is String? ? grant : this.grant,
      grantHash: grantHash is String? ? grantHash : this.grantHash,
      accountId: accountId is _i1.UuidValue? ? accountId : this.accountId,
      userHandle: userHandle is String? ? userHandle : this.userHandle,
      displayName: displayName is String? ? displayName : this.displayName,
      requestId: requestId is _i1.UuidValue? ? requestId : this.requestId,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class AuthChallengeRowUpdateTable
    extends _i1.UpdateTable<AuthChallengeRowTable> {
  AuthChallengeRowUpdateTable(super.table);

  _i1.ColumnValue<String, String> challengeHash(String value) =>
      _i1.ColumnValue(table.challengeHash, value);

  _i1.ColumnValue<String, String> purpose(String value) =>
      _i1.ColumnValue(table.purpose, value);

  _i1.ColumnValue<String, String> grant(String? value) =>
      _i1.ColumnValue(table.grant, value);

  _i1.ColumnValue<String, String> grantHash(String? value) =>
      _i1.ColumnValue(table.grantHash, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue? value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> userHandle(String? value) =>
      _i1.ColumnValue(table.userHandle, value);

  _i1.ColumnValue<String, String> displayName(String? value) =>
      _i1.ColumnValue(table.displayName, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> requestId(
    _i1.UuidValue? value,
  ) => _i1.ColumnValue(table.requestId, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);
}

class AuthChallengeRowTable extends _i1.Table<int?> {
  AuthChallengeRowTable({super.tableRelation})
    : super(tableName: 'auth_challenge') {
    updateTable = AuthChallengeRowUpdateTable(this);
    challengeHash = _i1.ColumnString('challengeHash', this);
    purpose = _i1.ColumnString('purpose', this);
    grant = _i1.ColumnString('grant', this);
    grantHash = _i1.ColumnString('grantHash', this);
    accountId = _i1.ColumnUuid('accountId', this);
    userHandle = _i1.ColumnString('userHandle', this);
    displayName = _i1.ColumnString('displayName', this);
    requestId = _i1.ColumnUuid('requestId', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
  }

  late final AuthChallengeRowUpdateTable updateTable;

  /// The hex SHA-256 of the base64url challenge text.
  late final _i1.ColumnString challengeHash;

  /// `register` or `sign-in`.
  late final _i1.ColumnString purpose;

  /// What lets a registration happen: `session`, `invite`, or `recovery`.
  late final _i1.ColumnString grant;

  /// The hash of the invite code or the recovery code of the grant.
  late final _i1.ColumnString grantHash;

  /// The account that gets the passkey. Null for a new account.
  late final _i1.ColumnUuid accountId;

  /// The user handle in the options, as base64url.
  late final _i1.ColumnString userHandle;

  /// The display name of a new account.
  late final _i1.ColumnString displayName;

  /// The pending hand-off that this sign-in allows.
  late final _i1.ColumnUuid requestId;

  late final _i1.ColumnDateTime createdAt;

  @override
  List<_i1.Column> get columns => [
    id,
    challengeHash,
    purpose,
    grant,
    grantHash,
    accountId,
    userHandle,
    displayName,
    requestId,
    createdAt,
  ];
}

class AuthChallengeRowInclude extends _i1.IncludeObject {
  AuthChallengeRowInclude._();

  @override
  Map<String, _i1.Include?> get includes => {};

  @override
  _i1.Table<int?> get table => AuthChallengeRow.t;
}

class AuthChallengeRowIncludeList extends _i1.IncludeList {
  AuthChallengeRowIncludeList._({
    _i1.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(AuthChallengeRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => AuthChallengeRow.t;
}

class AuthChallengeRowRepository {
  const AuthChallengeRowRepository._();

  /// Returns a list of [AuthChallengeRow]s matching the given query parameters.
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
  Future<List<AuthChallengeRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [AuthChallengeRow] matching the given query parameters.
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
  Future<AuthChallengeRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [AuthChallengeRow] by its [id] or null if no such row exists.
  Future<AuthChallengeRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<AuthChallengeRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [AuthChallengeRow]s in the list and returns the inserted rows.
  ///
  /// The returned [AuthChallengeRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<AuthChallengeRow>> insert(
    _i1.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<AuthChallengeRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [AuthChallengeRow] and returns the inserted row.
  ///
  /// The returned [AuthChallengeRow] will have its `id` field set.
  Future<AuthChallengeRow> insertRow(
    _i1.DatabaseSession session,
    AuthChallengeRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<AuthChallengeRow>(
      row,
      transaction: transaction,
    );
  }

  /// Updates all [AuthChallengeRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<AuthChallengeRow>> update(
    _i1.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    _i1.ColumnSelections<AuthChallengeRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<AuthChallengeRow>(
      rows,
      columns: columns?.call(AuthChallengeRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AuthChallengeRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<AuthChallengeRow> updateRow(
    _i1.DatabaseSession session,
    AuthChallengeRow row, {
    _i1.ColumnSelections<AuthChallengeRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<AuthChallengeRow>(
      row,
      columns: columns?.call(AuthChallengeRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AuthChallengeRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<AuthChallengeRow?> updateById(
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<AuthChallengeRowUpdateTable>
    columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<AuthChallengeRow>(
      id,
      columnValues: columnValues(AuthChallengeRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [AuthChallengeRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<AuthChallengeRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<AuthChallengeRowUpdateTable>
    columnValues,
    required _i1.WhereExpressionBuilder<AuthChallengeRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AuthChallengeRowTable>? orderBy,
    _i1.OrderByListBuilder<AuthChallengeRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<AuthChallengeRow>(
      columnValues: columnValues(AuthChallengeRow.t.updateTable),
      where: where(AuthChallengeRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthChallengeRow.t),
      orderByList: orderByList?.call(AuthChallengeRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [AuthChallengeRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<AuthChallengeRow>> delete(
    _i1.DatabaseSession session,
    List<AuthChallengeRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<AuthChallengeRow>(rows, transaction: transaction);
  }

  /// Deletes a single [AuthChallengeRow].
  Future<AuthChallengeRow> deleteRow(
    _i1.DatabaseSession session,
    AuthChallengeRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<AuthChallengeRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<AuthChallengeRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<AuthChallengeRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<AuthChallengeRow>(
      where: where(AuthChallengeRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AuthChallengeRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<AuthChallengeRow>(
      where: where?.call(AuthChallengeRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [AuthChallengeRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<AuthChallengeRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<AuthChallengeRow>(
      where: where(AuthChallengeRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
