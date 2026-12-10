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

import 'accounts/account_info.dart' as _i2;
import 'accounts/client_info.dart' as _i3;
import 'accounts/device_tokens.dart' as _i4;
import 'accounts/invalid_client_request.dart' as _i5;
import 'accounts/new_client_token.dart' as _i6;
import 'accounts/token_not_traded.dart' as _i7;
import 'links/change_page.dart' as _i8;
import 'links/invalid_list_request.dart' as _i9;
import 'links/invalid_save_request.dart' as _i10;
import 'links/invalid_update_request.dart' as _i11;
import 'links/link_data.dart' as _i12;
import 'links/link_page.dart' as _i13;
import 'links/link_quota_exceeded.dart' as _i14;
import 'links/link_state_data.dart' as _i15;
import 'links/save_outcome.dart' as _i16;
import 'passkeys/invalid_passkey_request.dart' as _i17;
import 'passkeys/passkey_info.dart' as _i18;

import 'package:atode_client/src/protocol/passkeys/passkey_info.dart' as _i19;
import 'package:atode_client/src/protocol/links/link_data.dart' as _i20;
import 'package:atode_client/src/protocol/accounts/client_info.dart' as _i21;
import 'package:atode_client/src/protocol/links/save_outcome.dart' as _i22;
import 'package:atode_client/src/protocol/links/link_state_data.dart' as _i23;

