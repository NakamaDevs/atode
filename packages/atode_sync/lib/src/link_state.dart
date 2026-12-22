import 'package:atode_core/atode_core.dart';

/// The sync state of one link (M11): the link, the time of the last change
/// of each field that can change (its clock), and when it was deleted.
///
/// A state with [deletedAt] is a tombstone. It keeps the last values of the
/// link, so it still has the url. Every time is in UTC. Instances are
/// immutable.
final class LinkState {
  /// Throws [ArgumentError] when a clock or [deletedAt] is before the
  /// link's `savedAt`.
  LinkState({
    required this.link,
    required DateTime readChangedAt,
    required DateTime archivedChangedAt,
    required DateTime tagsChangedAt,
    required DateTime favoriteChangedAt,
    DateTime? attributesChangedAt,
    DateTime? deletedAt,
  }) : readChangedAt = _notBeforeSave(link, readChangedAt, 'readChangedAt'),
       archivedChangedAt = _notBeforeSave(
         link,
         archivedChangedAt,
         'archivedChangedAt',
       ),
       tagsChangedAt = _notBeforeSave(link, tagsChangedAt, 'tagsChangedAt'),
       favoriteChangedAt = _notBeforeSave(
         link,
         favoriteChangedAt,
         'favoriteChangedAt',
       ),
       attributesChangedAt = _notBeforeSave(
         link,
         attributesChangedAt ?? link.savedAt,
         'attributesChangedAt',
       ),
       deletedAt = deletedAt == null
           ? null
           : _notBeforeSave(link, deletedAt, 'deletedAt');

  /// The state of a link that was just saved: every clock is its `savedAt`.
  LinkState.created(Link link)
    : this(
        link: link,
        readChangedAt: link.savedAt,
        archivedChangedAt: link.savedAt,
        tagsChangedAt: link.savedAt,
        favoriteChangedAt: link.savedAt,
      );

  /// The link, as it was last changed. A tombstone keeps it too.
  final Link link;

  /// When `readAt` last changed.
  final DateTime readChangedAt;

  /// When `archivedAt` last changed.
  final DateTime archivedChangedAt;

  /// When `tags` last changed.
  final DateTime tagsChangedAt;

  /// When `favorite` last changed.
  final DateTime favoriteChangedAt;

  /// When `customAttributes` last changed (GH-41). A state from a client
  /// that does not know the field has the link's `savedAt` here.
  final DateTime attributesChangedAt;

  /// When the link was deleted, or null for a live link.
  final DateTime? deletedAt;

  /// Whether this state is a tombstone.
  bool get isDeleted => deletedAt != null;

  /// The normalized url, the key of the link.
  String get key => link.normalizedUrl;

