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

/// An Atode account: one GitHub user (M8).
/// The migrated placeholder account has no GitHub user until the server
/// claims it for the owner at start.
abstract class AccountRow
    implements _i1.TableRow<_i1.UuidValue?>, _i1.ProtocolSerialization {
  AccountRow._({
    this.id,
    this.githubUserId,
    this.githubLogin,
    required this.createdAt,
    this.maxLinks,
    this.userHandle,
    this.displayName,
    this.email,
    this.emailVerifiedAt,
  });

  factory AccountRow({
    _i1.UuidValue? id,
    int? githubUserId,
    String? githubLogin,
    required DateTime createdAt,
    int? maxLinks,
    String? userHandle,
    String? displayName,
    String? email,
    DateTime? emailVerifiedAt,
  }) = _AccountRowImpl;

  factory AccountRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return AccountRow(
      id: jsonSerialization['id'] == null
          ? null
          : _i1.UuidValueJsonExtension.fromJson(jsonSerialization['id']),
      githubUserId: jsonSerialization['githubUserId'] as int?,
      githubLogin: jsonSerialization['githubLogin'] as String?,
      createdAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['createdAt'],
      ),
      maxLinks: jsonSerialization['maxLinks'] as int?,
      userHandle: jsonSerialization['userHandle'] as String?,
      displayName: jsonSerialization['displayName'] as String?,
      email: jsonSerialization['email'] as String?,
      emailVerifiedAt: jsonSerialization['emailVerifiedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(
              jsonSerialization['emailVerifiedAt'],
            ),
    );
  }

  static final t = AccountRowTable();

  static const db = AccountRowRepository._();

  @override
  _i1.UuidValue? id;

  /// The numeric GitHub user id. It never changes, so sign-in and the
  /// allowlist match on it.
  int? githubUserId;

  /// The GitHub login, only to show. Updated at each sign-in.
  String? githubLogin;

  DateTime createdAt;

  /// The most live links of this account. Null means the server setting
  /// `ATODE_MAX_LINKS_PER_ACCOUNT` (GH-40).
  int? maxLinks;

  /// The WebAuthn user handle (GH-53): 32 random bytes as base64url. It is
  /// not the account id and holds no personal data. Null until the account
  /// gets its first passkey.
  String? userHandle;

  /// The name that the person typed at sign-up with a passkey (GH-53). It
  /// is a label, not an identifier.
  String? displayName;

  /// The verified email address for recovery (GH-55), in lower case. Null
  /// until the person opens the link of the address check.
  String? email;

  DateTime? emailVerifiedAt;

  @override
  _i1.Table<_i1.UuidValue?> get table => t;

  /// Returns a shallow copy of this [AccountRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  AccountRow copyWith({
    _i1.UuidValue? id,
    int? githubUserId,
    String? githubLogin,
    DateTime? createdAt,
    int? maxLinks,
    String? userHandle,
    String? displayName,
    String? email,
    DateTime? emailVerifiedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'AccountRow',
      if (id != null) 'id': id?.toJson(),
      if (githubUserId != null) 'githubUserId': githubUserId,
      if (githubLogin != null) 'githubLogin': githubLogin,
      'createdAt': createdAt.toJson(),
      if (maxLinks != null) 'maxLinks': maxLinks,
      if (userHandle != null) 'userHandle': userHandle,
      if (displayName != null) 'displayName': displayName,
      if (email != null) 'email': email,
      if (emailVerifiedAt != null) 'emailVerifiedAt': emailVerifiedAt?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static AccountRowInclude include() {
    return AccountRowInclude._();
  }

  static AccountRowIncludeList includeList({
    _i1.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AccountRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AccountRowTable>? orderByList,
    AccountRowInclude? include,
  }) {
    return AccountRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AccountRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(AccountRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _AccountRowImpl extends AccountRow {
  _AccountRowImpl({
    _i1.UuidValue? id,
    int? githubUserId,
    String? githubLogin,
    required DateTime createdAt,
    int? maxLinks,
    String? userHandle,
    String? displayName,
    String? email,
    DateTime? emailVerifiedAt,
  }) : super._(
         id: id,
         githubUserId: githubUserId,
         githubLogin: githubLogin,
         createdAt: createdAt,
         maxLinks: maxLinks,
         userHandle: userHandle,
         displayName: displayName,
         email: email,
         emailVerifiedAt: emailVerifiedAt,
       );

  /// Returns a shallow copy of this [AccountRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  AccountRow copyWith({
    Object? id = _Undefined,
    Object? githubUserId = _Undefined,
    Object? githubLogin = _Undefined,
    DateTime? createdAt,
    Object? maxLinks = _Undefined,
    Object? userHandle = _Undefined,
    Object? displayName = _Undefined,
    Object? email = _Undefined,
    Object? emailVerifiedAt = _Undefined,
  }) {
    return AccountRow(
      id: id is _i1.UuidValue? ? id : this.id,
      githubUserId: githubUserId is int? ? githubUserId : this.githubUserId,
      githubLogin: githubLogin is String? ? githubLogin : this.githubLogin,
      createdAt: createdAt ?? this.createdAt,
      maxLinks: maxLinks is int? ? maxLinks : this.maxLinks,
      userHandle: userHandle is String? ? userHandle : this.userHandle,
      displayName: displayName is String? ? displayName : this.displayName,
      email: email is String? ? email : this.email,
      emailVerifiedAt: emailVerifiedAt is DateTime?
          ? emailVerifiedAt
          : this.emailVerifiedAt,
    );
  }
}

