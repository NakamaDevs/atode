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
import '../accounts/client_row.dart' as _i3;

import 'package:atode_server/src/generated/protocol.dart' as _i4;

/// A stored link: one row for each account and duplicate key (normalized
/// url).
/// Every write gives the row a new changeSeq, its place in the feed (M11).
abstract class LinkRow
    implements _i1.TableRow<int?>, _i1.ProtocolSerialization {
  LinkRow._({
    this.id,
    required this.url,
    required this.normalizedUrl,
    required this.title,
    required this.savedAt,
    required this.tags,
    required this.favorite,
    this.readAt,
    this.archivedAt,
    required this.source,
    required this.readChangedAt,
    required this.archivedChangedAt,
    required this.tagsChangedAt,
    required this.favoriteChangedAt,
    this.deletedAt,
    required this.changeSeq,
    required this.accountId,
    this.account,
    required this.clientId,
    this.client,
  });

  factory LinkRow({
    int? id,
    required String url,
    required String normalizedUrl,
    required String title,
    required DateTime savedAt,
    required List<String> tags,
    required bool favorite,
    DateTime? readAt,
    DateTime? archivedAt,
    required String source,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? deletedAt,
    required int changeSeq,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required _i1.UuidValue clientId,
    _i3.ClientRow? client,
  }) = _LinkRowImpl;

  factory LinkRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkRow(
      id: jsonSerialization['id'] as int?,
      url: jsonSerialization['url'] as String,
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      title: jsonSerialization['title'] as String,
      savedAt: _i1.DateTimeJsonExtension.fromJson(jsonSerialization['savedAt']),
      tags: _i4.Protocol().deserialize<List<String>>(jsonSerialization['tags']),
      favorite: _i1.BoolJsonExtension.fromJson(jsonSerialization['favorite']),
      readAt: jsonSerialization['readAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['readAt']),
      archivedAt: jsonSerialization['archivedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['archivedAt']),
      source: jsonSerialization['source'] as String,
      readChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['readChangedAt'],
      ),
      archivedChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['archivedChangedAt'],
      ),
      tagsChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['tagsChangedAt'],
      ),
      favoriteChangedAt: _i1.DateTimeJsonExtension.fromJson(
        jsonSerialization['favoriteChangedAt'],
      ),
      deletedAt: jsonSerialization['deletedAt'] == null
          ? null
          : _i1.DateTimeJsonExtension.fromJson(jsonSerialization['deletedAt']),
      changeSeq: jsonSerialization['changeSeq'] as int,
      accountId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _i4.Protocol().deserialize<_i2.AccountRow>(
              jsonSerialization['account'],
            ),
      clientId: _i1.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      client: jsonSerialization['client'] == null
          ? null
          : _i4.Protocol().deserialize<_i3.ClientRow>(
              jsonSerialization['client'],
            ),
    );
  }

  static final t = LinkRowTable();

  static const db = LinkRowRepository._();

  @override
  int? id;

  String url;

  String normalizedUrl;

  String title;

  DateTime savedAt;

  List<String> tags;

  bool favorite;

  DateTime? readAt;

  DateTime? archivedAt;

  String source;

  /// When readAt last changed (M11).
  DateTime readChangedAt;

  /// When archivedAt last changed (M11).
  DateTime archivedChangedAt;

  /// When tags last changed (M11).
  DateTime tagsChangedAt;

  /// When favorite last changed (M11).
  DateTime favoriteChangedAt;

  /// When the link was deleted, or null. A deleted row is a tombstone (M11).
  DateTime? deletedAt;

  /// The row's position in the change feed, from link_id_seq (M11).
  int changeSeq;

  _i1.UuidValue accountId;

  /// Whose list the link is in (M8).
  _i2.AccountRow? account;

  _i1.UuidValue clientId;

  /// Which client saved the link (M8).
  _i3.ClientRow? client;

  @override
  _i1.Table<int?> get table => t;

  /// Returns a shallow copy of this [LinkRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  LinkRow copyWith({
    int? id,
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    List<String>? tags,
    bool? favorite,
    DateTime? readAt,
    DateTime? archivedAt,
    String? source,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? deletedAt,
    int? changeSeq,
    _i1.UuidValue? accountId,
    _i2.AccountRow? account,
    _i1.UuidValue? clientId,
    _i3.ClientRow? client,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LinkRow',
      if (id != null) 'id': id,
      'url': url,
      'normalizedUrl': normalizedUrl,
      'title': title,
      'savedAt': savedAt.toJson(),
      'tags': tags.toJson(),
      'favorite': favorite,
      if (readAt != null) 'readAt': readAt?.toJson(),
      if (archivedAt != null) 'archivedAt': archivedAt?.toJson(),
      'source': source,
      'readChangedAt': readChangedAt.toJson(),
      'archivedChangedAt': archivedChangedAt.toJson(),
      'tagsChangedAt': tagsChangedAt.toJson(),
      'favoriteChangedAt': favoriteChangedAt.toJson(),
      if (deletedAt != null) 'deletedAt': deletedAt?.toJson(),
      'changeSeq': changeSeq,
      'accountId': accountId.toJson(),
      if (account != null) 'account': account?.toJson(),
      'clientId': clientId.toJson(),
      if (client != null) 'client': client?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static LinkRowInclude include({
    _i2.AccountRowInclude? account,
    _i3.ClientRowInclude? client,
  }) {
    return LinkRowInclude._(account: account, client: client);
  }

  static LinkRowIncludeList includeList({
    _i1.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<LinkRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<LinkRowTable>? orderByList,
    LinkRowInclude? include,
  }) {
    return LinkRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(LinkRow.t),
      orderDescending: orderDescending,
      orderByList: orderByList?.call(LinkRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _i1.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LinkRowImpl extends LinkRow {
  _LinkRowImpl({
    int? id,
    required String url,
    required String normalizedUrl,
    required String title,
    required DateTime savedAt,
    required List<String> tags,
    required bool favorite,
    DateTime? readAt,
    DateTime? archivedAt,
    required String source,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? deletedAt,
    required int changeSeq,
    required _i1.UuidValue accountId,
    _i2.AccountRow? account,
    required _i1.UuidValue clientId,
    _i3.ClientRow? client,
  }) : super._(
         id: id,
         url: url,
         normalizedUrl: normalizedUrl,
         title: title,
         savedAt: savedAt,
         tags: tags,
         favorite: favorite,
         readAt: readAt,
         archivedAt: archivedAt,
         source: source,
         readChangedAt: readChangedAt,
         archivedChangedAt: archivedChangedAt,
         tagsChangedAt: tagsChangedAt,
         favoriteChangedAt: favoriteChangedAt,
         deletedAt: deletedAt,
         changeSeq: changeSeq,
         accountId: accountId,
         account: account,
         clientId: clientId,
         client: client,
       );

  /// Returns a shallow copy of this [LinkRow]
  /// with some or all fields replaced by the given arguments.
  @_i1.useResult
  @override
  LinkRow copyWith({
    Object? id = _Undefined,
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    List<String>? tags,
    bool? favorite,
    Object? readAt = _Undefined,
    Object? archivedAt = _Undefined,
    String? source,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    Object? deletedAt = _Undefined,
    int? changeSeq,
    _i1.UuidValue? accountId,
    Object? account = _Undefined,
    _i1.UuidValue? clientId,
    Object? client = _Undefined,
  }) {
    return LinkRow(
      id: id is int? ? id : this.id,
      url: url ?? this.url,
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      title: title ?? this.title,
      savedAt: savedAt ?? this.savedAt,
      tags: tags ?? this.tags.map((e0) => e0).toList(),
      favorite: favorite ?? this.favorite,
      readAt: readAt is DateTime? ? readAt : this.readAt,
      archivedAt: archivedAt is DateTime? ? archivedAt : this.archivedAt,
      source: source ?? this.source,
      readChangedAt: readChangedAt ?? this.readChangedAt,
      archivedChangedAt: archivedChangedAt ?? this.archivedChangedAt,
      tagsChangedAt: tagsChangedAt ?? this.tagsChangedAt,
      favoriteChangedAt: favoriteChangedAt ?? this.favoriteChangedAt,
      deletedAt: deletedAt is DateTime? ? deletedAt : this.deletedAt,
      changeSeq: changeSeq ?? this.changeSeq,
      accountId: accountId ?? this.accountId,
      account: account is _i2.AccountRow? ? account : this.account?.copyWith(),
      clientId: clientId ?? this.clientId,
      client: client is _i3.ClientRow? ? client : this.client?.copyWith(),
    );
  }
}

class LinkRowUpdateTable extends _i1.UpdateTable<LinkRowTable> {
  LinkRowUpdateTable(super.table);

  _i1.ColumnValue<String, String> url(String value) =>
      _i1.ColumnValue(table.url, value);

  _i1.ColumnValue<String, String> normalizedUrl(String value) =>
      _i1.ColumnValue(table.normalizedUrl, value);

  _i1.ColumnValue<String, String> title(String value) =>
      _i1.ColumnValue(table.title, value);

  _i1.ColumnValue<DateTime, DateTime> savedAt(DateTime value) =>
      _i1.ColumnValue(table.savedAt, value);

  _i1.ColumnValue<List<String>, List<String>> tags(List<String> value) =>
      _i1.ColumnValue(table.tags, value);

  _i1.ColumnValue<bool, bool> favorite(bool value) =>
      _i1.ColumnValue(table.favorite, value);

  _i1.ColumnValue<DateTime, DateTime> readAt(DateTime? value) =>
      _i1.ColumnValue(table.readAt, value);

  _i1.ColumnValue<DateTime, DateTime> archivedAt(DateTime? value) =>
      _i1.ColumnValue(table.archivedAt, value);

  _i1.ColumnValue<String, String> source(String value) =>
      _i1.ColumnValue(table.source, value);

  _i1.ColumnValue<DateTime, DateTime> readChangedAt(DateTime value) =>
      _i1.ColumnValue(table.readChangedAt, value);

  _i1.ColumnValue<DateTime, DateTime> archivedChangedAt(DateTime value) =>
      _i1.ColumnValue(table.archivedChangedAt, value);

  _i1.ColumnValue<DateTime, DateTime> tagsChangedAt(DateTime value) =>
      _i1.ColumnValue(table.tagsChangedAt, value);

  _i1.ColumnValue<DateTime, DateTime> favoriteChangedAt(DateTime value) =>
      _i1.ColumnValue(table.favoriteChangedAt, value);

  _i1.ColumnValue<DateTime, DateTime> deletedAt(DateTime? value) =>
      _i1.ColumnValue(table.deletedAt, value);

  _i1.ColumnValue<int, int> changeSeq(int value) =>
      _i1.ColumnValue(table.changeSeq, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> accountId(
    _i1.UuidValue value,
  ) => _i1.ColumnValue(table.accountId, value);

  _i1.ColumnValue<_i1.UuidValue, _i1.UuidValue> clientId(_i1.UuidValue value) =>
      _i1.ColumnValue(table.clientId, value);
}

class LinkRowTable extends _i1.Table<int?> {
  LinkRowTable({super.tableRelation}) : super(tableName: 'link') {
    updateTable = LinkRowUpdateTable(this);
    url = _i1.ColumnString('url', this);
    normalizedUrl = _i1.ColumnString('normalizedUrl', this);
    title = _i1.ColumnString('title', this);
    savedAt = _i1.ColumnDateTime('savedAt', this);
    tags = _i1.ColumnSerializable<List<String>>('tags', this);
    favorite = _i1.ColumnBool('favorite', this);
    readAt = _i1.ColumnDateTime('readAt', this);
    archivedAt = _i1.ColumnDateTime('archivedAt', this);
    source = _i1.ColumnString('source', this);
    readChangedAt = _i1.ColumnDateTime('readChangedAt', this);
    archivedChangedAt = _i1.ColumnDateTime('archivedChangedAt', this);
    tagsChangedAt = _i1.ColumnDateTime('tagsChangedAt', this);
    favoriteChangedAt = _i1.ColumnDateTime('favoriteChangedAt', this);
    deletedAt = _i1.ColumnDateTime('deletedAt', this);
    changeSeq = _i1.ColumnInt('changeSeq', this);
    accountId = _i1.ColumnUuid('accountId', this);
    clientId = _i1.ColumnUuid('clientId', this);
  }

  late final LinkRowUpdateTable updateTable;

  late final _i1.ColumnString url;

  late final _i1.ColumnString normalizedUrl;

  late final _i1.ColumnString title;

  late final _i1.ColumnDateTime savedAt;

  late final _i1.ColumnSerializable<List<String>> tags;

  late final _i1.ColumnBool favorite;

  late final _i1.ColumnDateTime readAt;

  late final _i1.ColumnDateTime archivedAt;

  late final _i1.ColumnString source;

  /// When readAt last changed (M11).
  late final _i1.ColumnDateTime readChangedAt;

  /// When archivedAt last changed (M11).
  late final _i1.ColumnDateTime archivedChangedAt;

  /// When tags last changed (M11).
  late final _i1.ColumnDateTime tagsChangedAt;

  /// When favorite last changed (M11).
  late final _i1.ColumnDateTime favoriteChangedAt;

  /// When the link was deleted, or null. A deleted row is a tombstone (M11).
  late final _i1.ColumnDateTime deletedAt;

  /// The row's position in the change feed, from link_id_seq (M11).
  late final _i1.ColumnInt changeSeq;

  late final _i1.ColumnUuid accountId;

  /// Whose list the link is in (M8).
  _i2.AccountRowTable? _account;

  late final _i1.ColumnUuid clientId;

  /// Which client saved the link (M8).
  _i3.ClientRowTable? _client;

  _i2.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _i1.createRelationTable(
      relationFieldName: 'account',
      field: LinkRow.t.accountId,
      foreignField: _i2.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _i2.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  _i3.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _i1.createRelationTable(
      relationFieldName: 'client',
      field: LinkRow.t.clientId,
      foreignField: _i3.ClientRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _i3.ClientRowTable(tableRelation: foreignTableRelation),
    );
    return _client!;
  }

  @override
  List<_i1.Column> get columns => [
    id,
    url,
    normalizedUrl,
    title,
    savedAt,
    tags,
    favorite,
    readAt,
    archivedAt,
    source,
    readChangedAt,
    archivedChangedAt,
    tagsChangedAt,
    favoriteChangedAt,
    deletedAt,
    changeSeq,
    accountId,
    clientId,
  ];

  @override
  _i1.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class LinkRowInclude extends _i1.IncludeObject {
  LinkRowInclude._({
    _i2.AccountRowInclude? account,
    _i3.ClientRowInclude? client,
  }) {
    _account = account;
    _client = client;
  }

  _i2.AccountRowInclude? _account;

  _i3.ClientRowInclude? _client;

  @override
  Map<String, _i1.Include?> get includes => {
    'account': _account,
    'client': _client,
  };

  @override
  _i1.Table<int?> get table => LinkRow.t;
}

class LinkRowIncludeList extends _i1.IncludeList {
  LinkRowIncludeList._({
    _i1.WhereExpressionBuilder<LinkRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderDescending,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(LinkRow.t);
  }

  @override
  Map<String, _i1.Include?> get includes => include?.includes ?? {};

  @override
  _i1.Table<int?> get table => LinkRow.t;
}

class LinkRowRepository {
  const LinkRowRepository._();

  final attachRow = const LinkRowAttachRowRepository._();

  /// Returns a list of [LinkRow]s matching the given query parameters.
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
  Future<List<LinkRow>> find(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<LinkRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<LinkRowTable>? orderByList,
    _i1.Transaction? transaction,
    LinkRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<LinkRow>(
      where: where?.call(LinkRow.t),
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      orderDescending: orderDescending,
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Returns the first matching [LinkRow] matching the given query parameters.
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
  Future<LinkRow?> findFirstRow(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<LinkRowTable>? where,
    int? offset,
    _i1.OrderByBuilder<LinkRowTable>? orderBy,
    bool orderDescending = false,
    _i1.OrderByListBuilder<LinkRowTable>? orderByList,
    _i1.Transaction? transaction,
    LinkRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<LinkRow>(
      where: where?.call(LinkRow.t),
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      orderDescending: orderDescending,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [LinkRow] by its [id] or null if no such row exists.
  Future<LinkRow?> findById(
    _i1.DatabaseSession session,
    int id, {
    _i1.Transaction? transaction,
    LinkRowInclude? include,
    _i1.LockMode? lockMode,
    _i1.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<LinkRow>(
      id,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [LinkRow]s in the list and returns the inserted rows.
  ///
  /// The returned [LinkRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// insert, none of the rows will be inserted.
  ///
  /// If [ignoreConflicts] is set to `true`, rows that conflict with existing
  /// rows are silently skipped, and only the successfully inserted rows are
  /// returned.
  Future<List<LinkRow>> insert(
    _i1.DatabaseSession session,
    List<LinkRow> rows, {
    _i1.Transaction? transaction,
    bool ignoreConflicts = false,
  }) async {
    return session.db.insert<LinkRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
    );
  }

  /// Inserts a single [LinkRow] and returns the inserted row.
  ///
  /// The returned [LinkRow] will have its `id` field set.
  Future<LinkRow> insertRow(
    _i1.DatabaseSession session,
    LinkRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.insertRow<LinkRow>(row, transaction: transaction);
  }

  /// Updates all [LinkRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  Future<List<LinkRow>> update(
    _i1.DatabaseSession session,
    List<LinkRow> rows, {
    _i1.ColumnSelections<LinkRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.update<LinkRow>(
      rows,
      columns: columns?.call(LinkRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [LinkRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<LinkRow> updateRow(
    _i1.DatabaseSession session,
    LinkRow row, {
    _i1.ColumnSelections<LinkRowTable>? columns,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateRow<LinkRow>(
      row,
      columns: columns?.call(LinkRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [LinkRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<LinkRow?> updateById(
    _i1.DatabaseSession session,
    int id, {
    required _i1.ColumnValueListBuilder<LinkRowUpdateTable> columnValues,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateById<LinkRow>(
      id,
      columnValues: columnValues(LinkRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [LinkRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  Future<List<LinkRow>> updateWhere(
    _i1.DatabaseSession session, {
    required _i1.ColumnValueListBuilder<LinkRowUpdateTable> columnValues,
    required _i1.WhereExpressionBuilder<LinkRowTable> where,
    int? limit,
    int? offset,
    _i1.OrderByBuilder<LinkRowTable>? orderBy,
    _i1.OrderByListBuilder<LinkRowTable>? orderByList,
    bool orderDescending = false,
    _i1.Transaction? transaction,
  }) async {
    return session.db.updateWhere<LinkRow>(
      columnValues: columnValues(LinkRow.t.updateTable),
      where: where(LinkRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      orderDescending: orderDescending,
      transaction: transaction,
    );
  }

  /// Deletes all [LinkRow]s in the list and returns the deleted rows.
  /// This is an atomic operation, meaning that if one of the rows fail to
  /// be deleted, none of the rows will be deleted.
  Future<List<LinkRow>> delete(
    _i1.DatabaseSession session,
    List<LinkRow> rows, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.delete<LinkRow>(rows, transaction: transaction);
  }

  /// Deletes a single [LinkRow].
  Future<LinkRow> deleteRow(
    _i1.DatabaseSession session,
    LinkRow row, {
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteRow<LinkRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  Future<List<LinkRow>> deleteWhere(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<LinkRowTable> where,
    _i1.Transaction? transaction,
  }) async {
    return session.db.deleteWhere<LinkRow>(
      where: where(LinkRow.t),
      transaction: transaction,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _i1.DatabaseSession session, {
    _i1.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    _i1.Transaction? transaction,
  }) async {
    return session.db.count<LinkRow>(
      where: where?.call(LinkRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [LinkRow] rows matching the [where] expression.
  Future<void> lockRows(
    _i1.DatabaseSession session, {
    required _i1.WhereExpressionBuilder<LinkRowTable> where,
    required _i1.LockMode lockMode,
    required _i1.Transaction transaction,
    _i1.LockBehavior lockBehavior = _i1.LockBehavior.wait,
  }) async {
    return session.db.lockRows<LinkRow>(
      where: where(LinkRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}

class LinkRowAttachRowRepository {
  const LinkRowAttachRowRepository._();

  /// Creates a relation between the given [LinkRow] and [AccountRow]
  /// by setting the [LinkRow]'s foreign key `accountId` to refer to the [AccountRow].
  Future<void> account(
    _i1.DatabaseSession session,
    LinkRow linkRow,
    _i2.AccountRow account, {
    _i1.Transaction? transaction,
  }) async {
    if (linkRow.id == null) {
      throw ArgumentError.notNull('linkRow.id');
    }
    if (account.id == null) {
      throw ArgumentError.notNull('account.id');
    }

    var $linkRow = linkRow.copyWith(accountId: account.id);
    await session.db.updateRow<LinkRow>(
      $linkRow,
      columns: [LinkRow.t.accountId],
      transaction: transaction,
    );
  }

  /// Creates a relation between the given [LinkRow] and [ClientRow]
  /// by setting the [LinkRow]'s foreign key `clientId` to refer to the [ClientRow].
  Future<void> client(
    _i1.DatabaseSession session,
    LinkRow linkRow,
    _i3.ClientRow client, {
    _i1.Transaction? transaction,
  }) async {
    if (linkRow.id == null) {
      throw ArgumentError.notNull('linkRow.id');
    }
    if (client.id == null) {
      throw ArgumentError.notNull('client.id');
    }

    var $linkRow = linkRow.copyWith(clientId: client.id);
    await session.db.updateRow<LinkRow>(
      $linkRow,
      columns: [LinkRow.t.clientId],
      transaction: transaction,
    );
  }
}
