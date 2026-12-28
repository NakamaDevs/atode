# GH-169 spec: Android keeps a share until Dart saves it

Issue: [#169](https://github.com/NakamaDevs/atode/issues/169).
Related specs: [v2-mobile-app.md](v2-mobile-app.md) (V2-AC9, V2-AC10),
[gh-18-mobile-skeleton.md](gh-18-mobile-skeleton.md) (GH18-AC1, GH18-AC2),
[gh-19-ios-share-extension.md](gh-19-ios-share-extension.md) (the inbox).
Release: the next `mobile-v` release.

## Problem

`MainActivity` keeps a share in a field of the activity until Dart calls
`takePendingShare`. Android can make the activity again before that call.
The new activity has a saved state, so it ignores the intent. The old field
is gone, and the link is lost. The checks of #166 lost the link in 6 of 6
runs with a re-creation 0.1 to 0.3 s after the share.

A re-creation after the save keeps the link but loses the message "Saved".
The message is in the memory of the Flutter engine, and each activity has
its own engine.

## Decisions

1. **Android writes each share to an inbox file.** `MainActivity` writes the
   file in `onCreate` or `onNewIntent`, before Dart runs or hears of it. The
   folder is `<filesDir>/inbox`, which no other app can read. The file has
   the format of the iOS inbox (GH-19 spec, decision 4), and the same Dart
   `ShareInbox` reads it. The write goes to `.share.tmp` first, then a
   rename, so Dart never reads half a file.
2. **Dart deletes the file only after the save.** So a share is in the file,
   in the list, or in both. It is never in neither of them.
3. **The rules for an old intent do not change.** An activity with a saved
   state, or a start from the recent apps, does not read its intent. This is
   now safe: the first activity wrote the share to the inbox.
4. **`onNewIntent` tells Dart to read the inbox.** Dart also reads it on
   resume, but that is not sufficient. In split screen, Flutter reports
   `resumed` only when the window also has the focus. The signal is
   `ShareReceiver.onShare` with an item that has no data, so the Swift code
   needs no new call. If Dart is not ready, it reads the inbox when it
   starts. Two reads of the inbox do not save a share two times.
5. **A share that Dart reads two times gives one link.** This occurs when
   the activity or the process ends after the save and before the delete.
   The store has one link for each normalized URL, so the second read adds
   nothing.
6. **The second read says "Saved", not "Already saved".** The inbox file has
   the time of the share. If the stored link has a `savedAt` at or after
   that time, this share, or one that waited with it, saved the link.
7. **Flutter state restoration keeps the message for one minute.** The
   status line and its time go to the saved state of the activity. A new
   activity drops a message that is older than one minute, because it is
   about an old share. On Android, Dart deletes the inbox file
   only after the frame that sends the message to the saved state. So a
   re-creation finds the file, the message, or both.
8. **The old path stays for a failed write.** If the phone cannot write the
   file, for example with a full disk, the share goes through
   `takePendingShare` or `onShare` as before. The app can then show "The
   link was not saved."
9. **The size limit on Android is 4 MiB, not 64 KiB.** The iOS extension
   never writes a larger file. On Android, a person can share a long text
   with a link in it, and version 0.9.0 saves that link. Android itself
   limits an intent to about 1 MB.
10. **Android backup and device transfer leave out the inbox.** A file can
    hold the full shared text, not only the link. It stays until a save is
    successful. A file that Dart cannot read stays in `inbox/rejected/`.
11. **iOS does not change.** The App Group inbox, its size limit, its
    messages, and the Swift code stay. State restoration and the wait for
    the frame are only for Android. The Pigeon calls stay. Only the comments
    of `inboxFolder` and `onShare` change, and the generated Swift file
    repeats them.

Rejected designs:

- *Keep the share in `onSaveInstanceState`.* It does not cover a crash or a
  forced stop, and it still needs a call from Dart after the save.
- *Keep the Flutter engine for the next activity.* It keeps the message too,
  but it does not cover the end of the process.
- *Add `fontWeightAdjustment` to `android:configChanges`.* It removes one
  cause. Android can make the activity again for others.

## Criteria

```gherkin
Scenario: GH169-AC1 Keep a share when Android makes the activity again
  Given a share starts the app
  When Android makes the activity again before Dart takes the share
  Then the link is saved one time
```

```gherkin
Scenario: GH169-AC2 Do not save a share two times
  Given Dart took the share
  When Android makes the activity again, or the person opens the app from the recent apps
  Then the link is not saved again
```

```gherkin
Scenario: GH169-AC3 Tell the person about the save
  Given a share starts the app
  When Android makes the activity again after the save and before the person can read the message
  Then the app still shows "Saved"
```

```gherkin
Scenario: GH169-AC4 Keep a share that comes to a running app
  Given the app runs and Dart is not ready
  When a share comes through onNewIntent and Android makes the activity again
  Then the link is saved one time
```

```gherkin
Scenario: GH169-AC5 Keep a share when the process ends
  Given MainActivity wrote the share to the inbox
  When the process ends before Dart saves the link
  Then the next start of the app saves the link one time
```

```gherkin
Scenario: GH169-AC6 Do not change iOS
  Given the app runs on iOS
  When it reads the App Group inbox
  Then the messages, the size limit and the delete are the same as before
  And the app keeps no message in the restoration data
```

Proof:

- Dart tests on the computer for the read, the delete, the message, and iOS:
  `share_inbox_test.dart` and `share_screen_test.dart`.
- `mise run mobile:e2e:share` on a new emulator, with Maestro. It covers a
  share to the closed and the open app, two shares directly after each
  other, a new start, an old message, and the timing case. The timing case
  must lose the link on `b359dbe9` and save each link on the fix, in at least
  6 runs each. If it does not fail on the old code, it proves nothing.
- On an emulator, also: `recreate-check.sh`
  of #166 for each time in the table of the issue, `mise run mobile:e2e`, a
  forced stop right after a share, AC4 with a second share during the
  start, and a share from another app in split screen while Atode is visible
  with no focus.

## The end of the process

| The process ends | Result |
|---|---|
| Before `onCreate` or `onNewIntent` writes the file | **The link can be lost.** Atode has not run its code yet. Android can start the activity again with the same intent, but Atode cannot make sure of it |
| After the file, before the save | The next start saves the link |
| After the save, before the delete | The next start reads the file again. The list has one link |
| After the delete | Nothing to do |

## Known limits

- When the process ends while the app is on the screen, Android can start
  the activity again with the same intent and no saved state. Atode then
  writes the share again. The list still has one link, and the message can
  be "Already saved".
- If the phone cannot write the inbox file, the share is only in memory. A
  re-creation or the end of the process can then lose it, as before.
- If the person deletes the link in the short time between the save and the
  delete of the file, and the process also ends there, the link comes back.
