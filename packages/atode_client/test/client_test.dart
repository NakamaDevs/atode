import 'package:atode_client/atode_client.dart';
import 'package:test/test.dart';

void main() {
  test('the generated client builds for a server url', () {
    final client = Client('http://localhost:8190/');
    addTearDown(client.close);
    expect(client.host, 'http://localhost:8190/');
  });
}
