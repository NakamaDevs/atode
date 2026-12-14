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

import 'package:serverpod/serverpod.dart' as _is;

/// One sign-in of a native client through the browser (GH-53): from the
/// authorize request to the exchange of the one-time code. Only SHA-256
/// hashes of the cookie key, the form value, and the code are stored.
abstract class AuthorizationRequestRow
    implements _is.TableRow<_is.UuidValue?>, _is.ProtocolSerialization {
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
    _is.UuidValue? id,
    required String cookieHash,
    required String clientKind,
    required String redirectUri,
    required String state,
    required String codeChallenge,
    required String label,
    String? installationId,
    _is.UuidValue? accountId,
    String? method,
    String? formHash,
    String? codeHash,
    DateTime? codeIssuedAt,
    DateTime? closedAt,
    _is.UuidValue? issuedClientId,
    String? addressHash,
    required DateTime createdAt,
  }) = _AuthorizationRequestRowImpl;

  factory AuthorizationRequestRow.fromJson(
    Map<String, dynamic> jsonSerialization,
  ) {
    return AuthorizationRequestRow(
      id: jsonSerialization['id'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      cookieHash: jsonSerialization['cookieHash'] as String,
      clientKind: jsonSerialization['clientKind'] as String,
      redirectUri: jsonSerialization['redirectUri'] as String,
      state: jsonSerialization['state'] as String,
      codeChallenge: jsonSerialization['codeChallenge'] as String,
      label: jsonSerialization['label'] as String,
      installationId: jsonSerialization['installationId'] as String?,
      accountId: jsonSerialization['accountId'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(jsonSerialization['accountId']),
      method: jsonSerialization['method'] as String?,
      formHash: jsonSerialization['formHash'] as String?,
      codeHash: jsonSerialization['codeHash'] as String?,
      codeIssuedAt: jsonSerialization['codeIssuedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(
              jsonSerialization['codeIssuedAt'],
            ),
      closedAt: jsonSerialization['closedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['closedAt']),
      issuedClientId: jsonSerialization['issuedClientId'] == null
          ? null
          : _is.UuidValueJsonExtension.fromJson(
              jsonSerialization['issuedClientId'],
            ),
      addressHash: jsonSerialization['addressHash'] as String?,
      createdAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
    );
  }

  static final t = AuthorizationRequestRowTable();

  static const db = AuthorizationRequestRowRepository._();

  @override
  _is.UuidValue? id;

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
  _is.UuidValue? accountId;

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
  _is.UuidValue? issuedClientId;

  /// The hex SHA-256 of the client address, for the limit of pending
  /// requests of one address.
  String? addressHash;

  DateTime createdAt;

  @override
  _is.Table<_is.UuidValue?> get table => t;

  /// Returns a shallow copy of this [AuthorizationRequestRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  AuthorizationRequestRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    String? cookieHash,
    String? clientKind,
    String? redirectUri,
    String? state,
    String? codeChallenge,
    String? label,
    String? installationId,
    _is.UuidValue? accountId = const _is.$UndefinedUuidValue(),
    String? method,
    String? formHash,
    String? codeHash,
    DateTime? codeIssuedAt = const _is.$UndefinedDateTime(),
    DateTime? closedAt = const _is.$UndefinedDateTime(),
    _is.UuidValue? issuedClientId = const _is.$UndefinedUuidValue(),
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
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    AuthorizationRequestRowInclude? include,
  }) {
    return AuthorizationRequestRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _AuthorizationRequestRowImpl extends AuthorizationRequestRow {
  _AuthorizationRequestRowImpl({
    _is.UuidValue? id,
    required String cookieHash,
    required String clientKind,
    required String redirectUri,
    required String state,
    required String codeChallenge,
    required String label,
    String? installationId,
    _is.UuidValue? accountId,
    String? method,
    String? formHash,
    String? codeHash,
    DateTime? codeIssuedAt,
    DateTime? closedAt,
    _is.UuidValue? issuedClientId,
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
  @_is.useResult
  @override
  AuthorizationRequestRow copyWith({
    _is.UuidValue? id = const _is.$UndefinedUuidValue(),
    String? cookieHash,
    String? clientKind,
    String? redirectUri,
    String? state,
    String? codeChallenge,
    String? label,
    Object? installationId = _Undefined,
    _is.UuidValue? accountId = const _is.$UndefinedUuidValue(),
    Object? method = _Undefined,
    Object? formHash = _Undefined,
    Object? codeHash = _Undefined,
    DateTime? codeIssuedAt = const _is.$UndefinedDateTime(),
    DateTime? closedAt = const _is.$UndefinedDateTime(),
    _is.UuidValue? issuedClientId = const _is.$UndefinedUuidValue(),
    Object? addressHash = _Undefined,
    DateTime? createdAt,
  }) {
    return AuthorizationRequestRow(
      id: id is _is.UndefinedSentinel ? this.id : id,
      cookieHash: cookieHash ?? this.cookieHash,
      clientKind: clientKind ?? this.clientKind,
      redirectUri: redirectUri ?? this.redirectUri,
      state: state ?? this.state,
      codeChallenge: codeChallenge ?? this.codeChallenge,
      label: label ?? this.label,
      installationId: installationId is String?
          ? installationId
          : this.installationId,
      accountId: accountId is _is.UndefinedSentinel
          ? this.accountId
          : accountId,
      method: method is String? ? method : this.method,
      formHash: formHash is String? ? formHash : this.formHash,
      codeHash: codeHash is String? ? codeHash : this.codeHash,
      codeIssuedAt: codeIssuedAt is _is.UndefinedSentinel
          ? this.codeIssuedAt
          : codeIssuedAt,
      closedAt: closedAt is _is.UndefinedSentinel ? this.closedAt : closedAt,
      issuedClientId: issuedClientId is _is.UndefinedSentinel
          ? this.issuedClientId
          : issuedClientId,
      addressHash: addressHash is String? ? addressHash : this.addressHash,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class AuthorizationRequestRowUpdateTable
    extends _is.UpdateTable<AuthorizationRequestRowTable> {
  AuthorizationRequestRowUpdateTable(super.table);

  _is.ColumnValue<String, String> cookieHash(String value) =>
      _is.ColumnValue(table.cookieHash, value);

  _is.ColumnValue<String, String> clientKind(String value) =>
      _is.ColumnValue(table.clientKind, value);

  _is.ColumnValue<String, String> redirectUri(String value) =>
      _is.ColumnValue(table.redirectUri, value);

  _is.ColumnValue<String, String> state(String value) =>
      _is.ColumnValue(table.state, value);

  _is.ColumnValue<String, String> codeChallenge(String value) =>
      _is.ColumnValue(table.codeChallenge, value);

  _is.ColumnValue<String, String> label(String value) =>
      _is.ColumnValue(table.label, value);

  _is.ColumnValue<String, String> installationId(String? value) =>
      _is.ColumnValue(table.installationId, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue? value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<String, String> method(String? value) =>
      _is.ColumnValue(table.method, value);

  _is.ColumnValue<String, String> formHash(String? value) =>
      _is.ColumnValue(table.formHash, value);

  _is.ColumnValue<String, String> codeHash(String? value) =>
      _is.ColumnValue(table.codeHash, value);

  _is.ColumnValue<DateTime, DateTime> codeIssuedAt(DateTime? value) =>
      _is.ColumnValue(table.codeIssuedAt, value);

  _is.ColumnValue<DateTime, DateTime> closedAt(DateTime? value) =>
      _is.ColumnValue(table.closedAt, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> issuedClientId(
    _is.UuidValue? value,
  ) => _is.ColumnValue(table.issuedClientId, value);

  _is.ColumnValue<String, String> addressHash(String? value) =>
      _is.ColumnValue(table.addressHash, value);

  _is.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _is.ColumnValue(table.createdAt, value);
}

class AuthorizationRequestRowTable extends _is.Table<_is.UuidValue?> {
  AuthorizationRequestRowTable({super.tableRelation})
    : super(tableName: 'authorization_request') {
    updateTable = AuthorizationRequestRowUpdateTable(this);
    cookieHash = _is.ColumnString('cookieHash', this);
    clientKind = _is.ColumnString('clientKind', this);
    redirectUri = _is.ColumnString('redirectUri', this);
    state = _is.ColumnString('state', this);
    codeChallenge = _is.ColumnString('codeChallenge', this);
    label = _is.ColumnString('label', this);
    installationId = _is.ColumnString('installationId', this);
    accountId = _is.ColumnUuid('accountId', this);
    method = _is.ColumnString('method', this);
    formHash = _is.ColumnString('formHash', this);
    codeHash = _is.ColumnString('codeHash', this);
    codeIssuedAt = _is.ColumnDateTime('codeIssuedAt', this);
    closedAt = _is.ColumnDateTime('closedAt', this);
    issuedClientId = _is.ColumnUuid('issuedClientId', this);
    addressHash = _is.ColumnString('addressHash', this);
    createdAt = _is.ColumnDateTime('createdAt', this);
  }

  late final AuthorizationRequestRowUpdateTable updateTable;

  /// The hex SHA-256 of the value of the flow cookie.
  late final _is.ColumnString cookieHash;

  /// The `client_id`, such as `atode-cli`.
  late final _is.ColumnString clientKind;

  late final _is.ColumnString redirectUri;

  late final _is.ColumnString state;

  /// The PKCE challenge, S256.
  late final _is.ColumnString codeChallenge;

  late final _is.ColumnString label;

  late final _is.ColumnString installationId;

  /// The account that signed in. Null until then.
  late final _is.ColumnUuid accountId;

  /// How the account signed in: `passkey` or `github`.
  late final _is.ColumnString method;

  /// The hash of the value in the consent form, after a GitHub sign-in.
  late final _is.ColumnString formHash;

  /// The hash of the one-time code, after Allow.
  late final _is.ColumnString codeHash;

  late final _is.ColumnDateTime codeIssuedAt;

  /// When the code was exchanged, or the request ended.
  late final _is.ColumnDateTime closedAt;

  /// The client that the exchange made.
  late final _is.ColumnUuid issuedClientId;

  /// The hex SHA-256 of the client address, for the limit of pending
  /// requests of one address.
  late final _is.ColumnString addressHash;

  late final _is.ColumnDateTime createdAt;

  @override
  List<_is.Column> get columns => [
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

class AuthorizationRequestRowInclude extends _is.IncludeObject {
  AuthorizationRequestRowInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<_is.UuidValue?> get table => AuthorizationRequestRow.t;
}

class AuthorizationRequestRowIncludeList extends _is.IncludeList {
  AuthorizationRequestRowIncludeList._({
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(AuthorizationRequestRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<_is.UuidValue?> get table => AuthorizationRequestRow.t;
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [AuthorizationRequestRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `AuthorizationRequestRow.t`.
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
  _ida.Stream<List<AuthorizationRequestRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? offset,
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [AuthorizationRequestRow] by its [id] or null if no such row exists.
  Future<AuthorizationRequestRow?> findById(
    _is.DatabaseSession session,
    _is.UuidValue id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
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
  ///
  /// If [noReturn] is set to `true`, the inserted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthorizationRequestRow>> insert(
    _is.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<AuthorizationRequestRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [AuthorizationRequestRow] and returns the inserted row.
  ///
  /// The returned [AuthorizationRequestRow] will have its `id` field set.
  Future<AuthorizationRequestRow> insertRow(
    _is.DatabaseSession session,
    AuthorizationRequestRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<AuthorizationRequestRow>(
      row,
      transaction: transaction,
    );
  }

  /// Upserts all [AuthorizationRequestRow]s in the list and returns the resulting rows.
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
  /// The returned [AuthorizationRequestRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthorizationRequestRow>> upsert(
    _is.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    required _is.ColumnSelections<AuthorizationRequestRowTable> conflictColumns,
    _is.ColumnSelections<AuthorizationRequestRowTable>? updateColumns,
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<AuthorizationRequestRow>(
      rows,
      conflictColumns: conflictColumns(AuthorizationRequestRow.t),
      updateColumns: updateColumns?.call(AuthorizationRequestRow.t),
      updateWhere: updateWhere?.call(AuthorizationRequestRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [AuthorizationRequestRow] and returns the resulting row.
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
  /// The returned [AuthorizationRequestRow] will have its `id` field set.
  Future<AuthorizationRequestRow?> upsertRow(
    _is.DatabaseSession session,
    AuthorizationRequestRow row, {
    required _is.ColumnSelections<AuthorizationRequestRowTable> conflictColumns,
    _is.ColumnSelections<AuthorizationRequestRowTable>? updateColumns,
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<AuthorizationRequestRow>(
      row,
      conflictColumns: conflictColumns(AuthorizationRequestRow.t),
      updateColumns: updateColumns?.call(AuthorizationRequestRow.t),
      updateWhere: updateWhere?.call(AuthorizationRequestRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [AuthorizationRequestRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthorizationRequestRow>> update(
    _is.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    _is.ColumnSelections<AuthorizationRequestRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<AuthorizationRequestRow>(
      rows,
      columns: columns?.call(AuthorizationRequestRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [AuthorizationRequestRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<AuthorizationRequestRow> updateRow(
    _is.DatabaseSession session,
    AuthorizationRequestRow row, {
    _is.ColumnSelections<AuthorizationRequestRowTable>? columns,
    _is.Transaction? transaction,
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
    _is.DatabaseSession session,
    _is.UuidValue id, {
    required _is.ColumnValueListBuilder<AuthorizationRequestRowUpdateTable>
    columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<AuthorizationRequestRow>(
      id,
      columnValues: columnValues(AuthorizationRequestRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [AuthorizationRequestRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthorizationRequestRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<AuthorizationRequestRowUpdateTable>
    columnValues,
    required _is.WhereExpressionBuilder<AuthorizationRequestRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<AuthorizationRequestRow>(
      columnValues: columnValues(AuthorizationRequestRow.t.updateTable),
      where: where(AuthorizationRequestRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [AuthorizationRequestRow]s in the list and returns the deleted rows.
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
  Future<List<AuthorizationRequestRow>> delete(
    _is.DatabaseSession session,
    List<AuthorizationRequestRow> rows, {
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<AuthorizationRequestRow>(
      rows,
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [AuthorizationRequestRow].
  Future<AuthorizationRequestRow> deleteRow(
    _is.DatabaseSession session,
    AuthorizationRequestRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<AuthorizationRequestRow>(
      row,
      transaction: transaction,
    );
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<AuthorizationRequestRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<AuthorizationRequestRowTable> where,
    _is.OrderByBuilder<AuthorizationRequestRowTable>? orderBy,
    _is.OrderByListBuilder<AuthorizationRequestRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<AuthorizationRequestRow>(
      where: where(AuthorizationRequestRow.t),
      orderBy: orderBy?.call(AuthorizationRequestRow.t),
      orderByList: orderByList?.call(AuthorizationRequestRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<AuthorizationRequestRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<AuthorizationRequestRow>(
      where: where?.call(AuthorizationRequestRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [AuthorizationRequestRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<AuthorizationRequestRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<AuthorizationRequestRow>(
      where: where(AuthorizationRequestRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
