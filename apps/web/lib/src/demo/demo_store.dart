/// The data source of the demo (GH-147): the calls of [AccountApi] on a
/// list in this browser, with no server. The real app never imports it.
library;

import 'dart:convert';

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart' show LinkSource, normalizeUrl;

import '../account_api.dart';
import '../sessions_controller.dart' show sessionPrefix;
import 'demo_fixture.dart';

/// Keeps the one text of the demo. Each method can throw: a browser can
/// refuse its storage.
abstract interface class DemoStorage {
  String? read();
  void write(String text);
}

final class DemoAccountApi implements AccountApi {
  DemoAccountApi(this._storage, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    try {
      final text = _storage.read();
      if (text != null) _restore(text);
    } catch (_) {
      // No storage, or a text of another version: show the sample data.
      _sample();
    }
  }

  static const _version = 1;

  final DemoStorage _storage;
  final DateTime Function() _now;

  List<LinkData> _links = demoLinks();
  Map<String, DateTime> _revoked = {};

  void _sample() {
    _links = demoLinks();
    _revoked = {};
  }

  void _restore(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    if (json['version'] != _version) throw const FormatException('version');
    _links = [
      for (final link in json['links'] as List)
        LinkData.fromJson(link as Map<String, dynamic>),
    ];
    _revoked = {
      for (final MapEntry(:key, :value)
          in (json['revoked'] as Map<String, dynamic>).entries)
        key: DateTime.parse(value as String),
    };
  }

  void _keep() {
    try {
      _storage.write(
        jsonEncode({
          'version': _version,
          'links': [for (final link in _links) link.toJson()],
          'revoked': {
            for (final MapEntry(:key, :value) in _revoked.entries)
              key: value.toIso8601String(),
          },
        }),
      );
    } catch (_) {
      // Full or refused: the changes stay until a reload.
    }
  }

  // --- The demo-only changes ----------------------------------------------

  /// Saves [address], and returns false when the list has it already. Then
  /// nothing changes, as on the server.
  bool save(String address, {String title = ''}) {
    var url = address.trim();
    if (!url.contains(RegExp('^[a-zA-Z][a-zA-Z0-9+.-]*:'))) {
      url = 'https://$url';
    }
    final String key;
    try {
      key = normalizeUrl(url);
    } on FormatException {
      throw const ApiRefused(
        'Enter the address of a page, such as https://garden.example/.',
      );
    }
    if (_links.any((link) => link.normalizedUrl == key)) return false;
    _links.add(
      LinkData(
        url: url,
        normalizedUrl: key,
        title: title.trim(),
        savedAt: _now().toUtc(),
        tags: const [],
        favorite: false,
        source: LinkSource.manual.name,
      ),
    );
    _keep();
    return true;
  }

  void setRead(String key, bool read) =>
      _edit(key, (link) => link.readAt = read ? _now().toUtc() : null);

  void setArchived(String key, bool archived) =>
      _edit(key, (link) => link.archivedAt = archived ? _now().toUtc() : null);

  void _edit(String key, void Function(LinkData link) change) {
    for (final link in _links) {
      if (link.normalizedUrl == key) change(link);
    }
    _keep();
  }

  /// Shows the sample data again.
  void reset() {
    _sample();
    _keep();
  }

  // --- AccountApi -----------------------------------------------------------

  @override
  Future<String> me() async => demoReader;

  @override
  Future<List<LinkData>> recentLinks(int limit) async =>
      _found(LinkQuery()).take(limit).toList();

  @override
  Future<LinkPage> archivedPage(String? cursor, int limit) async => LinkPage(
    // One page has them all: the list of one visitor is short.
    links: _found(LinkQuery(archived: true))
      ..sort((a, b) => b.archivedAt!.compareTo(a.archivedAt!)),
    cursor: '',
    hasMore: false,
  );

  @override
  Future<List<String>> deleteArchivedLinks(List<String> normalizedUrls) async {
    final deleted = [
      for (final link in _links)
        if (link.archivedAt != null &&
            normalizedUrls.contains(link.normalizedUrl))
          link.normalizedUrl,
    ];
    _links.removeWhere((link) => deleted.contains(link.normalizedUrl));
    _keep();
    return deleted;
  }

