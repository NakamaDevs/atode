import 'package:atode_sync/atode_sync.dart';
import 'package:test/test.dart';

import 'package:atode_sync_testing/link_store_contract.dart';

void main() {
  group('InMemoryLinkStore', () {
    linkStoreContract(() async => InMemoryLinkStore());
  });
}
