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

/// The article text of one link (GH-41 step 3, Decision 9). It is not in
/// the sync feed: a write here changes no link row (Decision 10).
abstract class ArticleRow
    implements _is.TableRow<int?>, _is.ProtocolSerialization {
  ArticleRow._({
    this.id,
    required this.linkId,
    required this.markdown,
    required this.source,
    required this.sha256,
    required this.bytes,
    required this.updatedAt,
  });

  factory ArticleRow({
    int? id,
    required int linkId,
    required String markdown,
    required String source,
    required String sha256,
    required int bytes,
    required DateTime updatedAt,
  }) = _ArticleRowImpl;

  factory ArticleRow.fromJson(Map<String, dynamic> jsonSerialization) {
    return ArticleRow(
      id: jsonSerialization['id'] as int?,
      linkId: jsonSerialization['linkId'] as int,
      markdown: jsonSerialization['markdown'] as String,
      source: jsonSerialization['source'] as String,
      sha256: jsonSerialization['sha256'] as String,
      bytes: jsonSerialization['bytes'] as int,
      updatedAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  static final t = ArticleRowTable();

  static const db = ArticleRowRepository._();

  @override
  int? id;

  /// The link of the text. A link that becomes a tombstone loses its
  /// article in the same transaction (Decision 13).
  int linkId;

  /// The text as Markdown, at most 1 MiB of UTF-8.
  String markdown;

  /// The namespace name of the source, for example goodlinks.
  String source;

  /// The SHA-256 of the UTF-8 Markdown, 64 lowercase hex digits.
  String sha256;

  /// The size of the UTF-8 Markdown.
  int bytes;

  /// When the text last changed.
  DateTime updatedAt;

  @override
  _is.Table<int?> get table => t;

  /// Returns a shallow copy of this [ArticleRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  ArticleRow copyWith({
    int? id,
    int? linkId,
    String? markdown,
    String? source,
    String? sha256,
    int? bytes,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ArticleRow',
      if (id != null) 'id': id,
      'linkId': linkId,
      'markdown': markdown,
      'source': source,
      'sha256': sha256,
      'bytes': bytes,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {};
  }

  static ArticleRowInclude include() {
    return ArticleRowInclude._();
  }

  static ArticleRowIncludeList includeList({
    _is.WhereExpressionBuilder<ArticleRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    ArticleRowInclude? include,
  }) {
    return ArticleRowIncludeList._(
      where: where,
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      include: include,
    );
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _ArticleRowImpl extends ArticleRow {
  _ArticleRowImpl({
    int? id,
    required int linkId,
    required String markdown,
    required String source,
    required String sha256,
    required int bytes,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         linkId: linkId,
         markdown: markdown,
         source: source,
         sha256: sha256,
         bytes: bytes,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [ArticleRow]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  ArticleRow copyWith({
    Object? id = _Undefined,
    int? linkId,
    String? markdown,
    String? source,
    String? sha256,
    int? bytes,
    DateTime? updatedAt,
  }) {
    return ArticleRow(
      id: id is int? ? id : this.id,
      linkId: linkId ?? this.linkId,
      markdown: markdown ?? this.markdown,
      source: source ?? this.source,
      sha256: sha256 ?? this.sha256,
      bytes: bytes ?? this.bytes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class ArticleRowUpdateTable extends _is.UpdateTable<ArticleRowTable> {
  ArticleRowUpdateTable(super.table);

  _is.ColumnValue<int, int> linkId(int value) =>
      _is.ColumnValue(table.linkId, value);

  _is.ColumnValue<String, String> markdown(String value) =>
      _is.ColumnValue(table.markdown, value);

  _is.ColumnValue<String, String> source(String value) =>
      _is.ColumnValue(table.source, value);

  _is.ColumnValue<String, String> sha256(String value) =>
      _is.ColumnValue(table.sha256, value);

  _is.ColumnValue<int, int> bytes(int value) =>
      _is.ColumnValue(table.bytes, value);

  _is.ColumnValue<DateTime, DateTime> updatedAt(DateTime value) =>
      _is.ColumnValue(table.updatedAt, value);
}

class ArticleRowTable extends _is.Table<int?> {
  ArticleRowTable({super.tableRelation}) : super(tableName: 'article') {
    updateTable = ArticleRowUpdateTable(this);
    linkId = _is.ColumnInt('linkId', this);
    markdown = _is.ColumnString('markdown', this);
    source = _is.ColumnString('source', this);
    sha256 = _is.ColumnString('sha256', this);
    bytes = _is.ColumnInt('bytes', this);
    updatedAt = _is.ColumnDateTime('updatedAt', this);
  }

  late final ArticleRowUpdateTable updateTable;

  /// The link of the text. A link that becomes a tombstone loses its
  /// article in the same transaction (Decision 13).
  late final _is.ColumnInt linkId;

  /// The text as Markdown, at most 1 MiB of UTF-8.
  late final _is.ColumnString markdown;

  /// The namespace name of the source, for example goodlinks.
  late final _is.ColumnString source;

  /// The SHA-256 of the UTF-8 Markdown, 64 lowercase hex digits.
  late final _is.ColumnString sha256;

  /// The size of the UTF-8 Markdown.
  late final _is.ColumnInt bytes;

  /// When the text last changed.
  late final _is.ColumnDateTime updatedAt;

  @override
  List<_is.Column> get columns => [
    id,
    linkId,
    markdown,
    source,
    sha256,
    bytes,
    updatedAt,
  ];
}

class ArticleRowInclude extends _is.IncludeObject {
  ArticleRowInclude._();

  @override
  Map<String, _is.Include?> get includes => {};

  @override
  _is.Table<int?> get table => ArticleRow.t;
}

class ArticleRowIncludeList extends _is.IncludeList {
  ArticleRowIncludeList._({
    _is.WhereExpressionBuilder<ArticleRowTable>? where,
    super.limit,
    super.offset,
    super.orderBy,
    super.orderByList,
    super.include,
  }) {
    super.where = where?.call(ArticleRow.t);
  }

  @override
  Map<String, _is.Include?> get includes => include?.includes ?? {};

  @override
  _is.Table<int?> get table => ArticleRow.t;
}

class ArticleRowRepository {
  const ArticleRowRepository._();

  /// Returns a list of [ArticleRow]s matching the given query parameters.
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
  Future<List<ArticleRow>> find(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ArticleRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.find<ArticleRow>(
      where: where?.call(ArticleRow.t),
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      limit: limit,
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Emits [ArticleRow]s matching the given query parameters every time the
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
  /// to that set. Pass [Table] instances such as `ArticleRow.t`.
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
  _ida.Stream<List<ArticleRow>> watch(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ArticleRowTable>? where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    Duration? throttle = const Duration(milliseconds: 30),
    Iterable<_is.Table>? alsoTriggerOnTables,
  }) {
    return session.db.watch<ArticleRow>(
      where: where?.call(ArticleRow.t),
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      limit: limit,
      offset: offset,
      throttle: throttle,
      alsoTriggerOnTables: alsoTriggerOnTables,
    );
  }

  /// Returns the first matching [ArticleRow] matching the given query parameters.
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
  Future<ArticleRow?> findFirstRow(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ArticleRowTable>? where,
    int? offset,
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findFirstRow<ArticleRow>(
      where: where?.call(ArticleRow.t),
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      offset: offset,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Finds a single [ArticleRow] by its [id] or null if no such row exists.
  Future<ArticleRow?> findById(
    _is.DatabaseSession session,
    int id, {
    _is.Transaction? transaction,
    _is.LockMode? lockMode,
    _is.LockBehavior? lockBehavior,
  }) async {
    return session.db.findById<ArticleRow>(
      id,
      transaction: transaction,
      lockMode: lockMode,
      lockBehavior: lockBehavior,
    );
  }

  /// Inserts all [ArticleRow]s in the list and returns the inserted rows.
  ///
  /// The returned [ArticleRow]s will have their `id` fields set.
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
  Future<List<ArticleRow>> insert(
    _is.DatabaseSession session,
    List<ArticleRow> rows, {
    _is.Transaction? transaction,
    bool ignoreConflicts = false,
    bool noReturn = false,
  }) async {
    return session.db.insert<ArticleRow>(
      rows,
      transaction: transaction,
      ignoreConflicts: ignoreConflicts,
      noReturn: noReturn,
    );
  }

  /// Inserts a single [ArticleRow] and returns the inserted row.
  ///
  /// The returned [ArticleRow] will have its `id` field set.
  Future<ArticleRow> insertRow(
    _is.DatabaseSession session,
    ArticleRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.insertRow<ArticleRow>(row, transaction: transaction);
  }

  /// Upserts all [ArticleRow]s in the list and returns the resulting rows.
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
  /// The returned [ArticleRow]s will have their `id` fields set.
  ///
  /// This is an atomic operation, meaning that if one of the rows fails,
  /// none of the rows will be affected.
  ///
  /// If [noReturn] is set to `true`, the resulting rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ArticleRow>> upsert(
    _is.DatabaseSession session,
    List<ArticleRow> rows, {
    required _is.ColumnSelections<ArticleRowTable> conflictColumns,
    _is.ColumnSelections<ArticleRowTable>? updateColumns,
    _is.WhereExpressionBuilder<ArticleRowTable>? updateWhere,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.upsert<ArticleRow>(
      rows,
      conflictColumns: conflictColumns(ArticleRow.t),
      updateColumns: updateColumns?.call(ArticleRow.t),
      updateWhere: updateWhere?.call(ArticleRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Upserts a single [ArticleRow] and returns the resulting row.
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
  /// The returned [ArticleRow] will have its `id` field set.
  Future<ArticleRow?> upsertRow(
    _is.DatabaseSession session,
    ArticleRow row, {
    required _is.ColumnSelections<ArticleRowTable> conflictColumns,
    _is.ColumnSelections<ArticleRowTable>? updateColumns,
    _is.WhereExpressionBuilder<ArticleRowTable>? updateWhere,
    _is.Transaction? transaction,
  }) async {
    return session.db.upsertRow<ArticleRow>(
      row,
      conflictColumns: conflictColumns(ArticleRow.t),
      updateColumns: updateColumns?.call(ArticleRow.t),
      updateWhere: updateWhere?.call(ArticleRow.t),
      transaction: transaction,
    );
  }

  /// Updates all [ArticleRow]s in the list and returns the updated rows. If
  /// [columns] is provided, only those columns will be updated. Defaults to
  /// all columns.
  /// This is an atomic operation, meaning that if one of the rows fails to
  /// update, none of the rows will be updated.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ArticleRow>> update(
    _is.DatabaseSession session,
    List<ArticleRow> rows, {
    _is.ColumnSelections<ArticleRowTable>? columns,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.update<ArticleRow>(
      rows,
      columns: columns?.call(ArticleRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Updates a single [ArticleRow]. The row needs to have its id set.
  /// Optionally, a list of [columns] can be provided to only update those
  /// columns. Defaults to all columns.
  Future<ArticleRow> updateRow(
    _is.DatabaseSession session,
    ArticleRow row, {
    _is.ColumnSelections<ArticleRowTable>? columns,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateRow<ArticleRow>(
      row,
      columns: columns?.call(ArticleRow.t),
      transaction: transaction,
    );
  }

  /// Updates a single [ArticleRow] by its [id] with the specified [columnValues].
  /// Returns the updated row or null if no row with the given id exists.
  Future<ArticleRow?> updateById(
    _is.DatabaseSession session,
    int id, {
    required _is.ColumnValueListBuilder<ArticleRowUpdateTable> columnValues,
    _is.Transaction? transaction,
  }) async {
    return session.db.updateById<ArticleRow>(
      id,
      columnValues: columnValues(ArticleRow.t.updateTable),
      transaction: transaction,
    );
  }

  /// Updates all [ArticleRow]s matching the [where] expression with the specified [columnValues].
  /// Returns the list of updated rows.
  ///
  /// If [noReturn] is set to `true`, the updated rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ArticleRow>> updateWhere(
    _is.DatabaseSession session, {
    required _is.ColumnValueListBuilder<ArticleRowUpdateTable> columnValues,
    required _is.WhereExpressionBuilder<ArticleRowTable> where,
    int? limit,
    int? offset,
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.updateWhere<ArticleRow>(
      columnValues: columnValues(ArticleRow.t.updateTable),
      where: where(ArticleRow.t),
      limit: limit,
      offset: offset,
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes all [ArticleRow]s in the list and returns the deleted rows.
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
  Future<List<ArticleRow>> delete(
    _is.DatabaseSession session,
    List<ArticleRow> rows, {
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.delete<ArticleRow>(
      rows,
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Deletes a single [ArticleRow].
  Future<ArticleRow> deleteRow(
    _is.DatabaseSession session,
    ArticleRow row, {
    _is.Transaction? transaction,
  }) async {
    return session.db.deleteRow<ArticleRow>(row, transaction: transaction);
  }

  /// Deletes all rows matching the [where] expression.
  ///
  /// To specify the order of the returned rows use [orderBy] or [orderByList]
  /// when sorting by multiple columns.
  ///
  /// If [noReturn] is set to `true`, the deleted rows are not read back from
  /// the database and an empty list is returned. This avoids the overhead of
  /// transferring and deserializing the rows when the result is not needed.
  Future<List<ArticleRow>> deleteWhere(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<ArticleRowTable> where,
    _is.OrderByBuilder<ArticleRowTable>? orderBy,
    _is.OrderByListBuilder<ArticleRowTable>? orderByList,
    _is.Transaction? transaction,
    bool noReturn = false,
  }) async {
    return session.db.deleteWhere<ArticleRow>(
      where: where(ArticleRow.t),
      orderBy: orderBy?.call(ArticleRow.t),
      orderByList: orderByList?.call(ArticleRow.t),
      transaction: transaction,
      noReturn: noReturn,
    );
  }

  /// Counts the number of rows matching the [where] expression. If omitted,
  /// will return the count of all rows in the table.
  Future<int> count(
    _is.DatabaseSession session, {
    _is.WhereExpressionBuilder<ArticleRowTable>? where,
    int? limit,
    _is.Transaction? transaction,
  }) async {
    return session.db.count<ArticleRow>(
      where: where?.call(ArticleRow.t),
      limit: limit,
      transaction: transaction,
    );
  }

  /// Acquires row-level locks on [ArticleRow] rows matching the [where] expression.
  Future<void> lockRows(
    _is.DatabaseSession session, {
    required _is.WhereExpressionBuilder<ArticleRowTable> where,
    required _is.LockMode lockMode,
    required _is.Transaction transaction,
    _is.LockBehavior lockBehavior = _is.LockBehavior.wait,
  }) async {
    return session.db.lockRows<ArticleRow>(
      where: where(ArticleRow.t),
      lockMode: lockMode,
      lockBehavior: lockBehavior,
      transaction: transaction,
    );
  }
}
