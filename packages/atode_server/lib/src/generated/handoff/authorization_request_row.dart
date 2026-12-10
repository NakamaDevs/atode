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

/// One sign-in of a native client through the browser (GH-53): from the
/// authorize request to the exchange of the one-time code. Only SHA-256
/// hashes of the cookie key, the form value, and the code are stored.
abstract class AuthorizationRequestRow
    implements _i1.TableRow<_i1.UuidValue?>, _i1.ProtocolSerialization {
  AuthorizationRequestRow._({
    this.id,
    required this.cookieHash,
    required this.clientKind,
    required this.redirectUri,
    required this.state,
    required this.codeChallenge,
    required this.label,
    this.installationId,
    this.accountId,
    this.method,
    this.formHash,
    this.codeHash,
    this.codeIssuedAt,
    this.closedAt,
    this.issuedClientId,
    this.addressHash,
    required this.createdAt,
  });

  factory AuthorizationRequestRow({
    _i1.UuidValue? id,
    required String cookieHash,
    required String clientKind,
    required String redirectUri,
    required String state,
    required String codeChallenge,
    required String label,
    String? installationId,
    _i1.UuidValue? accountId,
    String? method,
    String? formHash,
    String? codeHash,
    DateTime? codeIssuedAt,
    DateTime? closedAt,
    _i1.UuidValue? issuedClientId,
    String? addressHash,
    required DateTime createdAt,
  }) = _AuthorizationRequestRowImpl;

  factory AuthorizationRequestRow.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return AuthorizationRequestRow(
      id: jsonSerialization['id'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      cookieHash: jsonSerialization['cookieHash'] as String,
      clientKind: jsonSerialization['clientKind'] as String,
      redirectUri: jsonSerialization['redirectUri'] as String,
      state: jsonSerialization['state'] as String,
      codeChallenge: jsonSerialization['codeChallenge'] as String,
      label: jsonSerialization['label'] as String,
      installationId: jsonSerialization['installationId'] as String?,
      accountId: jsonSerialization['accountId'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['accountId']),
      method: jsonSerialization['method'] as String?,
      formHash: jsonSerialization['formHash'] as String?,
      codeHash: jsonSerialization['codeHash'] as String?,
      codeIssuedAt: jsonSerialization['codeIssuedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(
              jsonSerialization['codeIssuedAt'],
            ),
      closedAt: jsonSerialization['closedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['closedAt']),
      issuedClientId: jsonSerialization['issuedClientId'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(
              jsonSerialization['issuedClientId'],
            ),
      addressHash: jsonSerialization['addressHash'] as String?,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = AuthorizationRequestRowTable();

  static const db = AuthorizationRequestRowRepository._();

  @override
  _i1.UuidValue? id;

  /// The hex SHA-256 of the value of the flow cookie.
  String cookieHash;

  /// The `client_id`, such as `atode-cli`.
  String clientKind;

  String redirectUri;

  String state;

  /// The PKCE challenge, S256.
  String codeChallenge;

  String label;

  String? installationId;

  /// The account that signed in. Null until then.
  _i1.UuidValue? accountId;

  /// How the account signed in: `passkey` or `github`.
  String? method;

  /// The hash of the value in the consent form, after a GitHub sign-in.
  String? formHash;

  /// The hash of the one-time code, after Allow.
  String? codeHash;

  DateTime? codeIssuedAt;

  /// When the code was exchanged, or the request ended.
  DateTime? closedAt;

  /// The client that the exchange made.
  _i1.UuidValue? issuedClientId;

  /// The hex SHA-256 of the client address, for the limit of pending
  /// requests of one address.
  String? addressHash;

  DateTime createdAt;

  @override
  _i1.Table<_i1.UuidValue?> get table => t;

  /// Returns a shallow copy of this [AuthorizationRequestRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  AuthorizationRequestRow copyWith({
    _i1.UuidValue? id,
    String? cookieHash,
    String? clientKind,
    String? redirectUri,
    String? state,
    String? codeChallenge,
    String? label,
    String? installationId,
    _i1.UuidValue? accountId,
    String? method,
    String? formHash,
    String? codeHash,
    DateTime? codeIssuedAt,
    DateTime? closedAt,
    _i1.UuidValue? issuedClientId,
    String? addressHash,
    DateTime? createdAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AuthorizationRequestRow',
      if (id != null) 'id': id?.toJson(),
      'cookieHash': cookieHash,
      'clientKind': clientKind,
      'redirectUri': redirectUri,
      'state': state,
      'codeChallenge': codeChallenge,
      'label': label,
      if (installationId != null) 'installationId': installationId,
      if (accountId != null) 'accountId': accountId?.toJson(),
      if (method != null) 'method': method,
      if (formHash != null) 'formHash': formHash,
      if (codeHash != null) 'codeHash': codeHash,
      if (codeIssuedAt != null) 'codeIssuedAt': codeIssuedAt?.toJson(),
      if (closedAt != null) 'closedAt': closedAt?.toJson(),
      if (issuedClientId != null) 'issuedClientId': issuedClientId?.toJson(),
      if (addressHash != null) 'addressHash': addressHash,
      'createdAt': createdAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static AuthorizationRequestRowInclude include() {
    return AuthorizationRequestRowInclude._();
  }

  static AuthorizationRequestRowIncludeList includeList({
    _i1.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    AuthorizationRequestRowInclude? include,
  }) {
    return AuthorizationRequestRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _AuthorizationRequestRowImpl extends AuthorizationRequestRow {
  _AuthorizationRequestRowImpl({
    _i1.UuidValue? id,
    required String cookieHash,
    required String clientKind,
    required String redirectUri,
    required String state,
    required String codeChallenge,
    required String label,
    String? installationId,
    _i1.UuidValue? accountId,
    String? method,
    String? formHash,
    String? codeHash,
    DateTime? codeIssuedAt,
    DateTime? closedAt,
    _i1.UuidValue? issuedClientId,
    String? addressHash,
    required DateTime createdAt,
  }) : super._(
         id: id,
         cookieHash: cookieHash,
         clientKind: clientKind,
         redirectUri: redirectUri,
         state: state,
         codeChallenge: codeChallenge,
         label: label,
         installationId: installationId,
         accountId: accountId,
         method: method,
         formHash: formHash,
         codeHash: codeHash,
         codeIssuedAt: codeIssuedAt,
         closedAt: closedAt,
         issuedClientId: issuedClientId,
         addressHash: addressHash,
         createdAt: createdAt,
       );

  /// Returns a shallow copy of this [AuthorizationRequestRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  AuthorizationRequestRow copyWith({
    Object? id = _Undefined,
    String? cookieHash,
    String? clientKind,
    String? redirectUri,
    String? state,
    String? codeChallenge,
    String? label,
    Object? installationId = _Undefined,
    Object? accountId = _Undefined,
    Object? method = _Undefined,
    Object? formHash = _Undefined,
    Object? codeHash = _Undefined,
    Object? codeIssuedAt = _Undefined,
    Object? closedAt = _Undefined,
    Object? issuedClientId = _Undefined,
    Object? addressHash = _Undefined,
    DateTime? createdAt,
  }) {
    return AuthorizationRequestRow(
      id: id is _i1.UuidValue? ? id : this.id,
      cookieHash: cookieHash ?? this.cookieHash,
      clientKind: clientKind ?? this.clientKind,
      redirectUri: redirectUri ?? this.redirectUri,
      state: state ?? this.state,
      codeChallenge: codeChallenge ?? this.codeChallenge,
      label: label ?? this.label,
      installationId: installationId is String?
          ? installationId
          : this.installationId,
      accountId: accountId is _i1.UuidValue? ? accountId : this.accountId,
      method: method is String? ? method : this.method,
      formHash: formHash is String? ? formHash : this.formHash,
      codeHash: codeHash is String? ? codeHash : this.codeHash,
      codeIssuedAt: codeIssuedAt is DateTime?
          ? codeIssuedAt
          : this.codeIssuedAt,
      closedAt: closedAt is DateTime? ? closedAt : this.closedAt,
      issuedClientId: issuedClientId is _i1.UuidValue?
          ? issuedClientId
          : this.issuedClientId,
      addressHash: addressHash is String? ? addressHash : this.addressHash,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class AuthorizationRequestRowUpdateTable
    extends _i1.UpdateTable<AuthorizationRequestRowTable> {
  AuthorizationRequestRowUpdateTable(super.table);

  _i1.ColumnValue<String, String> cookieHash(String value) =>
      _i1.ColumnValue(table.cookieHash, value);

  _i1.ColumnValue<String, String> clientKind(String value) =>
      _i1.ColumnValue(table.clientKind, value);

  _i1.ColumnValue<String, String> redirectUri(String value) =>
      _i1.ColumnValue(table.redirectUri, value);

  _i1.ColumnValue<String, String> state(String value) =>
      _i1.ColumnValue(table.state, value);

  _i1.ColumnValue<String, String> codeChallenge(String value) =>
      _i1.ColumnValue(table.codeChallenge, value);

  _i1.ColumnValue<String, String> label(String value) =>
      _i1.ColumnValue(table.label, value);

  _i1.ColumnValue<String, String> installationId(String? value) =>
      _i1.ColumnValue(table.installationId, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue? value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<String, String> method(String? value) =>
      _i1.ColumnValue(table.method, value);

  _i1.ColumnValue<String, String> formHash(String? value) =>
      _i1.ColumnValue(table.formHash, value);

  _i1.ColumnValue<String, String> codeHash(String? value) =>
      _i1.ColumnValue(table.codeHash, value);

  _i1.ColumnValue<DateTime, DateTime> codeIssuedAt(DateTime? value) =>
      _i1.ColumnValue(table.codeIssuedAt, value);

  _i1.ColumnValue<DateTime, DateTime> closedAt(DateTime? value) =>
      _i1.ColumnValue(table.closedAt, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> issuedClientId(
    _i1.UuidValue? value,
  ) => _i1.ColumnValue(table.issuedClientId, value);

  _i1.ColumnValue<String, String> addressHash(String? value) =>
      _i1.ColumnValue(table.addressHash, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);
}

class AuthorizationRequestRowTable extends _i1.Table<_i1.UuidValue?> {
  AuthorizationRequestRowTable({super.tableRelation})
    : super(tableName: 'authorization_request') {
    updateTable = AuthorizationRequestRowUpdateTable(this);
    cookieHash = _i1.ColumnString('cookieHash', this);
    clientKind = _i1.ColumnString('clientKind', this);
    redirectUri = _i1.ColumnString('redirectUri', this);
    state = _i1.ColumnString('state', this);
    codeChallenge = _i1.ColumnString('codeChallenge', this);
    label = _i1.ColumnString('label', this);
    installationId = _i1.ColumnString('installationId', this);
    accountId = _i1.ColumnUuid('accountId', this);
    method = _i1.ColumnString('method', this);
    formHash = _i1.ColumnString('formHash', this);
    codeHash = _i1.ColumnString('codeHash', this);
    codeIssuedAt = _i1.ColumnDateTime('codeIssuedAt', this);
    closedAt = _i1.ColumnDateTime('closedAt', this);
    issuedClientId = _i1.ColumnUuid('issuedClientId', this);
    addressHash = _i1.ColumnString('addressHash', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
  }

  late final AuthorizationRequestRowUpdateTable updateTable;

  /// The hex SHA-256 of the value of the flow cookie.
  late final _i1.ColumnString cookieHash;

  /// The `client_id`, such as `atode-cli`.
  late final _i1.ColumnString clientKind;

  late final _i1.ColumnString redirectUri;

  late final _i1.ColumnString state;

  /// The PKCE challenge, S256.
  late final _i1.ColumnString codeChallenge;

  late final _i1.ColumnString label;

  late final _i1.ColumnString installationId;

  /// The account that signed in. Null until then.
  late final _i1.ColumnUuid accountId;

  /// How the account signed in: `passkey` or `github`.
  late final _i1.ColumnString method;

  /// The hash of the value in the consent form, after a GitHub sign-in.
  late final _i1.ColumnString formHash;

  /// The hash of the one-time code, after Allow.
  late final _i1.ColumnString codeHash;

  late final _i1.ColumnDateTime codeIssuedAt;

  /// When the code was exchanged, or the request ended.
  late final _i1.ColumnDateTime closedAt;

  /// The client that the exchange made.
  late final _i1.ColumnUuid issuedClientId;

  /// The hex SHA-256 of the client address, for the limit of pending
  /// requests of one address.
  late final _i1.ColumnString addressHash;

  late final _i1.ColumnDateTime createdAt;

  @override
  List<_i1.Column> get columns => [
    id,
    cookieHash,
    clientKind,
    redirectUri,
    state,
    codeChallenge,
    label,
    installationId,
    accountId,
    method,
    formHash,
    codeHash,
    codeIssuedAt,
    closedAt,
    issuedClientId,
    addressHash,
    createdAt,
  ];
}

class AuthorizationRequestRowInclude extends _i1.IncludeObject {
  AuthorizationRequestRowInclude._();

  @override
  Map<String, _i1.Include?> get includes => {};

  @override
  _i1.Table<_i1.UuidValue?> get table => AuthorizationRequestRow.t;
}

class AuthorizationRequestRowIncludeList extends _i1.IncludeList {
  AuthorizationRequestRowIncludeList._({
    _i1.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(AuthorizationRequestRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<_i1.UuidValue?> get table => AuthorizationRequestRow.t;
}

class AuthorizationRequestRowRepository {
  const AuthorizationRequestRowRepository._();

  /// Returns a list of [AuthorizationRequestRow]s matching the given query parameters.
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
  Future<List<AuthorizationRequestRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [AuthorizationRequestRow] matching the given query parameters.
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
  Future<AuthorizationRequestRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [AuthorizationRequestRow] by its [id] or null if no such row exists.
  Future<AuthorizationRequestRow?> findById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<AuthorizationRequestRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [AuthorizationRequestRow]s in the list and returns the inserted rows.
  ///
  /// The returned [AuthorizationRequestRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<AuthorizationRequestRow>> insert(
    _i1.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<AuthorizationRequestRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [AuthorizationRequestRow] and returns the inserted row.
  ///
  /// The returned [AuthorizationRequestRow] will have its `id` field set.
  Future<AuthorizationRequestRow> insertRow(
    _i1.DatabaseSession session,
    AuthorizationRequestRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<AuthorizationRequestRow>(
      row,
      transaction: transaction,
    );
  }

  /// Updates all [AuthorizationRequestRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<AuthorizationRequestRow>> update(
    _i1.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    _i1.ColumnSelections<AuthorizationRequestRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<AuthorizationRequestRow>(
      rows,
      columns: columns?.call(AuthorizationRequestRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AuthorizationRequestRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<AuthorizationRequestRow> updateRow(
    _i1.DatabaseSession session,
    AuthorizationRequestRow row, {
    _i1.ColumnSelections<AuthorizationRequestRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<AuthorizationRequestRow>(
      row,
      columns: columns?.call(AuthorizationRequestRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AuthorizationRequestRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<AuthorizationRequestRow?> updateById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    required _i1.ColumnValueListBuilder<AuthorizationRequestRowUpdateTable>
    columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<AuthorizationRequestRow>(
      id,
      columnValues: columnValues(AuthorizationRequestRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [AuthorizationRequestRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<AuthorizationRequestRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<AuthorizationRequestRowUpdateTable>
    columnValues,
    required _i1.WhereExpressionBuilder<AuthorizationRequestRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _i1.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<AuthorizationRequestRow>(
      columnValues: columnValues(AuthorizationRequestRow.t.updateTable),
      where: where(AuthorizationRequestRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [AuthorizationRequestRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<AuthorizationRequestRow>> delete(
    _i1.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<AuthorizationRequestRow>(
      rows,
      transaction: transaction,
    );
  }

  /// Deletes a single [AuthorizationRequestRow].
  Future<AuthorizationRequestRow> deleteRow(
    _i1.DatabaseSession session,
    AuthorizationRequestRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<AuthorizationRequestRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<AuthorizationRequestRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<AuthorizationRequestRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<AuthorizationRequestRow>(
      where: where(AuthorizationRequestRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [AuthorizationRequestRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<AuthorizationRequestRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<AuthorizationRequestRow>(
      where: where(AuthorizationRequestRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
