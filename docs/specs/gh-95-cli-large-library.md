# GH-95 spec: one-shot commands are fast with 150,000 links

Issue: [#95](https://github.com/NakamaDevs/atode/issues/95).
Builds on [gh-77-scale.md](gh-77-scale.md) (bucket files) and
[gh-108-large-lists.md](gh-108-large-lists.md) (the index `links.index`).

## Goal

`atode list`, `atode search`, a command with a ref, and the Alfred search
answer in less than 1 s with 150,000 links. Each one is a new process that
starts with nothing in memory.

## What the profile showed

150,000 synthetic links with about 1 KiB of `customAttributes`, 173 MiB of
bucket files, MacBook with Apple M1 Max, compiled program. Each command took
3.9 s to 4.5 s, and `atode --version` took 0.03 s.

| Step | Time |
|---|---|
| Read the 256 bucket files | 44 ms |
| Split the lines and decode UTF-8 | 301 ms |
| Decode the JSON | 1,189 ms |
| Make each `Link`, with its attributes | 7,812 ms, with every step kept in memory |
| Make each `Link`, with no attributes | 1,182 ms |
| Sort, then match the words | 386 ms |
| First page from the index of #108 | 9 ms |

The command decodes 150,000 links to show 50. The disk is not the cost.

## Decisions

1. **`list` reads a page from the index of #108.** It decodes only the links
   that it prints.
2. **`search` and a ref scan the lines, with no decode of a link.** The index
   gives the place of each line. The scan reads the title, the URL, and the
   normalized URL as bytes, and stops before the attributes. It decodes only
   the links that match and that the command prints.
3. **No second file with the titles.** The scan needs none. A second file
   would be one more copy of private data to keep correct.
4. **The result is the result of before.** Text with an escape or with a
   character outside ASCII is decoded, and then compared as before. A line
   that the scan does not understand is decoded in full.
5. **A line that another program moved is found again** by the hash of its
   key, as in GH108-AC6.
6. **The views `all` and `allUnread`** are for `--all`, and `--all --unread`.
7. **`atode mcp serve` uses the same reads.** So it does not keep the library
   in memory.

## Accepted limits

- The first command after the update, or after a large sync, makes the index
  again. It reads the changed files one time.
- `--limit 0` prints every link, so it decodes every link that it prints.

## Acceptance criteria

```gherkin
Scenario: GH95-AC1 One-shot commands answer in less than 1 second
  Given a profile with 150,000 synthetic links with attributes and a stored index
  When the compiled atode program runs list, search, a ref command, and alfred search
  Then the median of each command is less than 1 second
```

```gherkin
Scenario: GH95-AC2 A search gives the links of before
  Given links with escapes, accents, and other scripts in the title and the URL
  When a search runs with one or more words in any case
  Then it gives the links whose title or URL has every word, newest first
  And a word that is only in the attributes or the tags gives no link
```

```gherkin
Scenario: GH95-AC3 A search sees the change of another program
  Given an open store
  When another program writes a bucket file again with one line for each key
  Then a search gives the links that are stored now
```

```gherkin
Scenario: GH95-AC4 A ref names the same link as before
  Given a library of links
  When a command gets the start of a ref
  Then it finds the one link with that ref, also when it is archived
  And it reports each match when the ref is not unique
```

```gherkin
Scenario: GH95-AC5 A list has the links of before
  Given links in each state
  When atode list runs with and without --all and --unread
  Then it prints the same links in the same order as a full read
```
