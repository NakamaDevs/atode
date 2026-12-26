/// The sample data of the demo (GH-147). Every title, address and device is
/// made up. Each host is under `.example`, which RFC 2606 reserves.
library;

import 'package:atode_client/atode_client.dart';
import 'package:atode_core/atode_core.dart' show LinkSource, normalizeUrl;

/// The name that the demo shows as the signed-in reader.
const demoReader = 'Demo reader';

/// New copies of the sample links, so a change never reaches the fixture.
List<LinkData> demoLinks() => [
  _link(
    'https://coast.example/tide-pools',
    'A field guide to tide pools',
    saved: DateTime.utc(2026, 12, 21, 17, 40),
    tags: ['session:Weekend at the coast', 'nature'],
  ),
  _link(
    'https://trains.example/night-routes',
    'Night trains: a route map for slow travelers',
    saved: DateTime.utc(2026, 12, 21, 17, 38),
    tags: ['session:Weekend at the coast', 'travel'],
  ),
  _link(
    'https://weather.example/reading-clouds',
    'How to read the clouds before a walk',
    saved: DateTime.utc(2026, 12, 21, 17, 35),
    tags: ['session:Weekend at the coast', 'nature'],
    read: DateTime.utc(2026, 12, 21, 20),
  ),
  _link(
    'https://bakery.example/sourdough-starter',
    'How a sourdough starter works',
    saved: DateTime.utc(2026, 12, 19, 9, 12),
    tags: ['food'],
  ),
  _link(
    'https://code.example/readable-functions',
    'Twelve small rules for readable functions',
    saved: DateTime.utc(2026, 12, 18, 14, 5),
    tags: ['session:Code review notes', 'work'],
  ),
  _link(
    'https://code.example/kind-reviews',
    'Write a code review that people want to read',
    saved: DateTime.utc(2026, 12, 18, 14, 2),
    tags: ['session:Code review notes', 'work'],
    read: DateTime.utc(2026, 12, 18, 16, 30),
  ),
  _link(
    'https://museum.example/history/pencil',
    'The long history of the pencil',
    saved: DateTime.utc(2026, 12, 15, 21, 20),
    tags: ['history'],
    source: LinkSource.goodLinks,
    attributes: '{"goodlinks":{"fields":{"author":"Ada Example"}}}',
  ),
  _link(
    'https://garden.example/balcony/winter-herbs',
    'Winter herbs for a small balcony',
    saved: DateTime.utc(2026, 12, 13, 11),
    tags: ['session:Balcony garden', 'home'],
  ),
  _link(
    'https://garden.example/compost-basics',
    'Compost basics: what goes in, and what stays out',
    saved: DateTime.utc(2026, 12, 13, 10, 55),
    tags: ['session:Balcony garden', 'home'],
  ),
  _link(
    'https://sky.example/why-is-the-night-dark',
    'Why is the sky dark at night?',
    saved: DateTime.utc(2026, 12, 9, 22, 45),
    tags: ['science'],
    read: DateTime.utc(2026, 12, 10, 7, 30),
    source: LinkSource.goodLinks,
  ),
  _link(
    'https://birds.example/songs/first-ten',
    'Ten bird songs to learn first',
    saved: DateTime.utc(2026, 12, 5, 8, 15),
    tags: ['nature'],
  ),
  _link(
    'https://maps.example/paper-maps',
    'In praise of paper maps',
    saved: DateTime.utc(2026, 11, 28, 18),
    tags: ['travel'],
    read: DateTime.utc(2026, 11, 29, 9),
    archived: DateTime.utc(2026, 12, 1, 9),
  ),
  _link(
    'https://kitchen.example/knife-care',
    'Care for a kitchen knife in five minutes',
    saved: DateTime.utc(2026, 11, 24, 19, 30),
    tags: ['food'],
    archived: DateTime.utc(2026, 11, 30, 12),
  ),
];

/// New copies of the sample devices, oldest first. None has a token.
List<ClientInfo> demoClients() => [
  ClientInfo(
    id: _laptop,
    label: 'Chrome on the laptop',
    createdAt: DateTime.utc(2026, 11, 20, 10),
    lastUsedAt: DateTime.utc(2026, 12, 21, 17, 40),
    kind: 'chrome-extension',
    method: 'passkey',
  ),
  ClientInfo(
    id: UuidValue.fromString('00000000-0000-4000-8000-000000000002'),
    label: 'Phone',
    createdAt: DateTime.utc(2026, 12, 2, 10),
    lastUsedAt: DateTime.utc(2026, 12, 19, 9, 12),
    kind: 'mobile',
    method: 'passkey',
  ),
];

/// The sample backup reports.
List<BackupReportInfo> demoBackups() => [
  BackupReportInfo(
    clientId: _laptop,
    clientLabel: 'Chrome on the laptop',
    device: 'Laptop',
    at: DateTime.utc(2026, 12, 21, 18),
    ok: true,
    linkCount: 13,
    appVersion: 'demo',
    receivedAt: DateTime.utc(2026, 12, 21, 18),
  ),
];

final _laptop = UuidValue.fromString('00000000-0000-4000-8000-000000000001');

LinkData _link(
  String url,
  String title, {
  required DateTime saved,
  required List<String> tags,
  DateTime? read,
  DateTime? archived,
  LinkSource source = LinkSource.chromeExtension,
  String? attributes,
}) => LinkData(
  url: url,
  normalizedUrl: normalizeUrl(url),
  title: title,
  savedAt: saved,
  tags: tags,
  favorite: false,
  readAt: read,
  archivedAt: archived,
  source: source.name,
  customAttributes: attributes,
);
