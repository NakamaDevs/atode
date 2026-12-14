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
import '../accounts/client_row.dart' as _ilor8upl;

/// A stored link: one row for each account and duplicate key (normalized
/// url).
/// Every write gives the row a new changeSeq, its place in the feed (M11).
abstract class LinkRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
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
    this.attributesChangedAt,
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
    DateTime? attributesChangedAt,
    DateTime? deletedAt,
    required int changeSeq,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
  }) = _LinkRowImpl;

  factory LinkRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return LinkRow(
      id: jsonSerialization['id'] as int?,
      url: jsonSerialization['url'] as String,
      normalizedUrl: jsonSerialization['normalizedUrl'] as String,
      title: jsonSerialization['title'] as String,
      savedAt: _is.DateTimeJsonExtension.fromJson(jsonSerialization['savedAt']),
      tags: _it724jr0.Protocol().deserialize<List<String>>(
        jsonSerialization['tags'],
      ),
      favorite: _is.BoolJsonExtension.fromJson(jsonSerialization['favorite']),
      readAt: jsonSerialization['readAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['readAt']),
      archivedAt: jsonSerialization['archivedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['archivedAt']),
      source: jsonSerialization['source'] as String,
      readChangedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['readChangedAt'],
      ),
      archivedChangedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['archivedChangedAt'],
      ),
      tagsChangedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['tagsChangedAt'],
      ),
      favoriteChangedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['favoriteChangedAt'],
      ),
      attributesChangedAt: jsonSerialization['attributesChangedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(
              jsonSerialization['attributesChangedAt'],
            ),
      deletedAt: jsonSerialization['deletedAt'] == null
          ? null
          : _is.DateTimeJsonExtension.fromJson(jsonSerialization['deletedAt']),
      changeSeq: jsonSerialization['changeSeq'] as int,
      accountId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['accountId'],
      ),
      account: jsonSerialization['account'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_iivzj9fr.AccountRow>(
              jsonSerialization['account'],
            ),
      clientId: _is.UuidValueJsonExtension.fromJson(
        jsonSerialization['clientId'],
      ),
      client: jsonSerialization['client'] == null
          ? null
          : _it724jr0.Protocol().deserialize<_ilor8upl.ClientRow>(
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

  /// When customAttributes last changed (GH-41), or null for savedAt.
  /// The customAttributes column itself is jsonb and is not in this model:
  /// the GH-41 migration adds it by hand, and PostgresLinkStore reads and
  /// writes it with SQL (GH-41 spec, Decision 5).
  DateTime? attributesChangedAt;

  /// When the link was deleted, or null. A deleted row is a tombstone (M11).
  DateTime? deletedAt;

  /// The row's position in the change feed, from link_id_seq (M11).
  int changeSeq;

  _is.UuidValue accountId;

  /// Whose list the link is in (M8).
  _iivzj9fr.AccountRow? account;

  _is.UuidValue clientId;

  /// Which client saved the link (M8).
  _ilor8upl.ClientRow? client;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [LinkRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  LinkRow copyWith({
    int? id,
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    List<String>? tags,
    bool? favorite,
    DateTime? readAt = const _is.$UndefinedDateTime(),
    DateTime? archivedAt = const _is.$UndefinedDateTime(),
    String? source,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? attributesChangedAt = const _is.$UndefinedDateTime(),
    DateTime? deletedAt = const _is.$UndefinedDateTime(),
    int? changeSeq,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedLinkRow$account(),
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedLinkRow$client(),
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
      if (attributesChangedAt != null)
        'attributesChangedAt': attributesChangedAt?.toJson(),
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
    _iivzj9fr.AccountRowInclude? account,
    _ilor8upl.ClientRowInclude? client,
  }) {
    return LinkRowInclude._(account: account, client: client);
  }

  static LinkRowIncludeList includeList({
    _is.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    LinkRowInclude? include,
  }) {
    return LinkRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedLinkRow$account extends _is.UndefinedSentinel
    implements _iivzj9fr.AccountRow {
  const _UndefinedLinkRow$account();
}

class _UndefinedLinkRow$client extends _is.UndefinedSentinel
    implements _ilor8upl.ClientRow {
  const _UndefinedLinkRow$client();
}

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
    DateTime? attributesChangedAt,
    DateTime? deletedAt,
    required int changeSeq,
    required _is.UuidValue accountId,
    _iivzj9fr.AccountRow? account,
    required _is.UuidValue clientId,
    _ilor8upl.ClientRow? client,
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
         attributesChangedAt: attributesChangedAt,
         deletedAt: deletedAt,
         changeSeq: changeSeq,
         accountId: accountId,
         account: account,
         clientId: clientId,
         client: client,
       );

  /// Returns a shallow copy of this [LinkRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  LinkRow copyWith({
    Object? id = _Undefined,
    String? url,
    String? normalizedUrl,
    String? title,
    DateTime? savedAt,
    List<String>? tags,
    bool? favorite,
    DateTime? readAt = const _is.$UndefinedDateTime(),
    DateTime? archivedAt = const _is.$UndefinedDateTime(),
    String? source,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? attributesChangedAt = const _is.$UndefinedDateTime(),
    DateTime? deletedAt = const _is.$UndefinedDateTime(),
    int? changeSeq,
    _is.UuidValue? accountId,
    _iivzj9fr.AccountRow? account = const _UndefinedLinkRow$account(),
    _is.UuidValue? clientId,
    _ilor8upl.ClientRow? client = const _UndefinedLinkRow$client(),
  }) {
    return LinkRow(
      id: id is int? ? id : this.id,
      url: url ?? this.url,
      normalizedUrl: normalizedUrl ?? this.normalizedUrl,
      title: title ?? this.title,
      savedAt: savedAt ?? this.savedAt,
      tags: tags ?? this.tags.map((e0) => e0).toList(),
      favorite: favorite ?? this.favorite,
      readAt: readAt is _is.UndefinedSentinel ? this.readAt : readAt,
      archivedAt: archivedAt is _is.UndefinedSentinel
          ? this.archivedAt
          : archivedAt,
      source: source ?? this.source,
      readChangedAt: readChangedAt ?? this.readChangedAt,
      archivedChangedAt: archivedChangedAt ?? this.archivedChangedAt,
      tagsChangedAt: tagsChangedAt ?? this.tagsChangedAt,
      favoriteChangedAt: favoriteChangedAt ?? this.favoriteChangedAt,
      attributesChangedAt: attributesChangedAt is _is.UndefinedSentinel
          ? this.attributesChangedAt
          : attributesChangedAt,
      deletedAt: deletedAt is _is.UndefinedSentinel
          ? this.deletedAt
          : deletedAt,
      changeSeq: changeSeq ?? this.changeSeq,
      accountId: accountId ?? this.accountId,
      account: account is _is.UndefinedSentinel
          ? this.account?.copyWith()
          : account,
      clientId: clientId ?? this.clientId,
      client: client is _is.UndefinedSentinel
          ? this.client?.copyWith()
          : client,
    );
  }
}

