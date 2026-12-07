import 'package:atode_core/atode_core.dart';

/// What [LinkStore.save] did.
final class SaveResult {
  const SaveResult({required this.link, required this.created});

  /// The stored link: the new one, or the one that was already there.
  final Link link;

  /// Whether the save added a new entry.
  final bool created;
}

/// Thrown when an operation needs a stored link that does not exist.
final class LinkNotFoundException implements Exception {
  const LinkNotFoundException(this.normalizedUrl);

  /// The duplicate key that has no stored link.
  final String normalizedUrl;

  @override
  String toString() => 'LinkNotFoundException: no link for $normalizedUrl';
}

/// Orders links as [LinkStore.list] returns them: newest `savedAt` first,
/// then by normalized url.
int compareForList(Link a, Link b) {
  final byTime = b.savedAt.compareTo(a.savedAt);
  return byTime != 0 ? byTime : a.normalizedUrl.compareTo(b.normalizedUrl);
}

/// Stores links, one entry for each normalized url.
///
/// Every method is asynchronous, because some stores (for example
/// `chrome.storage.local`) are.
abstract interface class LinkStore {
  /// Saves [link] unless a link with the same normalized url is stored.
  ///
  /// A duplicate leaves the stored link unchanged.
  Future<SaveResult> save(Link link);

  /// Returns stored links, newest first by `savedAt`, then by normalized url.
  ///
  /// Archived links are left out unless [includeArchived] is true. [limit]
  /// caps the count; it must not be negative. The list cannot be changed.
  Future<List<Link>> list({bool includeArchived = false, int? limit});

  /// Returns the link stored for [normalizedUrl], or null.
  Future<Link?> find(String normalizedUrl);

  /// Replaces the stored link that has the normalized url of [link].
  ///
  /// Throws [LinkNotFoundException] when there is none.
  Future<void> update(Link link);

  /// Removes the link stored for [normalizedUrl]. Returns whether one was.
  Future<bool> delete(String normalizedUrl);
}
