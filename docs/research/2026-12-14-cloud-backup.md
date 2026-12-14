# Cloud backup spike for GH-71 (2026-12-14)

Issue: [#71](https://github.com/NakamaDevs/atode/issues/71).
Spec: [gh-71-cloud-backup.md](../specs/gh-71-cloud-backup.md).

The owner wants a complete copy of the library outside the Atode server,
on a schedule, in the user's own cloud storage. The server cannot write
to iCloud Drive or to the Drive of a person. So a device writes the
backup. This spike asks how each platform writes the file, how a schedule
runs, and what the web app can show.

## Result

| Platform | Where the backup goes | How it writes | Schedule | Owner step |
|---|---|---|---|---|
| macOS desktop | iCloud Drive, folder `Atode Backups` | Plain file writes in `~/Library/Mobile Documents/com~apple~CloudDocs/`. The system syncs the folder | A timer while the app runs. A missed day runs at the next start | None for the first step. An app container needs a Developer ID signature first |
| iPhone | iCloud Drive, the Atode folder of the app container | `url(forUbiquityContainerIdentifier:)`, then writes through `NSFileCoordinator` | `BGProcessingTask`, best effort, and a check when the app opens | A new iCloud container on the App ID |
| Android | Google Drive, folder `Atode Backups` | Drive REST API v3 with the `drive.file` scope | WorkManager periodic work, once a day | A Google Cloud project, an OAuth client for Android, the consent screen |
| Web app | Nothing to write | Shows what the devices report | None | None |

macOS comes first, as the coordinator asked. It needs no owner step.

## macOS desktop app

The desktop app has an ad hoc signature only. It has no team, no
provisioning profile, and no App Sandbox: `Release.entitlements` is empty
([docs/desktop.md](../desktop.md) names the Developer ID signature as an
owner step). An iCloud container needs the
`com.apple.developer.icloud-container-identifiers` entitlement, and an
entitlement of that kind needs a provisioning profile of a team. So the
desktop app cannot get its own container today.

It does not need one. iCloud Drive on a Mac is a folder:
`~/Library/Mobile Documents/com~apple~CloudDocs/`. Finder shows it as
"iCloud Drive". An app with no sandbox can write in it like in any
folder. The system (the `bird` and `cloudd` processes) then uploads the
files. So the desktop app writes the backup to
`~/Library/Mobile Documents/com~apple~CloudDocs/Atode Backups/`.

Limits of that way:

- The app sees whether the folder exists, so it knows whether iCloud Drive
  is on. It does not see when the upload ends. A backup is "written" on
  the Mac when the files are complete; the upload is the job of the
  system.
- With "Optimize Mac Storage", the system can remove the local copy of an
  old file and keep only the cloud copy. The app must not read old
  backups to make a new one. It writes each backup in full.
- Apple asks apps to use `NSFileCoordinator` for files in iCloud. Plain
  Dart writes do not coordinate. The backup writes a new folder with a
  temporary name, and renames it when it is complete. The rename is one
  step, so no other process sees half a backup under the final name. Two
  devices never write the same name, because the name holds the device and
  the time. Native coordination can come with the Developer ID step.
- Not checked in this spike: whether macOS shows a privacy prompt when an
  app with no sandbox first writes in the iCloud Drive folder. A prompt is
  a window on the screen of the owner. So the first real write needs the
  owner (see the spec, GH71-AC10).

When the app has a Developer ID signature, it can move to the same
container as the iPhone app (below). Then both devices write in one
folder that Finder and the Files app show as "Atode".

## iPhone app

The iPhone app has the team `SZP43QR59Q` and the App Group
`group.com.nakamadevs.atode`. It has no iCloud entitlement.

- The app needs an iCloud container, for example
  `iCloud.com.nakamadevs.atode`, with "iCloud Documents" on the App ID
  `com.nakamadevs.atode`. The owner makes it in the Apple developer portal.
  Then the provisioning profiles change.
- `FileManager.url(forUbiquityContainerIdentifier:)` gives the folder of
  the container. Apple says to call it off the main thread, because it can
  take time. It returns nil when iCloud is off; the app must check that.
- Finder and the Files app show only the `Documents` folder of the
  container, and only when `NSUbiquitousContainers` in `Info.plist` has
  `NSUbiquitousContainerIsDocumentScopePublic` set to `true`.
- Apple asks that each read and write of a file in the container goes
  through `NSFileCoordinator`. The iPhone part needs a small Swift plugin
  (Pigeon, as the share extension uses).

Schedule. iOS runs a `BGProcessingTask` when the system decides.
`earliestBeginDate` is a lower limit only. An Apple engineer wrote that
such tasks usually run at night, when the phone charges, and that the
time depends on how the person uses the phone. So "once a day" on iOS is
best effort. The app also makes a backup when it opens and the last good
backup is more than a day old.

## Android app

Google Drive on Android has no folder that an app can write to. The app
calls the Drive REST API v3.

- Scope `drive.file`. Google lists it as a non-sensitive scope: the app
  sees only the files that it made. It needs only the basic OAuth app
  verification. The backups stay visible in Drive, in a folder
  `Atode Backups`, so a person can read them without Atode. The hidden
  `appDataFolder` would keep them from the person, so it is not used.
- The app asks for the scope with the Authorization API of Google Play
  services (`play-services-auth`).
- Owner steps: a Google Cloud project with the Drive API on, the OAuth
  consent screen, and an OAuth client of type Android with the package
  `com.nakamadevs.atode` and the SHA-1 of each signing key (the upload key
  and, with Play App Signing, the key of Google).
- The Storage Access Framework is not a way: a document picker can save
  one file in Drive, but each save needs the person. A schedule cannot use
  it.
- Android Auto Backup also goes to Google Drive, but the person cannot
  read it, and it is limited to 25 MB. It is not a backup that the issue
  asks for.

Schedule. WorkManager runs `PeriodicWorkRequest` with an interval of at
least 15 minutes. Constraints, such as a network, delay a run until they
are true, and the system can move the time. Once a day with a network
constraint is the plan.

## Web app

The web app cannot write to the storage of a person, and the server
cannot reach iCloud Drive. The web app can show what the devices report.
That needs a new server method: a device sends the time, the result, the
link count, and the checksum of each backup, and the web app shows the
last report of each device. That is a server release, so it is a later
step of the spec, not part of the macOS step.

## The format

The format is the same on every platform, so one person can read a backup
of any device.

- One folder for each backup:
  `atode-backup-<UTC time>-<device>/`.
- `links.json`: one object for each link, exactly as `Link.toJson` of the
  device writes it. So a field that the model gets later, such as
  `customAttributes` of #41, is in the backup with no change to the backup
  code. A test compares each stored record with the backup, key by key.
- `manifest.json`: the format version, the time, the device, the app
  version, the link count, and the SHA-256 and size of each file.
- Article text of #41 has its own server table (#41, decision 6). A device
  does not keep it today. When #41 step 2 lands, the backup adds one
  Markdown file for each article, and the manifest lists them.
- JSON and Markdown are open formats. `shasum -a 256` checks a file
  without Atode.

The #41 spec is not on `main` yet (agent d86d1d works on it). Its branch
says that `customAttributes` is a JSON object on each link, in the wire
format and in `atode list --json`. The format above carries it as it is.

## Sources

- [FileManager.url(forUbiquityContainerIdentifier:)](https://developer.apple.com/documentation/foundation/filemanager/url(forubiquitycontaineridentifier:))
- [Designing for Documents in iCloud](https://developer.apple.com/library/prerelease/ios/documentation/General/Conceptual/iCloudDesignGuide/Chapters/DesigningForDocumentsIniCloud.html)
- [How to write a file to iCloud Drive Documents folder?](https://developer.apple.com/forums/thread/110020)
- [In-Depth Guide to iCloud Documents](https://fatbobman.com/en/posts/in-depth-guide-to-icloud-documents/)
- [BGProcessingTaskRequest.earliestBeginDate prevents Task from being run](https://developer.apple.com/forums/thread/134031)
- [Choose Google Drive API scopes](https://developers.google.com/workspace/drive/api/guides/api-specific-auth)
- [Authorize access to Google user data](https://developer.android.com/identity/authorization)
- [PeriodicWorkRequest](https://developer.android.com/reference/androidx/work/PeriodicWorkRequest)
- [Define work requests](https://developer.android.com/guide/background/persistent/getting-started/define-work)