class LinkRowUpdateTable extends _is.UpdateTable<LinkRowTable> {
  LinkRowUpdateTable(super.table);

  _is.ColumnValue<String, String> url(String value) =>
      _is.ColumnValue(table.url, value);

  _is.ColumnValue<String, String> normalizedUrl(String value) =>
      _is.ColumnValue(table.normalizedUrl, value);

  _is.ColumnValue<String, String> title(String value) =>
      _is.ColumnValue(table.title, value);

  _is.ColumnValue<DateTime, DateTime> savedAt(DateTime value) =>
      _is.ColumnValue(table.savedAt, value);

  _is.ColumnValue<List<String>, List<String>> tags(List<String> value) =>
      _is.ColumnValue(table.tags, value);

  _is.ColumnValue<bool, bool> favorite(bool value) =>
      _is.ColumnValue(table.favorite, value);

  _is.ColumnValue<DateTime, DateTime> readAt(DateTime? value) =>
      _is.ColumnValue(table.readAt, value);

  _is.ColumnValue<DateTime, DateTime> archivedAt(DateTime? value) =>
      _is.ColumnValue(table.archivedAt, value);

  _is.ColumnValue<String, String> source(String value) =>
      _is.ColumnValue(table.source, value);

  _is.ColumnValue<DateTime, DateTime> readChangedAt(DateTime value) =>
      _is.ColumnValue(table.readChangedAt, value);

  _is.ColumnValue<DateTime, DateTime> archivedChangedAt(DateTime value) =>
      _is.ColumnValue(table.archivedChangedAt, value);

  _is.ColumnValue<DateTime, DateTime> tagsChangedAt(DateTime value) =>
      _is.ColumnValue(table.tagsChangedAt, value);

  _is.ColumnValue<DateTime, DateTime> favoriteChangedAt(DateTime value) =>
      _is.ColumnValue(table.favoriteChangedAt, value);

  _is.ColumnValue<DateTime, DateTime> attributesChangedAt(DateTime? value) =>
      _is.ColumnValue(table.attributesChangedAt, value);

  _is.ColumnValue<DateTime, DateTime> deletedAt(DateTime? value) =>
      _is.ColumnValue(table.deletedAt, value);

