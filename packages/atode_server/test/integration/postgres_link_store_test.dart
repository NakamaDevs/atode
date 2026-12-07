@TestOn('vm')
library;

import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:atode_sync_testing/link_store_contract.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

void main() {
  withServerpod('M4-AC14: PostgresLinkStore', (sessionBuilder, endpoints) {
    linkStoreContract(() async => PostgresLinkStore(sessionBuilder.build()));
  });
}
