# GH-159 spec: from the test tracks to the public stores

Issue: [#159](https://github.com/NakamaDevs/atode/issues/159). The tool is
fastlane: [gh-157-release-tool.md](gh-157-release-tool.md).

## Phases (owner, 2026-12-28)

1. **Now:** each `mobile` release goes to TestFlight
   ([gh-21-testflight.md](gh-21-testflight.md)) and to the Google Play
   internal testing track
   ([gh-67-play-internal-testing.md](gh-67-play-internal-testing.md)).
2. **Later:** the public App Store and the Play production track. The lanes
   exist, but no mise task and no workflow calls them.

## Facts for phase 2

- **A TestFlight build of today cannot go to the App Store.** The export sets
  `testFlightInternalTestingOnly`, so Apple accepts the build for internal
  testing only. The plan of the issue, to submit a TestFlight build, needs a
  build without that option. The lane `ios app_store` makes one.
- **The lanes make nothing public.** `ios app_store` uploads a build. It does
  not change the listing, submit for review, or release. `android
  production_draft` copies one internal build to a draft on the production
  track. It does not start a rollout.
- **The listing is not in the repository yet.** Text and screenshots for
  `deliver` are phase 2 work.
- **A new personal Play developer account** must run a closed test before it
  can publish to production.

## Owner steps

Phase 1 needs only the secrets and steps of
[GH-67](gh-67-play-internal-testing.md#owner-steps):
`ANDROID_UPLOAD_KEYSTORE_P12`, `ANDROID_UPLOAD_KEYSTORE_PASSWORD`, and
`PLAY_SERVICE_ACCOUNT_JSON`. The secrets for TestFlight exist:
`APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, and
`APP_STORE_CONNECT_KEY_P8`.

Phase 2 needs no new secret. The owner:

1. Says that phase 2 starts.
2. Completes the listing in App Store Connect and in Play Console: name,
   description, support and privacy policy URLs, category, and age rating.
3. Answers the App Privacy and the Play Data safety questions. Agents can
   draft the answers from the code.
4. Confirms the export compliance answer in
   [mobile-export-compliance.md](../mobile-export-compliance.md).
5. In Play Console, gives the service account the permission to release to
   production.
6. Submits for review, and chooses when the version goes public.

## Criteria

```gherkin
Scenario: GH159-AC1 Ship each mobile release to both test tracks
  Given the release workflow runs for the mobile component
  When the verify job and the macOS job pass
  Then the testflight job and the play job upload the same version with the same build number
  And the publish job waits for both
```

Proof: `scripts/test_release.py`. The first release run with a Play upload is
not done. A re-run of only one job gives that job a higher build number.

```gherkin
Scenario: GH159-AC2 Keep the public store lanes ready but not wired
  Given the lanes ios app_store and android production_draft
  When a release runs
  Then no mise task and no workflow calls them
  And their options submit nothing for review and start no rollout
```

Proof: `scripts/test_fastlane.py` and the Ruby tests. No lane called Apple or
Google.

```gherkin
Scenario: GH159-AC3 Publish in the App Store
  Given the owner started phase 2
  When Apple approves the build
  Then the app is available in the App Store
  And the release notes have the run link and the review status
```

Proof: phase 2. Not started.