export 'accounts/account_info.dart';
export 'accounts/client_info.dart';
export 'accounts/device_tokens.dart';
export 'accounts/invalid_client_request.dart';
export 'accounts/new_client_token.dart';
export 'accounts/token_not_traded.dart';
export 'links/change_page.dart';
export 'links/invalid_list_request.dart';
export 'links/invalid_save_request.dart';
export 'links/invalid_update_request.dart';
export 'links/link_data.dart';
export 'links/link_page.dart';
export 'links/link_quota_exceeded.dart';
export 'links/link_state_data.dart';
export 'links/save_outcome.dart';
export 'passkeys/invalid_passkey_request.dart';
export 'passkeys/passkey_info.dart';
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

    if (t == _i2.AccountInfo) {
      return _i2.AccountInfo.fromJson(data) as T;
    }
    if (t == _i3.ClientInfo) {
      return _i3.ClientInfo.fromJson(data) as T;
    }
    if (t == _i4.DeviceTokens) {
      return _i4.DeviceTokens.fromJson(data) as T;
    }
    if (t == _i5.InvalidClientRequest) {
      return _i5.InvalidClientRequest.fromJson(data) as T;
    }
    if (t == _i6.NewClientToken) {
      return _i6.NewClientToken.fromJson(data) as T;
    }
    if (t == _i7.TokenNotTraded) {
      return _i7.TokenNotTraded.fromJson(data) as T;
    }
    if (t == _i8.ChangePage) {
      return _i8.ChangePage.fromJson(data) as T;
    }
    if (t == _i9.InvalidListRequest) {
      return _i9.InvalidListRequest.fromJson(data) as T;
    }
    if (t == _i10.InvalidSaveRequest) {
      return _i10.InvalidSaveRequest.fromJson(data) as T;
    }
    if (t == _i11.InvalidUpdateRequest) {
      return _i11.InvalidUpdateRequest.fromJson(data) as T;
    }
    if (t == _i12.LinkData) {
      return _i12.LinkData.fromJson(data) as T;
    }
    if (t == _i13.LinkPage) {
      return _i13.LinkPage.fromJson(data) as T;
    }
    if (t == _i14.LinkQuotaExceeded) {
      return _i14.LinkQuotaExceeded.fromJson(data) as T;
    }
    if (t == _i15.LinkStateData) {
      return _i15.LinkStateData.fromJson(data) as T;
    }
    if (t == _i16.SaveOutcome) {
      return _i16.SaveOutcome.fromJson(data) as T;
    }
    if (t == _i17.InvalidPasskeyRequest) {
      return _i17.InvalidPasskeyRequest.fromJson(data) as T;
    }
    if (t == _i18.PasskeyInfo) {
      return _i18.PasskeyInfo.fromJson(data) as T;
    }
    if (t == _i1.getType<_i2.AccountInfo?>()) {
      return (data != null ? _i2.AccountInfo.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i3.ClientInfo?>()) {
      return (data != null ? _i3.ClientInfo.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i4.DeviceTokens?>()) {
      return (data != null ? _i4.DeviceTokens.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i5.InvalidClientRequest?>()) {
      return (data != null ? _i5.InvalidClientRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i6.NewClientToken?>()) {
      return (data != null ? _i6.NewClientToken.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i7.TokenNotTraded?>()) {
      return (data != null ? _i7.TokenNotTraded.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i8.ChangePage?>()) {
      return (data != null ? _i8.ChangePage.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i9.InvalidListRequest?>()) {
      return (data != null ? _i9.InvalidListRequest.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i10.InvalidSaveRequest?>()) {
      return (data != null ? _i10.InvalidSaveRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i11.InvalidUpdateRequest?>()) {
      return (data != null ? _i11.InvalidUpdateRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i12.LinkData?>()) {
      return (data != null ? _i12.LinkData.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i13.LinkPage?>()) {
      return (data != null ? _i13.LinkPage.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i14.LinkQuotaExceeded?>()) {
      return (data != null ? _i14.LinkQuotaExceeded.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i15.LinkStateData?>()) {
      return (data != null ? _i15.LinkStateData.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i16.SaveOutcome?>()) {
      return (data != null ? _i16.SaveOutcome.fromJson(data) : null) as T;
    }
    if (t == _i1.getType<_i17.InvalidPasskeyRequest?>()) {
      return (data != null ? _i17.InvalidPasskeyRequest.fromJson(data) : null)
          as T;
    }
    if (t == _i1.getType<_i18.PasskeyInfo?>()) {
      return (data != null ? _i18.PasskeyInfo.fromJson(data) : null) as T;
    }
    if (t == List<_i15.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_i15.LinkStateData>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_i12.LinkData>) {
      return (data as List).map((e) => deserialize<_i12.LinkData>(e)).toList()
          as T;
    }
    if (t == List<_i19.PasskeyInfo>) {
      return (data as List)
              .map((e) => deserialize<_i19.PasskeyInfo>(e))
              .toList()
          as T;
    }
    if (t == List<_i20.LinkData>) {
      return (data as List).map((e) => deserialize<_i20.LinkData>(e)).toList()
          as T;
    }
    if (t == List<_i21.ClientInfo>) {
      return (data as List).map((e) => deserialize<_i21.ClientInfo>(e)).toList()
          as T;
    }
    if (t == List<_i22.SaveOutcome>) {
      return (data as List)
              .map((e) => deserialize<_i22.SaveOutcome>(e))
              .toList()
          as T;
    }
    if (t == List<_i23.LinkStateData>) {
      return (data as List)
              .map((e) => deserialize<_i23.LinkStateData>(e))
              .toList()
          as T;
    }
    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _i2.AccountInfo => 'AccountInfo',
      _i3.ClientInfo => 'ClientInfo',
      _i4.DeviceTokens => 'DeviceTokens',
      _i5.InvalidClientRequest => 'InvalidClientRequest',
      _i6.NewClientToken => 'NewClientToken',
      _i7.TokenNotTraded => 'TokenNotTraded',
      _i8.ChangePage => 'ChangePage',
      _i9.InvalidListRequest => 'InvalidListRequest',
      _i10.InvalidSaveRequest => 'InvalidSaveRequest',
      _i11.InvalidUpdateRequest => 'InvalidUpdateRequest',
      _i12.LinkData => 'LinkData',
      _i13.LinkPage => 'LinkPage',
      _i14.LinkQuotaExceeded => 'LinkQuotaExceeded',
      _i15.LinkStateData => 'LinkStateData',
      _i16.SaveOutcome => 'SaveOutcome',
      _i17.InvalidPasskeyRequest => 'InvalidPasskeyRequest',
      _i18.PasskeyInfo => 'PasskeyInfo',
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
      case _i2.AccountInfo():
        return 'AccountInfo';
      case _i3.ClientInfo():
        return 'ClientInfo';
      case _i4.DeviceTokens():
        return 'DeviceTokens';
      case _i5.InvalidClientRequest():
        return 'InvalidClientRequest';
      case _i6.NewClientToken():
        return 'NewClientToken';
      case _i7.TokenNotTraded():
        return 'TokenNotTraded';
      case _i8.ChangePage():
        return 'ChangePage';
      case _i9.InvalidListRequest():
        return 'InvalidListRequest';
      case _i10.InvalidSaveRequest():
        return 'InvalidSaveRequest';
      case _i11.InvalidUpdateRequest():
        return 'InvalidUpdateRequest';
      case _i12.LinkData():
        return 'LinkData';
      case _i13.LinkPage():
        return 'LinkPage';
      case _i14.LinkQuotaExceeded():
        return 'LinkQuotaExceeded';
      case _i15.LinkStateData():
        return 'LinkStateData';
      case _i16.SaveOutcome():
        return 'SaveOutcome';
      case _i17.InvalidPasskeyRequest():
        return 'InvalidPasskeyRequest';
      case _i18.PasskeyInfo():
        return 'PasskeyInfo';
    }
    return null;
  }

  @override
  dynamic deserializeByClassName(Map<String, dynamic> data) {
    var dataClassName = data['className'];
    if (dataClassName is! String) {
      return super.deserializeByClassName(data);
    }
    if (dataClassName == 'AccountInfo') {
      return deserialize<_i2.AccountInfo>(data['data']);
    }
    if (dataClassName == 'ClientInfo') {
      return deserialize<_i3.ClientInfo>(data['data']);
    }
    if (dataClassName == 'DeviceTokens') {
      return deserialize<_i4.DeviceTokens>(data['data']);
    }
    if (dataClassName == 'InvalidClientRequest') {
      return deserialize<_i5.InvalidClientRequest>(data['data']);
    }
    if (dataClassName == 'NewClientToken') {
      return deserialize<_i6.NewClientToken>(data['data']);
    }
    if (dataClassName == 'TokenNotTraded') {
      return deserialize<_i7.TokenNotTraded>(data['data']);
    }
    if (dataClassName == 'ChangePage') {
      return deserialize<_i8.ChangePage>(data['data']);
    }
    if (dataClassName == 'InvalidListRequest') {
      return deserialize<_i9.InvalidListRequest>(data['data']);
    }
    if (dataClassName == 'InvalidSaveRequest') {
      return deserialize<_i10.InvalidSaveRequest>(data['data']);
    }
    if (dataClassName == 'InvalidUpdateRequest') {
      return deserialize<_i11.InvalidUpdateRequest>(data['data']);
    }
    if (dataClassName == 'LinkData') {
      return deserialize<_i12.LinkData>(data['data']);
    }
    if (dataClassName == 'LinkPage') {
      return deserialize<_i13.LinkPage>(data['data']);
    }
    if (dataClassName == 'LinkQuotaExceeded') {
      return deserialize<_i14.LinkQuotaExceeded>(data['data']);
    }
    if (dataClassName == 'LinkStateData') {
      return deserialize<_i15.LinkStateData>(data['data']);
    }
    if (dataClassName == 'SaveOutcome') {
      return deserialize<_i16.SaveOutcome>(data['data']);
    }
    if (dataClassName == 'InvalidPasskeyRequest') {
      return deserialize<_i17.InvalidPasskeyRequest>(data['data']);
    }
    if (dataClassName == 'PasskeyInfo') {
      return deserialize<_i18.PasskeyInfo>(data['data']);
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
