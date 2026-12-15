import 'package:atode_client/atode_client.dart' show MemoryCredentialStore;
import 'package:atode_local/atode_local.dart';
import 'package:atode_mobile/src/server_connection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GH77-AC62 the phone app leaves the GoodLinks data out', () {
    final opened = openServerpodBackend(
      SyncSettings.parse(
        serverUrl: 'http://localhost:8190',
        token: 'a-token-that-has-thirty-two-char',
      ),
      MemoryCredentialStore(),
    );
    addTearDown(opened.close);
    expect(opened.backend.omitNamespaces, {'goodlinks'});
  });
}
