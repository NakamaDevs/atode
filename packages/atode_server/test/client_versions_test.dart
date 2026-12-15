import 'package:atode_server/src/links/client_versions.dart';
import 'package:test/test.dart';

void main() {
  group('readMinClientVersions', () {
    test('GH77-AC8: an unset or empty variable gives no minimum', () {
      expect(readMinClientVersions({}).isOn, isFalse);
      expect(
        readMinClientVersions({minClientVersionsVariable: ' '}).isOn,
        isFalse,
      );
    });

    test('GH77-AC8: a list of name=version entries gives the minimums', () {
      final versions = readMinClientVersions({
        minClientVersionsVariable: 'chrome-extension=0.12.0, mobile=1.2.3',
      });
      expect(versions.isOn, isTrue);
      expect(versions.minimums, {
        'chrome-extension': '0.12.0',
        'mobile': '1.2.3',
      });
    });

    test('GH77-AC8: a bad value stops with an error that names the '
        'variable', () {
      for (final value in [
        'mobile',
        'mobile=1.2',
        'Mobile=1.2.3',
        'mobile=1.2.3,mobile=1.2.4',
        'mobile=1.2.x',
        '=1.2.3',
      ]) {
        expect(
          () => readMinClientVersions({minClientVersionsVariable: value}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains(minClientVersionsVariable),
            ),
          ),
          reason: value,
        );
      }
    });
  });

  group('ClientVersions.refusal', () {
    final versions = ClientVersions({'mobile': '0.10.0', 'cli': '1.0.0'});

    test('GH77-AC9: with no minimum, every build passes, also none', () {
      final off = ClientVersions(const {});
      expect(off.refusal(null), isNull);
      expect(off.refusal('mobile/0.0.1'), isNull);
      expect(off.refusal('not a build'), isNull);
    });

    test('GH77-AC10: a call with no build is refused', () {
      final refusal = versions.refusal(null)!;
      expect(refusal.message, contains('Update Atode'));
      expect(refusal.minimumVersion, isNull);
    });

    test('GH77-AC10: a build that is not <name>/<version> is refused', () {
      for (final build in [
        '',
        'mobile',
        'mobile/1',
        'mobile/1.2.3/4',
        '/1.2.3',
        'MOBILE/1.2.3',
        'mobile/01.2.3',
      ]) {
        expect(versions.refusal(build), isNotNull, reason: build);
      }
      expect(versions.refusal('m' * 33 + '/1.2.3'), isNotNull);
    });

    test('GH77-AC11: a build below the minimum of its name is refused with '
        'that minimum', () {
      for (final build in [
        'mobile/0.9.9',
        'mobile/0.9.12',
        'mobile/0.10.0-beta.1',
        'cli/0.99.99',
      ]) {
        final refusal = versions.refusal(build);
        expect(refusal, isNotNull, reason: build);
        expect(refusal!.message, contains('Update Atode'));
      }
      expect(versions.refusal('mobile/0.9.9')!.minimumVersion, '0.10.0');
      expect(versions.refusal('mobile/0.9.9')!.message, contains('0.10.0'));
    });

    test('GH77-AC11: a build at or above the minimum passes; the numbers '
        'compare as numbers', () {
      for (final build in [
        'mobile/0.10.0',
        'mobile/0.10.0+7',
        'mobile/0.11.0-beta.1',
        'mobile/1.0.0',
        'cli/1.0.0',
        'cli/10.0.0',
      ]) {
        expect(versions.refusal(build), isNull, reason: build);
      }
    });

    test('GH77-AC12: a build with a name that has no minimum passes', () {
      expect(versions.refusal('smoke/0.0.1'), isNull);
    });
  });
}