  _is.ColumnValue<int, int> changeSeq(int value) =>
      _is.ColumnValue(table.changeSeq, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> accountId(
    _is.UuidValue value,
  ) => _is.ColumnValue(table.accountId, value);

  _is.ColumnValue<_is.UuidValue, _is.UuidValue> clientId(_is.UuidValue value) =>
      _is.ColumnValue(table.clientId, value);
}

class LinkRowTable extends _is.Table<int?> {
  LinkRowTable({super.tableRelation}) : super(tableName: 'link') {
    updateTable = LinkRowUpdateTable(this);
    url = _is.ColumnString('url', this);
    normalizedUrl = _is.ColumnString('normalizedUrl', this);
    title = _is.ColumnString('title', this);
    savedAt = _is.ColumnDateTime('savedAt', this);
    tags = _is.ColumnSerializable<List<String>>('tags', this);
    favorite = _is.ColumnBool('favorite', this);
    readAt = _is.ColumnDateTime('readAt', this);
    archivedAt = _is.ColumnDateTime('archivedAt', this);
    source = _is.ColumnString('source', this);
    readChangedAt = _is.ColumnDateTime('readChangedAt', this);
    archivedChangedAt = _is.ColumnDateTime('archivedChangedAt', this);
    tagsChangedAt = _is.ColumnDateTime('tagsChangedAt', this);
    favoriteChangedAt = _is.ColumnDateTime('favoriteChangedAt', this);
    attributesChangedAt = _is.ColumnDateTime('attributesChangedAt', this);
    deletedAt = _is.ColumnDateTime('deletedAt', this);
    changeSeq = _is.ColumnInt('changeSeq', this);
    accountId = _is.ColumnUuid('accountId', this);
    clientId = _is.ColumnUuid('clientId', this);
  }

  late final LinkRowUpdateTable updateTable;

  late final _is.ColumnString url;

  late final _is.ColumnString normalizedUrl;

  late final _is.ColumnString title;

  late final _is.ColumnDateTime savedAt;

  late final _is.ColumnSerializable<List<String>> tags;

  late final _is.ColumnBool favorite;

  late final _is.ColumnDateTime readAt;

  late final _is.ColumnDateTime archivedAt;

  late final _is.ColumnString source;

  /// When readAt last changed (M11).
  late final _is.ColumnDateTime readChangedAt;

  /// When archivedAt last changed (M11).
  late final _is.ColumnDateTime archivedChangedAt;

  /// When tags last changed (M11).
  late final _is.ColumnDateTime tagsChangedAt;

  /// When favorite last changed (M11).
  late final _is.ColumnDateTime favoriteChangedAt;

  /// When customAttributes last changed (GH-41), or null for savedAt.
  /// The customAttributes column itself is jsonb and is not in this model:
  /// the GH-41 migration adds it by hand, and PostgresLinkStore reads and
  /// writes it with SQL (GH-41 spec, Decision 5).
  late final _is.ColumnDateTime attributesChangedAt;

  /// When the link was deleted, or null. A deleted row is a tombstone (M11).
  late final _is.ColumnDateTime deletedAt;

  /// The row's position in the change feed, from link_id_seq (M11).
  late final _is.ColumnInt changeSeq;

  late final _is.ColumnUuid accountId;

  /// Whose list the link is in (M8).
  _iivzj9fr.AccountRowTable? _account;

  late final _is.ColumnUuid clientId;

  /// Which client saved the link (M8).
  _ilor8upl.ClientRowTable? _client;

  _iivzj9fr.AccountRowTable get account {
    if (_account != null) return _account!;
    _account = _is.createRelationTable(
      relationFieldName: 'account',
      field: LinkRow.t.accountId,
      foreignField: _iivzj9fr.AccountRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _iivzj9fr.AccountRowTable(tableRelation: foreignTableRelation),
    );
    return _account!;
  }

  _ilor8upl.ClientRowTable get client {
    if (_client != null) return _client!;
    _client = _is.createRelationTable(
      relationFieldName: 'client',
      field: LinkRow.t.clientId,
      foreignField: _ilor8upl.ClientRow.t.id,
      tableRelation: tableRelation,
      createTable: (foreignTableRelation) =>
          _ilor8upl.ClientRowTable(tableRelation: foreignTableRelation),
    );
    return _client!;
  }

  @override
  List<_is.Column> get columns => [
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
    attributesChangedAt,
    deletedAt,
    changeSeq,
    accountId,
    clientId,
  ];

  @override
  _is.Table? getRelationTable(String relationField) {
    if (relationField == 'account') {
      return account;
    }
    if (relationField == 'client') {
      return client;
    }
    return null;
  }
}

class LinkRowInclude extends _is.IncludeObject {
  LinkRowInclude._({
    _iivzj9fr.AccountRowInclude? account,
    _ilor8upl.ClientRowInclude? client,
  }) {
    _account = account;
    _client = client;
  }

