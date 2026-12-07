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

import 'package:serverpod_client/serverpod_client.dart' as _i1;

import 'links/invalid_list_request.dart' as _i2;
import 'links/invalid_save_request.dart' as _i3;
import 'links/link_data.dart' as _i4;
import 'links/link_page.dart' as _i5;
import 'links/save_outcome.dart' as _i6;

import 'package:atode_client/src/protocol/links/save_outcome.dart' as _i7;
import 'package:atode_client/src/protocol/links/link_data.dart' as _i8;

export 'links/invalid_list_request.dart';
export 'links/invalid_save_request.dart';
export 'links/link_data.dart';
export 'links/link_page.dart';
export 'links/save_outcome.dart';
export 'client.dart';

class Protocol extends _i1.SerializationManager {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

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

    if (t == _i2.InvalidListRequest) {
      return _i2.InvalidListRequest.fromJson(data) as T;
    }
    if (t == _i3.InvalidSaveRequest) {
      return _i3.InvalidSaveRequest.fromJson(data) as T;
    }
    if (t == _i4.LinkData) {
      return _i4.LinkData.fromJson(data) as T;
    }
    if (t == _i5.LinkPage) {
      return _i5.LinkPage.fromJson(data) as T;
    }
    if (t == _i6.SaveOutcome) {
      return _i6.SaveOutcome.fromJson(data) as T;
    }
    if (t == _i1.getType<_i2.InvalidListRequest?>()) {
      return (data != null ? _i2.InvalidListRequest.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i3.InvalidSaveRequest?>()) {
      return (data != null ? _i3.InvalidSaveRequest.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i4.LinkData?>()) {
      return (data != null ? _i4.LinkData.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i5.LinkPage?>()) {
      return (data != null ? _i5.LinkPage.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i6.SaveOutcome?>()) {
      return (data != null ? _i6.SaveOutcome.fromJson(data) : null) as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_i4.LinkData>) {
      return (data as List).map((e) => deserialize<_i4.LinkData>(e)).toList()
          as T;
    }
    if (t == List<_i7.SaveOutcome>) {
      return (data as List).map((e) => deserialize<_i7.SaveOutcome>(e)).toList()
          as T;
    }
    if (t == List<_i8.LinkData>) {
      return (data as List).map((e) => deserialize<_i8.LinkData>(e)).toList()
          as T;
    }
    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _i2.InvalidListRequest => 'InvalidListRequest',
      _i3.InvalidSaveRequest => 'InvalidSaveRequest',
      _i4.LinkData => 'LinkData',
      _i5.LinkPage => 'LinkPage',
      _i6.SaveOutcome => 'SaveOutcome',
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
      case _i2.InvalidListRequest():
        return 'InvalidListRequest';
      case _i3.InvalidSaveRequest():
        return 'InvalidSaveRequest';
      case _i4.LinkData():
        return 'LinkData';
      case _i5.LinkPage():
        return 'LinkPage';
      case _i6.SaveOutcome():
        return 'SaveOutcome';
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
      return deserialize<_i2.InvalidListRequest>(data['data']);
    }
    if (dataClassName == 'InvalidSaveRequest') {
      return deserialize<_i3.InvalidSaveRequest>(data['data']);
    }
    if (dataClassName == 'LinkData') {
      return deserialize<_i4.LinkData>(data['data']);
    }
    if (dataClassName == 'LinkPage') {
      return deserialize<_i5.LinkPage>(data['data']);
    }
    if (dataClassName == 'SaveOutcome') {
      return deserialize<_i6.SaveOutcome>(data['data']);
    }
    return super.deserializeByClassName(data);
  }

  /// Maps any `Record`s known to this [Protocol] to their JSON representation
  ///
  /// Throws in case the record type is not known.
  ///
  /// This method will return `null` (only) for `null` inputs.
  Map<String, dynamic>? mapRecordToJson(Record? record) {
    if (record == null) {
      return null;
    }
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
