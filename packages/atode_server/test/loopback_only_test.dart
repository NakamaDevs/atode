import 'package:atode_server/src/web/loopback_only.dart';
import 'package:serverpod/serverpod.dart' show IPAddress;
import 'package:test/test.dart';

void main() {
  group(
    'GH48-AC14: only this computer reaches a server with a stub GitHub',
    () {
      test('loopback addresses pass', () {
        for (final address in [
          '127.0.0.1',
          '127.10.0.3',
          '::1',
          '::ffff:7f00:1', // ::ffff:127.0.0.1
        ]) {
          expect(
            isLoopbackAddress(IPAddress.parse(address)),
            isTrue,
            reason: address,
          );
        }
      });

      test('other addresses do not pass', () {
        for (final address in [
          '192.168.1.5',
          '10.0.0.1',
          '::',
          '::ffff:a00:1', // ::ffff:10.0.0.1
          'fe80::1',
          '2001:db8::1',
        ]) {
          expect(
            isLoopbackAddress(IPAddress.parse(address)),
            isFalse,
            reason: address,
          );
        }
      });

      test('a stub GitHub URL turns the rule on', () {
        expect(usesStubGitHub(const {}), isFalse);
        expect(usesStubGitHub(const {'ATODE_GITHUB_WEB_URL': ' '}), isFalse);
        expect(
          usesStubGitHub(const {'ATODE_GITHUB_WEB_URL': 'http://127.0.0.1:1'}),
          isTrue,
        );
        expect(
          usesStubGitHub(const {'ATODE_GITHUB_API_URL': 'http://127.0.0.1:1'}),
          isTrue,
        );
      });
    },
  );
}
