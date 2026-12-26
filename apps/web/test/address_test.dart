@TestOn('vm')
library;

import 'package:atode_web/src/address.dart';
import 'package:test/test.dart';

void main() {
  group('withoutSignIn', () {
    test(
      'GH133-AC9 drops encoded callbacks without losing a malformed filter',
      () {
        expect(
          withoutSignIn(
            '/',
            '?q=%FE&sign%69n=failed&github=linked&tag=one&tag=two',
            '#sessions',
          ),
          '/?q=%FE&tag=one&tag=two#sessions',
        );
      },
    );
    test('GH43-AC3: drops the signin query', () {
      expect(withoutSignIn('/', '?signin=failed', ''), '/');
    });

    test('GH43-AC3: keeps other query parameters and the fragment', () {
      expect(
        withoutSignIn('/', '?a=1&signin=not-invited&b=2', '#top'),
        '/?a=1&b=2#top',
      );
    });

    test('GH53-AC16: drops the github query', () {
      expect(withoutSignIn('/', '?github=linked', ''), '/');
    });

    test('GH43-AC3: returns null when there is no signin query', () {
      expect(withoutSignIn('/', '', ''), isNull);
      expect(withoutSignIn('/', '?a=1', ''), isNull);
    });
  });
}
