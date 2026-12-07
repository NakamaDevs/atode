@TestOn('vm')
library;

import 'package:atode_server/src/generated/endpoints.dart';
import 'package:atode_server/src/generated/protocol.dart';
import 'package:test/test.dart';

void main() {
  test('the generated protocol and endpoints build', () {
    expect(Protocol().getModuleName(), 'atode');
    expect(Endpoints().connectors, isA<Map<String, Object?>>());
  });
}