  @override
  Future<LinkStatePage> findLinks(
    LinkQuery query,
    int limit, {
    String? cursor,
  }) async {
    final after = [
      for (final link in _found(query))
        if (cursor == null || _place(link).compareTo(cursor) > 0) link,
    ];
    final page = after.take(limit).toList();
    return LinkStatePage(
      states: [
        for (final link in page)
          LinkStateData(
            link: link.copyWith(),
            readChangedAt: link.savedAt,
            archivedChangedAt: link.savedAt,
            tagsChangedAt: link.savedAt,
            favoriteChangedAt: link.savedAt,
          ),
      ],
      cursor: after.length > limit ? _place(page.last) : null,
    );
  }

  /// A text that sorts as the list does: newest first, then by key. It is
  /// also the cursor of a page.
  static String _place(LinkData link) {
    final age = 9999999999999 - link.savedAt.millisecondsSinceEpoch;
    return '${age.toString().padLeft(13, '0')} ${link.normalizedUrl}';
  }

  List<LinkData> _found(LinkQuery query) => [
    for (final link in _links)
      if (_matches(link, query)) link,
  ]..sort((a, b) => _place(a).compareTo(_place(b)));

  static bool _matches(LinkData link, LinkQuery query) {
    final text = '${link.title}\n${link.url}'.toLowerCase();
    final words = (query.text ?? '').toLowerCase().split(RegExp(r'\s+'));
    final attributes = query.attributes;
    return words.every(text.contains) &&
        (query.archived ?? link.archivedAt != null) ==
            (link.archivedAt != null) &&
        (query.read ?? link.readAt != null) == (link.readAt != null) &&
        (query.tags ?? const []).every(link.tags.contains) &&
        // The sample has no highlight and no article text.
        query.hasHighlights != true &&
        query.hasArticle != true &&
        (query.source ?? link.source) == link.source &&
        !(query.savedFrom?.isAfter(link.savedAt) ?? false) &&
        (query.savedBefore?.isAfter(link.savedAt) ?? true) &&
        (attributes == null ||
            _contains(
              jsonDecode(link.customAttributes ?? '{}'),
              jsonDecode(attributes),
            ));
  }

  /// Whether [part] is in [whole], key by key.
  static bool _contains(Object? whole, Object? part) => part is Map
      ? whole is Map &&
            part.keys.every(
              (key) =>
                  whole.containsKey(key) && _contains(whole[key], part[key]),
            )
      : whole == part;

  @override
  Future<List<LinkSession>> listSessions(int limit) async {
    final sessions = <String, LinkSession>{};
    for (final link in _found(LinkQuery())) {
      for (final tag in link.tags) {
        if (!tag.startsWith(sessionPrefix) || tag == sessionPrefix) continue;
        // The first link of a session is its newest one.
        sessions
            .putIfAbsent(
              tag,
              () => LinkSession(tag: tag, links: 0, savedAt: link.savedAt),
            )
            .links++;
      }
    }
    return sessions.values.take(limit).toList();
  }

  @override
  Future<int> renameSession(String tag, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 100) {
      throw const ApiRefused('A name needs 1 to 100 characters.');
    }
    final next = '$sessionPrefix$trimmed';
    if (_links.any((link) => link.tags.contains(next))) {
      throw const ApiRefused('A session with this name exists.');
    }
    return _replaceTag(tag, [next]);
  }

  @override
  Future<int> removeSession(String tag) async => _replaceTag(tag, const []);

  int _replaceTag(String from, List<String> to) {
    var count = 0;
    for (final link in _links) {
      if (!link.tags.contains(from)) continue;
      count++;
      link.tags = [
        for (final tag in link.tags)
          if (tag == from) ...to else tag,
      ];
    }
    if (count == 0) throw const ApiRefused('The session was not found.');
    _keep();
    return count;
  }

  @override
  Future<List<ClientInfo>> listClients() async => [
    for (final client in demoClients())
      client.copyWith(revokedAt: _revoked[client.id.uuid]),
  ];

  @override
  Future<NewClientToken> createClient(String label) async =>
      throw const ApiRefused('The demo has no server, so it adds no device.');

  @override
  Future<NewClientToken> rotateToken(UuidValue clientId) async =>
      throw const ApiRefused('The demo has no server, so it has no tokens.');

  @override
  Future<void> revokeClient(UuidValue clientId) async {
    _revoked[clientId.uuid] = _now().toUtc();
    _keep();
  }

  @override
  Future<List<BackupReportInfo>> listBackupReports() async => [
    for (final report in demoBackups())
      if (!_revoked.containsKey(report.clientId.uuid)) report,
  ];
}
