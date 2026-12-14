# M1 spec: `atode_core`

Issue: [#1](https://github.com/NakamaDevs/atode/issues/1). Plan:
[M1](../plans/2026-12-07-chrome-extension.md#m1-atode_core).

`atode_core` is the pure Dart domain model that every client and the server
share. It has no `dart:io`, `dart:html`, or Flutter imports. Its tests run on
the VM and in Chrome.

Each criterion has a test whose name starts with the criterion ID. M1-AC23 is
the exception: the `mise run verify` output proves it.

The `Link` entity (M1-AC1 to M1-AC10) was built before the spec rule existed.
Its tests were written first, but they were not committed red before the code.

## `Link`

```gherkin
Scenario: M1-AC1 Apply the default link state
  Given a link has only url, normalized url, title, savedAt and source
  When I read its state
  Then the link is unread, unarchived and not a favorite
  And it has no tags
```

```gherkin
Scenario: M1-AC2 Keep all supplied fields
  Given I supply every link field
  When I read the link
  Then each field has the value I supplied
```

```gherkin
Scenario: M1-AC3 Store times in UTC
  Given savedAt, readAt or archivedAt uses local time
  When the link stores the time
  Then the stored value is in UTC and represents the same instant
```

```gherkin
Scenario: M1-AC4 Clean the tags in input order
  Given the tag list contains spaces, blanks and duplicates
  When the link stores the tags
  Then it keeps each trimmed non-empty tag once in input order
```

```gherkin
Scenario: M1-AC5 Protect the tag list
  Given a link has tags
  When I change the original list or try to add to link.tags
  Then the tags on the link stay the same
```

```gherkin
Scenario: M1-AC6 Mark a link as read
  Given an unread link
  When I call markRead(at)
  Then readAt is at

Scenario: M1-AC6 Mark a link as unread
  Given a link has a read time
  When I call markUnread()
  Then readAt is null
```

```gherkin
Scenario: M1-AC7 Archive a link
  Given an unarchived link
  When I call archive(at)
  Then archivedAt is at

Scenario: M1-AC7 Restore a link
  Given an archived link
  When I call unarchive()
  Then archivedAt is null
```

```gherkin
Scenario: M1-AC8 Copy selected fields
  Given a link with existing values
  When I call copyWith with some fields
  Then only the supplied fields change
```

```gherkin
Scenario: M1-AC9 Compare identical links
  Given two links have the same fields
  When I compare them
  Then they are equal and have the same hash code

Scenario: M1-AC9 Compare different links
  Given two links differ in one field
  When I compare them
  Then they are unequal
```

```gherkin
Scenario: M1-AC10 Reject blank URLs
  Given the URL or normalized URL is empty or blank
  When I build the link
  Then the constructor throws ArgumentError
```

## URL normalization and the duplicate key

`normalizeUrl(String url)` returns the duplicate key. Two URLs with the same key
are the same saved item.

```gherkin
Scenario: M1-AC11 Normalize scheme and host case
  Given a URL has uppercase letters in its scheme, host or path
  When I normalize the URL
  Then the scheme and host become lowercase and the path keeps its case
  And Unicode hosts BÜCHER.de and bücher.de give the same key
```

```gherkin
Scenario: M1-AC12 Remove default ports
  Given a URL includes a port
  When I normalize the URL
  Then port 80 disappears for http:// and port 443 disappears for https://
  And all other ports stay
```

```gherkin
Scenario: M1-AC13 Remove fragments
  Given a URL includes a fragment
  When I normalize the URL
  Then the key has no fragment
```

```gherkin
Scenario: M1-AC14 Remove tracking parameters
  Given a URL includes tracking and other parameters
  When I normalize the URL
  Then the key excludes utm_*, fbclid, gclid, dclid, gbraid, wbraid and msclkid
  And it also excludes mc_cid, mc_eid, igshid, yclid, _hsenc and _hsmi
  And other parameters stay, including names with invalid UTF-8 such as a%FF
```

```gherkin
Scenario: M1-AC15 Sort query parameters by name
  Given two URLs differ only in parameter order and keep repeated names in the same relative order
  When I normalize both URLs
  Then they give the same key
  And the parameters sort by name and repeated names keep their original order
```

```gherkin
Scenario: M1-AC16 Omit an empty query
  Given cleaning a URL leaves an empty query
  When I normalize the URL
  Then the key has no "?"

Scenario: M1-AC16 Supply the root path
  Given a URL has an empty path
  When I normalize the URL
  Then the path is "/"
```

```gherkin
Scenario: M1-AC17 Ignore surrounding spaces
  Given a URL has spaces around it
  When I normalize the URL
  Then the spaces have no effect on the key
```

```gherkin
Scenario: M1-AC18 Reject an invalid URL
  Given the input is not an absolute http or https URL
  When I normalize it
  Then the function throws FormatException
```

```gherkin
Scenario: M1-AC19 Capture a link
  Given I have a URL, title, time and source
  When I call Link.capture
  Then url is the trimmed input
  And normalizedUrl is normalizeUrl(url)
```

```gherkin
Scenario: M1-AC24 Reject an unsafe link
  Given the URL or normalized URL is not absolute http or https, for example javascript:alert(1)
  When I build or copy the link
  Then the constructor and copyWith throw ArgumentError

Scenario: M1-AC24 Reject invalid URLs in JSON
  Given the URL or normalized URL is not absolute http or https
  When I call Link.fromJson
  Then it throws FormatException

Scenario: M1-AC24 Preserve a key from earlier normalization rules
  Given both URLs are valid but the normalized URL differs from normalizeUrl(url)
  When I load the stored link
  Then the link accepts the stored normalized URL
```

## JSON

```gherkin
Scenario: M1-AC20 Preserve a link through JSON
  Given a link can include years outside 0000 to 9999 such as -0001 and +010000
  When I encode it with toJson and decode it with Link.fromJson
  Then the result equals the original link
  And the same holds after a round trip through a JSON string
```

```gherkin
Scenario: M1-AC21 Encode times and source
  Given a link has a source and unset readAt and archivedAt
  When I encode it as JSON
  Then the times are ISO 8601 strings in UTC
  And the source is its name, for example chromeExtension
  And readAt and archivedAt are null
```

```gherkin
Scenario: M1-AC22 Reject invalid JSON fields
  Given JSON has a missing field, a wrong type, an unknown source or an invalid time
  When I decode the link
  Then the decoder throws FormatException
  And even nullable fields readAt and archivedAt must be present
```

## Platforms

```gherkin
Scenario: M1-AC23 Verify the core package on both platforms
  Given the atode_core tests are available
  When I run mise run verify
  Then they pass on the VM and in Chrome (dart2js)
```
