import 'package:serverpod/serverpod.dart';

import '../generated/protocol.dart';

/// Saves links and reads the list feed.
class LinkEndpoint extends Endpoint {
  /// Saves [links] and returns one outcome for each, in request order.
  Future<List<SaveOutcome>> save(Session session, List<LinkData> links) {
    throw UnimplementedError('save');
  }

  /// Returns the links stored after [cursor], oldest first, at most [limit].
  Future<LinkPage> list(Session session, String? cursor, int limit) {
    throw UnimplementedError('list');
  }
}