class AccountRowUpdateTable extends _i1.UpdateTable<AccountRowTable> {
  AccountRowUpdateTable(super.table);

  _i1.ColumnValue<int, int> githubUserId(int? value) =>
      _i1.ColumnValue(table.githubUserId, value);

  _i1.ColumnValue<String, String> githubLogin(String? value) =>
      _i1.ColumnValue(table.githubLogin, value);

  _i1.ColumnValue<DateTime, DateTime> createdAt(DateTime value) =>
      _i1.ColumnValue(table.createdAt, value);

  _i1.ColumnValue<int, int> maxLinks(int? value) =>
      _i1.ColumnValue(table.maxLinks, value);

  _i1.ColumnValue<String, String> userHandle(String? value) =>
      _i1.ColumnValue(table.userHandle, value);

  _i1.ColumnValue<String, String> displayName(String? value) =>
      _i1.ColumnValue(table.displayName, value);

  _i1.ColumnValue<String, String> email(String? value) =>
      _i1.ColumnValue(table.email, value);

  _i1.ColumnValue<DateTime, DateTime> emailVerifiedAt(DateTime? value) =>
      _i1.ColumnValue(table.emailVerifiedAt, value);
}

class AccountRowTable extends _i1.Table<_i1.UuidValue?> {
  AccountRowTable({super.tableRelation}) : super(tableName: 'account') {
    updateTable = AccountRowUpdateTable(this);
    githubUserId = _i1.ColumnInt('githubUserId', this);
    githubLogin = _i1.ColumnString('githubLogin', this);
    createdAt = _i1.ColumnDateTime('createdAt', this);
    maxLinks = _i1.ColumnInt('maxLinks', this);
    userHandle = _i1.ColumnString('userHandle', this);
    displayName = _i1.ColumnString('displayName', this);
    email = _i1.ColumnString('email', this);
    emailVerifiedAt = _i1.ColumnDateTime('emailVerifiedAt', this);
  }

  late final AccountRowUpdateTable updateTable;

  /// The numeric GitHub user id. It never changes, so sign-in and the
  /// allowlist match on it.
  late final _i1.ColumnInt githubUserId;

  /// The GitHub login, only to show. Updated at each sign-in.
  late final _i1.ColumnString githubLogin;

  late final _i1.ColumnDateTime createdAt;

  /// The most live links of this account. Null means the server setting
  /// `ATODE_MAX_LINKS_PER_ACCOUNT` (GH-40).
  late final _i1.ColumnInt maxLinks;

