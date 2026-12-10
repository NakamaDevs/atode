/// What `chrome.storage.local` held in extension 0.6.0, before #17 moved
/// the store and the sync loop. The extension code of that version wrote
/// it. The token is fake.
const storageBeforeMove = r'''
{
  "atode.links.v1": {
    "https://example.com/a": {
      "url": "https://example.com/a",
      "normalizedUrl": "https://example.com/a",
      "title": "A",
      "savedAt": "2026-12-09T10:00:00.000Z",
      "tags": [],
      "favorite": false,
      "readAt": null,
      "archivedAt": null,
      "source": "chromeExtension"
    },
    "https://example.org/b?x=1": {
      "url": "https://example.org/b?x=1",
      "normalizedUrl": "https://example.org/b?x=1",
      "title": "B",
      "savedAt": "2026-12-09T10:00:00.000Z",
      "tags": [
        "news",
        "dart"
      ],
      "favorite": true,
      "readAt": "2026-12-09T10:00:00.000Z",
      "archivedAt": null,
      "source": "chromeExtension"
    },
    "https://example.net/c": {
      "url": "https://example.net/c",
      "normalizedUrl": "https://example.net/c",
      "title": "C",
      "savedAt": "2026-12-09T10:00:00.000Z",
      "tags": [],
      "favorite": false,
      "readAt": null,
      "archivedAt": null,
      "source": "chromeExtension"
    }
  },
  "atode.settings.v1": {
    "serverUrl": "https://atode.example/",
    "token": "fake-test-token-0123456789abcdefghij"
  },
  "atode.sync.v1": {
    "serverUrl": "https://atode.example/",
    "cursor": "cursor-1",
    "pending": [
      "https://example.com/a"
    ],
    "changes": {
      "https://example.org/b?x=1": {
        "readChangedAt": null,
        "archivedChangedAt": null,
        "tagsChangedAt": "2026-12-09T10:02:00.000Z",
        "favoriteChangedAt": "2026-12-09T10:01:00.000Z",
        "deletedAt": null,
        "link": null
      },
      "https://example.com/gone": {
        "readChangedAt": null,
        "archivedChangedAt": null,
        "tagsChangedAt": null,
        "favoriteChangedAt": null,
        "deletedAt": "2026-12-09T10:03:00.000Z",
        "link": {
          "url": "https://example.com/gone",
          "normalizedUrl": "https://example.com/gone",
          "title": "Gone",
          "savedAt": "2026-12-09T10:00:00.000Z",
          "tags": [],
          "favorite": false,
          "readAt": null,
          "archivedAt": null,
          "source": "chromeExtension"
        }
      }
    },
    "syncedAt": "2026-12-09T10:04:00.000Z",
    "error": "The server is not reachable.",
    "retryAt": "2026-12-09T10:05:00.000Z",
    "retries": 2,
    "unsynced": [
      "https://example.net/c"
    ]
  }
}
''';