  /// Returns a copy with the given fields replaced. Pass [clearDeletedAt]
  /// to make the copy live.
  LinkState copyWith({
    Link? link,
    DateTime? readChangedAt,
    DateTime? archivedChangedAt,
    DateTime? tagsChangedAt,
    DateTime? favoriteChangedAt,
    DateTime? attributesChangedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) => LinkState(
    link: link ?? this.link,
    readChangedAt: readChangedAt ?? this.readChangedAt,
    archivedChangedAt: archivedChangedAt ?? this.archivedChangedAt,
    tagsChangedAt: tagsChangedAt ?? this.tagsChangedAt,
    favoriteChangedAt: favoriteChangedAt ?? this.favoriteChangedAt,
    attributesChangedAt: attributesChangedAt ?? this.attributesChangedAt,
    deletedAt: clearDeletedAt ? null : deletedAt ?? this.deletedAt,
  );

  /// Returns a copy where every time later than [now] plus [slack] is
  /// [now] (M11-AC8), so a client with a fast clock cannot win every later
  /// merge.
  LinkState clampTo(DateTime now, {required Duration slack}) {
    final limit = now.toUtc().add(slack);
    final saved = link.savedAt.isAfter(limit) ? now.toUtc() : link.savedAt;
    // A savedAt inside the slack can be after now, so a clamped time never
    // goes before it.
    DateTime clamp(DateTime time) => !time.isAfter(limit)
        ? time
        : now.toUtc().isBefore(saved)
        ? saved
        : now.toUtc();
    final deleted = deletedAt;
    return LinkState(
      link: link.copyWith(savedAt: saved),
      readChangedAt: clamp(readChangedAt),
      archivedChangedAt: clamp(archivedChangedAt),
      tagsChangedAt: clamp(tagsChangedAt),
      favoriteChangedAt: clamp(favoriteChangedAt),
      attributesChangedAt: clamp(attributesChangedAt),
      deletedAt: deleted == null ? null : clamp(deleted),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LinkState &&
      other.link == link &&
      other.readChangedAt == readChangedAt &&
      other.archivedChangedAt == archivedChangedAt &&
      other.tagsChangedAt == tagsChangedAt &&
      other.favoriteChangedAt == favoriteChangedAt &&
      other.attributesChangedAt == attributesChangedAt &&
      other.deletedAt == deletedAt;

  @override
  int get hashCode => Object.hash(
    link,
    readChangedAt,
    archivedChangedAt,
    tagsChangedAt,
    favoriteChangedAt,
    attributesChangedAt,
    deletedAt,
  );

  @override
  String toString() =>
      'LinkState($key${isDeleted ? ', deleted at $deletedAt' : ''})';
}

DateTime _notBeforeSave(Link link, DateTime time, String name) {
  final utc = time.toUtc();
  if (utc.isBefore(link.savedAt)) {
    throw ArgumentError.value(utc, name, 'is before the link was saved');
  }
  return utc;
}

/// Merges two states of one link: the [stored] one and an [incoming] one
/// (M11-AC1 to M11-AC3). The server and every client use this one rule.
///
/// - When one state is a tombstone and the other was saved after the
///   delete, the user saved the link again: the later save wins whole.
/// - Otherwise, for each field the value with the later clock wins. Equal
///   clocks pick a value by a fixed order, so the merge order does not
///   matter. An empty field that never changed since its own save always
///   loses, so a second save of a link clears nothing (GH-111). The url, title, `savedAt`, and source come from the first
///   save. The later `deletedAt` wins, and a delete beats every change.
///
/// Throws [ArgumentError] when the states have different keys.
LinkState mergeLinkStates(LinkState stored, LinkState incoming) {
  if (stored.key != incoming.key) {
    throw ArgumentError.value(incoming.key, 'incoming', 'has another key');
  }
  if (_savedAfterDelete(incoming, stored)) return incoming;
  if (_savedAfterDelete(stored, incoming)) return stored;

  final first = _firstSave(stored.link, incoming.link);
  final storedSaved = stored.link.savedAt;
  final incomingSaved = incoming.link.savedAt;
  final read = _pick(
    (
      saved: storedSaved,
      clock: stored.readChangedAt,
      value: stored.link.readAt,
    ),
    (
      saved: incomingSaved,
      clock: incoming.readChangedAt,
      value: incoming.link.readAt,
    ),
    compare: _compareTimes,
    isEmpty: (value) => value == null,
  );
  final archived = _pick(
    (
      saved: storedSaved,
      clock: stored.archivedChangedAt,
      value: stored.link.archivedAt,
    ),
    (
      saved: incomingSaved,
      clock: incoming.archivedChangedAt,
      value: incoming.link.archivedAt,
    ),
    compare: _compareTimes,
    isEmpty: (value) => value == null,
  );
  final tags = _pick(
    (saved: storedSaved, clock: stored.tagsChangedAt, value: stored.link.tags),
    (
      saved: incomingSaved,
      clock: incoming.tagsChangedAt,
      value: incoming.link.tags,
    ),
    compare: _compareTags,
    isEmpty: (value) => value.isEmpty,
  );
  final favorite = _pick(
    (
      saved: storedSaved,
      clock: stored.favoriteChangedAt,
      value: stored.link.favorite,
    ),
    (
      saved: incomingSaved,
      clock: incoming.favoriteChangedAt,
      value: incoming.link.favorite,
    ),
    compare: (a, b) => (a ? 1 : 0) - (b ? 1 : 0),
    isEmpty: (value) => !value,
  );
  // One clock for the whole object (GH41-AC6). On equal clocks the
  // longer text wins, so an empty map never removes a full one.
  final attributes = _pick(
    (
      saved: storedSaved,
      clock: stored.attributesChangedAt,
      value: stored.link.customAttributes,
    ),
    (
      saved: incomingSaved,
      clock: incoming.attributesChangedAt,
      value: incoming.link.customAttributes,
    ),
    compare: compareCustomAttributes,
    isEmpty: (value) => value.isEmpty,
  );
  final merged = Link(
    url: first.url,
    normalizedUrl: first.normalizedUrl,
    title: first.title,
    savedAt: first.savedAt,
    source: first.source,
    tags: tags.value,
    favorite: favorite.value,
    readAt: read.value,
    archivedAt: archived.value,
    customAttributes: attributes.value,
  );
  return LinkState(
    link: merged,
    readChangedAt: read.clock,
    archivedChangedAt: archived.clock,
    tagsChangedAt: tags.clock,
    favoriteChangedAt: favorite.clock,
    attributesChangedAt: attributes.clock,
    deletedAt: _later(stored.deletedAt, incoming.deletedAt),
  );
}

/// Whether [live] was saved after [tombstone] was deleted.
bool _savedAfterDelete(LinkState live, LinkState tombstone) {
  final deleted = tombstone.deletedAt;
  return deleted != null && live.link.savedAt.isAfter(deleted);
}

/// The link with the earlier `savedAt`; on a tie, a fixed order of url,
/// title, and source.
Link _firstSave(Link a, Link b) {
  var order = a.savedAt.compareTo(b.savedAt);
  if (order == 0) order = a.url.compareTo(b.url);
  if (order == 0) order = a.title.compareTo(b.title);
  if (order == 0) order = a.source.name.compareTo(b.source.name);
  return order <= 0 ? a : b;
}

/// One field of a state: when its link was saved, when the field last
/// changed, and its value.
typedef _Field<T> = ({DateTime saved, DateTime clock, T value});

/// The value of the later clock, and that clock.
///
/// An empty value that never changed since the save is unset: a client that
/// saves a link again does not know the values that the server has. So it
/// loses to a set value, also with a later clock (GH111-AC1). Two unset
/// values keep the earlier clock, which is the `savedAt` of the merged link,
/// so the field stays unset (GH111-AC3).
({DateTime clock, T value}) _pick<T>(
  _Field<T> stored,
  _Field<T> incoming, {
  required int Function(T a, T b) compare,
  required bool Function(T value) isEmpty,
}) {
  bool unset(_Field<T> field) =>
      isEmpty(field.value) && field.clock == field.saved;

  final byClock = stored.clock.compareTo(incoming.clock);
  final bool storedWins;
  if (unset(stored)) {
    storedWins = unset(incoming) && byClock <= 0;
  } else if (unset(incoming)) {
    storedWins = true;
  } else {
    storedWins = byClock != 0
        ? byClock > 0
        : compare(stored.value, incoming.value) >= 0;
  }
  final winner = storedWins ? stored : incoming;
  return (clock: winner.clock, value: winner.value);
}

/// Null first, then by time.
int _compareTimes(DateTime? a, DateTime? b) {
  if (a == null || b == null) return (a == null ? 0 : 1) - (b == null ? 0 : 1);
  return a.compareTo(b);
}

/// By length, then tag by tag.
int _compareTags(List<String> a, List<String> b) {
  if (a.length != b.length) return a.length - b.length;
  for (var i = 0; i < a.length; i++) {
    final order = a[i].compareTo(b[i]);
    if (order != 0) return order;
  }
  return 0;
}

DateTime? _later(DateTime? a, DateTime? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a.isAfter(b) ? a : b;
}
