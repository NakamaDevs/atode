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
import 'package:serverpod/protocol.dart' as _i2;

import 'links/invalid_list_request.dart' as _i3;
import 'links/invalid_save_request.dart' as _i4;
import 'links/link_data.dart' as _i5;
import 'links/link_page.dart' as _i6;
import 'links/link_row.dart' as _i7;
import 'links/save_outcome.dart' as _i8;

import 'package:atode_server/src/generated/links/save_outcome.dart' as _i9;
import 'package:atode_server/src/generated/links/link_data.dart' as _i10;

export 'links/invalid_list_request.dart';
export 'links/invalid_save_request.dart';
export 'links/link_data.dart';
export 'links/link_page.dart';
export 'links/link_row.dart';
export 'links/save_outcome.dart';

class Protocol extends _i1.SerializationManagerServer {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

  static final List<_i2.TableDefinition> targetTableDefinitions = [
    _i2.TableDefinition(
      name: 'link',
      dartName: 'LinkRow',
      schema: 'public',
      module: 'atode',
      columns: [
        _i2.ColumnDefinition(
          name: 'id',
          columnType: _i2.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'nextval(\'link_id_seq\'::regclass)',
        ),
        _i2.ColumnDefinition(
          name: 'url',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'normalizedUrl',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'title',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _i2.ColumnDefinition(
          name: 'savedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _i2.ColumnDefinition(
          name: 'tags',
          columnType: _i2.ColumnType.json,
          isNullable: false,
          dartType: 'List<String>',
        ),
        _i2.ColumnDefinition(
          name: 'favorite',
          columnType: _i2.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _i2.ColumnDefinition(
          name: 'readAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'archivedAt',
          columnType: _i2.ColumnType.timestampWithoutTimeZone,
          isNullable: true,
          dartType: 'DateTime?',
        ),
        _i2.ColumnDefinition(
          name: 'source',
          columnType: _i2.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _i2.IndexDefinition(
          indexName: 'link_pkey',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'id',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: true,
        ),
        _i2.IndexDefinition(
          indexName: 'link_normalized_url_idx',
          tableSpace: null,
          elements: [
            _i2.IndexElementDefinition(
              type: _i2.IndexElementDefinitionType.column,
              definition: 'normalizedUrl',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    ..._i2.Protocol.targetTableDefinitions,
  ];

  static String? getClassNameFromObjectJson(dynamic data) {
    if (data is! Map) return null;
    final className = data['__className__'] as String?;
    return className;
  }

  @override
  T deserialize<T>(dynamic data, [Type? t]) {
    t ??= T;

    final dataClassName = getClassNameFromObjectJson(data);
    if (dataClassName != null && dataClassName != getClassNameForType(t)) {
      try {
        return deserializeByClassName({
          'className': dataClassName,
          'data': data,
        });
      } on FormatException catch (_) {
        // If the className is not recognized (e.g., older client receiving
        // data with a new subtype), fall back to deserializing without the
        // className, using the expected type T.
      }
    }

    if (t == _i3.InvalidListRequest) {
      return _i3.InvalidListRequest.fromJson(data) as T;
    }
    if (t == _i4.InvalidSaveRequest) {
      return _i4.InvalidSaveRequest.fromJson(data) as T;
    }
    if (t == _i5.LinkData) {
      return _i5.LinkData.fromJson(data) as T;
    }
    if (t == _i6.LinkPage) {
      return _i6.LinkPage.fromJson(data) as T;
    }
    if (t == _i7.LinkRow) {
      return _i7.LinkRow.fromJson(data) as T;
    }
    if (t == _i8.SaveOutcome) {
      return _i8.SaveOutcome.fromJson(data) as T;
    }
    if (t == _i1.getType<_i3.InvalidListRequest?>()) {
      return (data != null ? _i3.InvalidListRequest.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i4.InvalidSaveRequest?>()) {
      return (data != null ? _i4.InvalidSaveRequest.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i5.LinkData?>()) {
      return (data != null ? _i5.LinkData.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i6.LinkPage?>()) {
      return (data != null ? _i6.LinkPage.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i7.LinkRow?>()) {
      return (data != null ? _i7.LinkRow.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i8.SaveOutcome?>()) {
      return (data != null ? _i8.SaveOutcome.fromJson(data) : null) as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_i5.LinkData>) {
      return (data as List).map((e) => deserialize<_i5.LinkData>(e)).toList()
          as T;
    }
    if (t == List<_i9.SaveOutcome>) {
      return (data as List).map((e) => deserialize<_i9.SaveOutcome>(e)).toList()
          as T;
    }
    if (t == List<_i10.LinkData>) {
      return (data as List).map((e) => deserialize<_i10.LinkData>(e)).toList()
          as T;
    }
    try {
      return _i2.Protocol().deserialize<T>(data, t);
    } on _i1.DeserializationTypeNotFoundException catch (_) {}
    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _i3.InvalidListRequest => 'InvalidListRequest',
      _i4.InvalidSaveRequest => 'InvalidSaveRequest',
      _i5.LinkData => 'LinkData',
      _i6.LinkPage => 'LinkPage',
      _i7.LinkRow => 'LinkRow',
      _i8.SaveOutcome => 'SaveOutcome',
      _ => null,
    };
  }

  @override
  String? getClassNameForObject(Object? data) {
    String? className = super.getClassNameForObject(data);
    if (className != null) return className;

    if (data is Map<String, dynamic> && data['__className__'] is String) {
      return (data['__className__'] as String).replaceFirst('atode.', '');
    }

    switch (data) {
      case _i3.InvalidListRequest():
        return 'InvalidListRequest';
      case _i4.InvalidSaveRequest():
        return 'InvalidSaveRequest';
      case _i5.LinkData():
        return 'LinkData';
      case _i6.LinkPage():
        return 'LinkPage';
      case _i7.LinkRow():
        return 'LinkRow';
      case _i8.SaveOutcome():
        return 'SaveOutcome';
    }
    className = _i2.Protocol().getClassNameForObject(data);
    if (className != null) {
      return 'serverpod.$className';
    }
    return null;
  }

  @override
  dynamic deserializeByClassName(Map<String, dynamic> data) {
    var dataClassName = data['className'];
    if (dataClassName is! String) {
      return super.deserializeByClassName(data);
    }
    if (dataClassName == 'InvalidListRequest') {
      return deserialize<_i3.InvalidListRequest>(data['data']);
    }
    if (dataClassName == 'InvalidSaveRequest') {
      return deserialize<_i4.InvalidSaveRequest>(data['data']);
    }
    if (dataClassName == 'LinkData') {
      return deserialize<_i5.LinkData>(data['data']);
    }
    if (dataClassName == 'LinkPage') {
      return deserialize<_i6.LinkPage>(data['data']);
    }
    if (dataClassName == 'LinkRow') {
      return deserialize<_i7.LinkRow>(data['data']);
    }
    if (dataClassName == 'SaveOutcome') {
      return deserialize<_i8.SaveOutcome>(data['data']);
    }
    if (dataClassName.startsWith('serverpod.')) {
      data['className'] = dataClassName.substring(10);
      return _i2.Protocol().deserializeByClassName(data);
    }
    return super.deserializeByClassName(data);
  }

  @override
  _i1.Table? getTableForType(Type t) {
    {
      var table = _i2.Protocol().getTableForType(t);
      if (table != null) {
        return table;
      }
    }
    switch (t) {
      case _i7.LinkRow:
        return _i7.LinkRow.t;
    }
    return null;
  }

  @override
  List<_i2.TableDefinition> getTargetTableDefinitions() =>
      targetTableDefinitions;

  @override
  String getModuleName() => 'atode';

  /// Maps any `Record`s known to this [Protocol] to their JSON representation
  ///
  /// Throws in case the record type is not known.
  ///
  /// This method will return `null` (only) for `null` inputs.
  Map<String, dynamic>? mapRecordToJson(Record? record) {
    if (record == null) {
      return null;
    }
    try {
      return _i2.Protocol().mapRecordToJson(record);
    } catch (_) {}
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