  /// The WebAuthn user handle (GH-53): 32 random bytes as base64url. It is
  /// not the account id and holds no personal data. Null until the account
  /// gets its first passkey.
  late final _i1.ColumnString userHandle;

  /// The name that the person typed at sign-up with a passkey (GH-53). It
  /// is a label, not an identifier.
  late final _i1.ColumnString displayName;

  /// The verified email address for recovery (GH-55), in lower case. Null
  /// until the person opens the link of the address check.
  late final _i1.ColumnString email;

  late final _i1.ColumnDateTime emailVerifiedAt;

  @override
  List<_i1.Column> get columns => [
    id,
    githubUserId,
    githubLogin,
    createdAt,
    maxLinks,
    userHandle,
    displayName,
    email,
    emailVerifiedAt,
  ];
}

class AccountRowInclude extends _i1.IncludeObject {
  AccountRowInclude._();

  @override
  Map<String, _i1.Include?> get includes => {};

  @override
  _i1.Table<_i1.UuidValue?> get table => AccountRow.t;
}

class AccountRowIncludeList extends _i1.IncludeList {
  AccountRowIncludeList._({
    _i1.WhereExpressionBuilder<AccountRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(AccountRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<_i1.UuidValue?> get table => AccountRow.t;
}

class AccountRowRepository {
  const AccountRowRepository._();

  /// Returns a list of [AccountRow]s matching the given query parameters.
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
  Future<List<AccountRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AccountRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AccountRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<AccountRow>(
      where: where?.call(AccountRow.t),
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [AccountRow] matching the given query parameters.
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
  Future<AccountRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AccountRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<AccountRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<AccountRowTable>? orderByList,
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<AccountRow>(
      where: where?.call(AccountRow.t),
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [AccountRow] by its [id] or null if no such row exists.
  Future<AccountRow?> findById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    _i1.Transaction? transaction,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<AccountRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [AccountRow]s in the list and returns the inserted rows.
  ///
  /// The returned [AccountRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<AccountRow>> insert(
    _i1.DatabaseSession session,
    List<AccountRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<AccountRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [AccountRow] and returns the inserted row.
  ///
  /// The returned [AccountRow] will have its `id` field set.
  Future<AccountRow> insertRow(
    _i1.DatabaseSession session,
    AccountRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<AccountRow>(row, transaction: transaction);
  }

  /// Updates all [AccountRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<AccountRow>> update(
    _i1.DatabaseSession session,
    List<AccountRow> rows, {
    _i1.ColumnSelections<AccountRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<AccountRow>(
      rows,
      columns: columns?.call(AccountRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AccountRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<AccountRow> updateRow(
    _i1.DatabaseSession session,
    AccountRow row, {
    _i1.ColumnSelections<AccountRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<AccountRow>(
      row,
      columns: columns?.call(AccountRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [AccountRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<AccountRow?> updateById(
    _i1.DatabaseSession session,
    _i1.UuidValue id, {
    required _i1.ColumnValueListBuilder<AccountRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<AccountRow>(
      id,
      columnValues: columnValues(AccountRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [AccountRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<AccountRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<AccountRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<AccountRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<AccountRowTable>? orderBy,
    _i1.OrderByListBuilder<AccountRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<AccountRow>(
      columnValues: columnValues(AccountRow.t.updateTable),
      where: where(AccountRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(AccountRow.t),
      orderByList: orderByList?.call(AccountRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [AccountRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<AccountRow>> delete(
    _i1.DatabaseSession session,
    List<AccountRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<AccountRow>(rows, transaction: transaction);
  }

  /// Deletes a single [AccountRow].
  Future<AccountRow> deleteRow(
    _i1.DatabaseSession session,
    AccountRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<AccountRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<AccountRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<AccountRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<AccountRow>(
      where: where(AccountRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<AccountRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<AccountRow>(
      where: where?.call(AccountRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [AccountRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<AccountRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<AccountRow>(
      where: where(AccountRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