  _iivzj9fr.AccountRowInclude? _account;

  _ilor8upl.ClientRowInclude? _client;

  @override
  Map<String, _is.Include?> get includes => {
    'account': _account,
    'client': _client,
  };

  @override
  _is.Table<int?> get table => LinkRow.t;
}

class LinkRowIncludeList extends _is.IncludeList {
  LinkRowIncludeList._({
    _is.WhereExpressionBuilder<LinkRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(LinkRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => LinkRow.t;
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    _is.Transaction? transaction,
    LinkRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<LinkRow>(
      where: where?.call(LinkRow.t),
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [LinkRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `LinkRow.t`.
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
  _ida.Stream<List<LinkRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    LinkRowInclude? include,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<LinkRow>(
      where: where?.call(LinkRow.t),
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      limit: limit,
      offset: offset,
      include: include,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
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
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LinkRowTable>? where,
    int? offset,
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    _is.Transaction? transaction,
    LinkRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<LinkRow>(
      where: where?.call(LinkRow.t),
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      offset: offset,
      transaction: transaction,
      include: include,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [LinkRow] by its [id] or null if no such row exists.
  Future<LinkRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    LinkRowInclude? include,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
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
  ///
  /// If [noReturn] is set to `true`, the inserted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LinkRow>> insert(
    _is.DatabaseSession session,
    List<LinkRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<LinkRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [LinkRow] and returns the inserted row.
  ///
  /// The returned [LinkRow] will have its `id` field set.
  Future<LinkRow> insertRow(
    _is.DatabaseSession session,
    LinkRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<LinkRow>(row, transaction: transaction);
  }

  /// Upserts all [LinkRow]s in the list and returns the resulting rows.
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
  /// The returned [LinkRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LinkRow>> upsert(
    _is.DatabaseSession session,
    List<LinkRow> rows, {
    required _is.ColumnSelections<LinkRowTable> conflictColumns,
    _is.ColumnSelections<LinkRowTable>? updateColumns,
    _is.WhereExpressionBuilder<LinkRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<LinkRow>(
      rows,
      conflictColumns: conflictColumns(LinkRow.t),
      updateColumns: updateColumns?.call(LinkRow.t),
      updateWhere: updateWhere?.call(LinkRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [LinkRow] and returns the resulting row.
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
  /// The returned [LinkRow] will have its `id` field set.
  Future<LinkRow?> upsertRow(
    _is.DatabaseSession session,
    LinkRow row, {
    required _is.ColumnSelections<LinkRowTable> conflictColumns,
    _is.ColumnSelections<LinkRowTable>? updateColumns,
    _is.WhereExpressionBuilder<LinkRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<LinkRow>(
      row,
      conflictColumns: conflictColumns(LinkRow.t),
      updateColumns: updateColumns?.call(LinkRow.t),
      updateWhere: updateWhere?.call(LinkRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [LinkRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LinkRow>> update(
    _is.DatabaseSession session,
    List<LinkRow> rows, {
    _is.ColumnSelections<LinkRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<LinkRow>(
      rows,
      columns: columns?.call(LinkRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [LinkRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<LinkRow> updateRow(
    _is.DatabaseSession session,
    LinkRow row, {
    _is.ColumnSelections<LinkRowTable>? columns,
    _is.Transaction? transaction,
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
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<LinkRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<LinkRow>(
      id,
      columnValues: columnValues(LinkRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [LinkRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LinkRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<LinkRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<LinkRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<LinkRow>(
      columnValues: columnValues(LinkRow.t.updateTable),
      where: where(LinkRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [LinkRow]s in the list and returns the deleted rows.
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
  Future<List<LinkRow>> delete(
    _is.DatabaseSession session,
    List<LinkRow> rows, {
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<LinkRow>(
      rows,
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [LinkRow].
  Future<LinkRow> deleteRow(
    _is.DatabaseSession session,
    LinkRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<LinkRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<LinkRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<LinkRowTable> where,
    _is.OrderByBuilder<LinkRowTable>? orderBy,
    _is.OrderByListBuilder<LinkRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<LinkRow>(
      where: where(LinkRow.t),
      orderBy: orderBy?.call(LinkRow.t),
      orderByList: orderByList?.call(LinkRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<LinkRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<LinkRow>(
      where: where?.call(LinkRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [LinkRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<LinkRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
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
    _is.DatabaseSession session,
    LinkRow linkRow,
    _iivzj9fr.AccountRow account, {
    _is.Transaction? transaction,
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
    _is.DatabaseSession session,
    LinkRow linkRow,
    _ilor8upl.ClientRow client, {
    _is.Transaction? transaction,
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
