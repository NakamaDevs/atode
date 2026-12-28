# GH-170 spec: a short product video of the Chrome extension

Issue: [#170](https://github.com/NakamaDevs/atode/issues/170). Component:
`chrome-extension`. Related: #84 and #132 (the Store images).

Video: <https://youtu.be/64buMAjbJwk>

## Goal

A video of 15 to 20 seconds for the "Promo video" field of the Chrome Web
Store, the project page, and posts. It has no sound and makes sense without
it.

## Scenes

The total is 19.5 seconds at 30 frames for each second.

| # | Seconds | Large text | Picture |
|---|---|---|---|
| 1 | 0.0 to 3.0 | Too many tabs? | 12 plain cards, one for each tab |
| 2 | 3.0 to 7.0 | Save them all. | The popup: a typed name, a click on "Save all tabs" |
| 3 | 7.0 to 11.4 | The tabs close. / The links stay. | The cards leave; the web app shows the session |
| 4 | 11.4 to 15.9 | Open them again. | The popup: a click on "Open 12 tabs"; the cards return |
| 5 | 15.9 to 19.5 | Atode / Read it later / nakamadevs.com/projects/atode | The icon |

The cards stand for browser tabs. They do not copy the interface of Chrome.

## Acceptance criteria

```gherkin
Scenario: GH170-AC1 Capture the real states
  Given the Store ZIP of the release and a local server with synthetic data
  When a person runs "mise run extension:video-states"
  Then each picture of the popup and the web app comes from that build
  And no picture shows "Dev", a local address, a token, or real data
```

```gherkin
Scenario: GH170-AC2 The save in the video is true
  Given a window with 12 tabs and the default options
  When the capture clicks "Save all tabs"
  Then the web app opens with the session
  And the 12 tabs close
```

```gherkin
Scenario: GH170-AC3 The second click in the video is true
  Given the saved session with 12 links
  When the capture clicks "Open 12 tabs"
  Then one new window has the 12 pages
```

```gherkin
Scenario: GH170-AC4 The files have the right form
  Given the captured states and the composition
  When a person renders the two formats
  Then there is an MP4 of 1920x1080 and an MP4 of 1080x1080
  And a thumbnail of 1280x720
  And each video is 15 to 20 seconds and has no sound
  And each large text shows for at least 1.5 seconds
```

```gherkin
Scenario: GH170-AC5 A person can read the video on a phone
  Given the square version on a phone
  When a person looks at the two clicks
  Then the typed name and "Open 12 tabs" are easy to read
```

Proof of AC1 to AC3: `e2e/capture/video_states_test.dart` fails when a step
does not happen. Proof of AC4 and AC5: `ffprobe`, and a person looks at frames
of each scene.

## Files

- The capture is in this repository. The composition is in
  `~/Movies/atode/chrome-extension-0.17.0/`, and the videos are in
  `~/Documents/Proyectos/Atode/chrome-extension-0.17.0/`. No MP4 goes into
  the repository.
- The capture and the Store images use the same synthetic data
  (`e2e/lib/store_demo.dart`).

## Not in this work

The owner uploads the video to YouTube and adds the address to the Store
listing. The video has no music, so it needs no music license.
