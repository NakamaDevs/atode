import 'package:atode_core/atode_core.dart';

import 'keyed_link_store.dart';
import 'link_match.dart';
import 'paged_link_store.dart';

/// The sessions of the local copy (GH-126).
extension SessionLinks on KeyedLinkStore {
  /// The links of [view] that have the tag [tag], in list order.
  Future<LinkSnapshot> tagged(String tag, {LinkView view = LinkView.all}) =>
      matching(view, TagMatch((other) => other == tag));

  /// Every session, newest first. It decodes only the links of a session.
  Future<List<SavedSession>> sessions() async {
    final found = await matching(LinkView.all, const TagMatch(isSessionTag));
    return sessionsOf((await found.read(0, found.length)).nonNulls);
  }
}
