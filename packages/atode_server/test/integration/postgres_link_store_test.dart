@TestOn('vm')
library;

import 'package:atode_server/src/generated/protocol.dart';
import 'package:atode_server/src/links/postgres_link_store.dart';
import 'package:atode_sync_testing/link_store_contract.dart';
import 'package:test/test.dart';

import 'test_tools/serverpod_test_tools.dart';

void main() {
  // M2-AC13 overlaps transactions, which serverpod_test allows only with
  // rollbacks off. So each store starts from an emptied table instead.
  withServerpod(
    'M4-AC14: PostgresLinkStore',
    rollbackDatabase: RollbackDatabase.disabled,
    (sessionBuilder, endpoints) {
      tearDownAll(() async {
        await LinkRow.db.deleteWhere(
          sessionBuilder.build(),
          where: (t) => t.id.notEquals(null),
        );
      });

      linkStoreContract(() async {
        final session = sessionBuilder.build();
        await LinkRow.db.deleteWhere(
          session,
          where: (t) => t.id.notEquals(null),
        );
        return PostgresLinkStore(session);
      });
    },
  );
}
