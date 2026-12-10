import 'package:atode_core/atode_core.dart';

/// Which saved links `list_links` returns.
enum LinkFilter {
  /// Every link that is not archived.
  saved,
  unread,
  read,
  archived;

  bool matches(Link link) => switch (this) {
    saved => !link.isArchived,
    unread => !link.isArchived && !link.isRead,
    read => !link.isArchived && link.isRead,
    archived => link.isArchived,
  };
}

/// The state that `set_link_state` gives to a link.
enum LinkChange { read, unread, archived }

/// The result of [LinkPort.save].
typedef PortSaved = ({Link link, bool created});

/// The port cannot work now, for example because nobody is signed in.
/// [message] goes to the MCP client as it is, so it says what the person
/// must do, and it never holds a secret.
final class PortNotReadyException implements Exception {
  const PortNotReadyException(this.message);

  final String message;

  @override
  String toString() => 'PortNotReadyException';
}

/// No saved link matches a ref or a URL.
final class PortNoSuchLinkException implements Exception {
  const PortNoSuchLinkException();

  @override
  String toString() => 'PortNoSuchLinkException';
}

/// More than one saved link matches a ref.
final class PortLinkNotUniqueException implements Exception {
  PortLinkNotUniqueException(Iterable<Link> matches)
    : matches = List.unmodifiable(matches);

  final List<Link> matches;

  @override
  String toString() => 'PortLinkNotUniqueException';
}

/// What the MCP tools need from the links of one account.
///
/// A method throws only [PortNotReadyException], [PortNoSuchLinkException],
/// [PortLinkNotUniqueException], or, from [save], [FormatException] for a
/// URL that is not http or https. The tools show only the type of any other
/// error.
abstract interface class LinkPort {
  /// Completes when the port can work.
  ///
  /// Throws [PortNotReadyException] when it cannot.
  Future<void> ready();

  /// The short name of [link], which [find] takes back.
  String refOf(Link link);

  /// Gets the changes of other clients, when the port keeps a copy. It
  /// never throws for a network or server error.
  Future<void> refresh();

  /// Sends a change that the port keeps in a queue, and says how that went:
  /// `synced`, `waits`, `refused`, or `failed`. Null when the port has no
  /// queue. It never throws for a network or server error.
  Future<String?> syncAfterWrite();

  /// Saves [url]. A URL that is saved already comes back with
  /// `created: false`.
  Future<PortSaved> save(String url, {String title = ''});

  /// The links with every word of [query] in the title or the URL, newest
  /// first.
  Future<List<Link>> search(
    String query, {
    required int limit,
    required bool includeArchived,
  });

  /// The links that [filter] matches, newest first.
  Future<List<Link>> list(LinkFilter filter, {required int limit});

  /// The one link that [refOrUrl] names.
  Future<Link> find(String refOrUrl);

  /// Gives the link that [refOrUrl] names the state [change].
  Future<Link> setState(String refOrUrl, LinkChange change);
}
