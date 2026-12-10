import 'package:atode_admin/src/address.dart';
import 'package:test/test.dart';

void main() {
  test('GH13-AC15: the signin query leaves the address', () {
    expect(withoutSignIn('/', '?signin=not-admin', ''), '/');
    expect(withoutSignIn('/', '?a=1&signin=failed', '#x'), '/?a=1#x');
    expect(withoutSignIn('/', '', ''), isNull);
    expect(withoutSignIn('/', '?a=1', ''), isNull);
  });
}
