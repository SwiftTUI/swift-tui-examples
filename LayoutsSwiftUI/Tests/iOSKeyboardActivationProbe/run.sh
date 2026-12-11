#!/bin/sh

# Runs the iOS half of SwiftUI reference experiment 8 (plan item B2) in an iOS
# Simulator. Run it from anywhere:
#
#   LayoutsSwiftUI/Tests/iOSKeyboardActivationProbe/run.sh
#
# It generates the Xcode project into LayoutsSwiftUI/.build (not committed),
# makes a simulator of its own, so that it does not touch a simulator that
# another job uses, runs the UI tests and deletes the simulator. The raw
# measurements are the lines that start with "[swiftui-reference]". The exit
# status is the exit status of `xcodebuild test`.
#
# Needs Xcode, XcodeGen (`xcodegen` on PATH) and an iOS Simulator runtime.
#
# Environment:
#   PROBE_DEVICE_TYPE           simulator device type (default: iPhone 18 Pro)
#   PROBE_RUNTIME               simulator runtime identifier (default: the
#                               newest iOS runtime)
#   PROBE_FULL_KEYBOARD_ACCESS  1 turns on Full Keyboard Access in the new
#                               simulator. The focus test then prints its log
#                               and asserts nothing.

set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
build="$here/../../.build/ios-keyboard-activation-probe"
device_type=${PROBE_DEVICE_TYPE:-"iPhone 18 Pro"}
runtime=${PROBE_RUNTIME:-$(
  xcrun simctl list runtimes | awk '/^iOS/ && $NF ~ /iOS-[0-9]+-[0-9]+$/ { id = $NF } END { print id }'
)}

mkdir -p "$build"
xcodegen generate --quiet --spec "$here/project.yml" --project "$build" --project-root "$here"

udid=$(xcrun simctl create "swiftui-reference-probe" "$device_type" "$runtime")
trap 'xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true; xcrun simctl delete "$udid" >/dev/null 2>&1 || true' EXIT

if [ "${PROBE_FULL_KEYBOARD_ACCESS:-0}" = 1 ]; then
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" >/dev/null
  xcrun simctl spawn "$udid" defaults write com.apple.Accessibility FullKeyboardAccessEnabled -bool true
  xcrun simctl shutdown "$udid"
  # xcodebuild gives the test runner each TEST_RUNNER_ variable without the prefix.
  export TEST_RUNNER_PROBE_FULL_KEYBOARD_ACCESS=1
fi

rc=0
xcodebuild test \
  -project "$build/KeyboardActivationProbe.xcodeproj" \
  -scheme KeyboardActivationProbe \
  -destination "platform=iOS Simulator,id=$udid" \
  -derivedDataPath "$build/DerivedData" \
  -parallel-testing-enabled NO \
  -jobs 6 \
  >"$build/xcodebuild.log" 2>&1 || rc=$?

grep -E '^\[swiftui-reference\]|Test Case .* (passed|failed|skipped)|error:|Executed [0-9]+ tests|\*\* TEST' \
  "$build/xcodebuild.log" || true
echo "The full log is $build/xcodebuild.log"
exit "$rc"
