import 'package:atode_client/atode_client.dart';
import 'package:test/test.dart';

void main() {
  test('M4-AC12: ApiTokenAuth sends the token as a bearer token', () async {
    expect(await ApiTokenAuth('abc').authHeaderValue, 'Bearer abc');
    expect(await ApiTokenAuth(null).authHeaderValue, isNull);
  });
}
