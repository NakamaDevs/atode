import 'package:atode_cli/atode_cli.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // GH59-AC3: the sign-in is a login Keychain item of this service, with the
  // profile name as the account. It does not come from the app ID, so the
  // new ID com.nakamadevs.atode.desktop keeps the sign-in of 0.2.0. A new
  // service name would lose it, for the CLI too.
  test('GH59-AC3 the Keychain service does not change with the app ID', () {
    expect(vaultService, 'dev.nakamadevs.atode');
    expect(MacKeychainVault().service, vaultService);
    expect(SecretToolVault().service, vaultService);
  });
}
