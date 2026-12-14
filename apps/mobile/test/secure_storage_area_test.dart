import 'package:atode_mobile/src/secure_storage_area.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('V2-AC15 keeps JSON values in the secure store', () async {
    final area = SecureStorageArea();
    expect(await area.get('atode.settings.v1'), isNull);
    await area.set('atode.settings.v1', {
      'serverUrl': 'http://localhost:8080/',
      'token': 'synthetic-token-0123456789-abcdefghij',
    });
    expect(await area.get('atode.settings.v1'), {
      'serverUrl': 'http://localhost:8080/',
      'token': 'synthetic-token-0123456789-abcdefghij',
    });
    await area.remove('atode.settings.v1');
    expect(await area.get('atode.settings.v1'), isNull);
  });

  test('an unreadable value reads as missing', () async {
    FlutterSecureStorage.setMockInitialValues({'atode.access.v1': '{not json'});
    expect(await SecureStorageArea().get('atode.access.v1'), isNull);
  });
}
