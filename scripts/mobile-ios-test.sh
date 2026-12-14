#!/bin/sh
# Run the Swift tests of the iOS host of the mobile app (#21, GH21-AC8) in
# the Runner app on the iOS simulator. The tests are in
# apps/mobile/ios/RunnerTests.
#
#   mobile-ios-test.sh
#
# The device is ATODE_IOS_DEVICE on iOS 27.2 (default: iPhone 18 Pro), the
# device of scripts/mobile_ios_e2e.py. The simulator boots headless when
# it is not booted, and shuts down at the end when this script booted it.
# Flutter comes from the pin in apps/mobile/mise.toml. Output:
# build/evidence/mobile-ios-swift-tests-output.txt.
set -eu
root=$(git rev-parse --show-toplevel)
cd "$root/apps/mobile"
export FLUTTER_SUPPRESS_ANALYTICS=true
mise install --quiet http:flutter
export MISE_EXEC_AUTO_INSTALL=false
name=${ATODE_IOS_DEVICE:-iPhone 18 Pro}
runtime=com.apple.CoreSimulator.SimRuntime.iOS-27-2
output=$root/build/evidence/mobile-ios-swift-tests-output.txt
log=$root/build/mobile-ios-swift-tests.log
mkdir -p "$root/build/evidence"

device=$(xcrun simctl list devices available --json |
  python3 -c '
import json, sys
name, runtime = sys.argv[1:3]
for device in json.load(sys.stdin)["devices"].get(runtime, []):
    if device["name"] == name:
        print(device["udid"], device["state"])
        break
' "$name" "$runtime")
if [ -z "$device" ]; then
  echo "mobile-ios-test.sh: no available $name simulator with iOS 27.2." >&2
  exit 1
fi
udid=${device% *}
state=${device#* }
booted_here=no
if [ "$state" != Booted ]; then
  xcrun simctl boot "$udid"
  booted_here=yes
fi
trap 'if [ "$booted_here" = yes ]; then xcrun simctl shutdown "$udid" || true; fi' EXIT
xcrun simctl bootstatus "$udid" -b >/dev/null

# An integration test leaves its own target in Generated.xcconfig. Write
# the app's target again before Xcode builds the test host.
mise exec -- flutter pub get --enforce-lockfile --suppress-analytics >/dev/null
mise exec -- flutter build ios --config-only --simulator --debug --suppress-analytics >/dev/null

status=0
(
  cd ios
  xcodebuild test -workspace Runner.xcworkspace -scheme Runner \
    -configuration Debug -destination "id=$udid" \
    -only-testing:RunnerTests -parallel-testing-enabled NO \
    -derivedDataPath ../build/ios-tests
) >"$log" 2>&1 || status=$?

{
  echo "Atode mobile iOS Swift tests, $(date -u '+%Y-%m-%d %H:%M:%SZ')"
  echo "Commit: $(git rev-parse --short HEAD)"
  echo "Xcode: $(xcodebuild -version | tr '\n' ' ')"
  echo "Device: $name, iOS 27.2 ($udid)"
  # Swift Testing prints one line for each test, each suite and the run.
  grep -E '^(✔|✘) |^\*\* TEST ' "$log" || true
  if [ "$status" -eq 0 ]; then
    echo "PASS: the Swift tests passed."
  else
    echo "FAIL: xcodebuild exited $status. The full log is build/mobile-ios-swift-tests.log."
  fi
} | tee "$output"
exit "$status"
