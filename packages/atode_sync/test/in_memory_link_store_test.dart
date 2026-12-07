import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'link_store_contract.dart';

void main() {
  group('InMemoryLinkStore', () {
    linkStoreContract(() async => InMemoryLinkStore());
  });
}
