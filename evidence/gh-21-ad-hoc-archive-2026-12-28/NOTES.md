# The iOS archive with an ad hoc signature (GH21-AC19), 2026-12-28

A local Mac with Xcode 27.2 Build version 27B52 and no signing identity
(`security find-identity -v -p codesigning`: 0 valid identities found). No API
key was used, and nothing was uploaded. The app was mobile 0.9.1, build 1.

1. Ad hoc signing by Xcode (`CODE_SIGN_IDENTITY=-`, manual style) failed for
   the two targets: "requires a provisioning profile". The settings
   `CODE_SIGNING_REQUIRED=NO` and `PROVISIONING_PROFILE_REQUIRED=NO` gave the
   same error.
2. The archive with `CODE_SIGNING_ALLOWED=NO` passed. `sign-archive` and
   `check-archive` of `scripts/mobile-testflight.sh` passed on it:
   `archive-steps-output.txt`.
3. The export of that archive with no key failed, as expected: "No profiles
   for 'com.nakamadevs.atode' were found". The log of Xcode shows that the
   export read the entitlements of the archive.
4. `check-ipa` refused a package of the ad hoc app: "is not signed by the team
   SZP43QR59Q".

Not proven: the export with the certificate in Apple's cloud, the
entitlements of that exported app, and the upload. Only a release run can
prove them. The fastlane lanes did not run: the gems were not installed here.
