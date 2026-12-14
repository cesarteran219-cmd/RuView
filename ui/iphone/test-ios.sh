#!/usr/bin/env bash
set -euo pipefail

ruview_source_dir="$(cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ruview_test_dir="$(mktemp -d "${TMPDIR:-/tmp}/ruview-iphone-tests.XXXXXX")"
trap 'rm -rf -- "$ruview_test_dir"' EXIT

cd -- "$ruview_source_dir"
xcodegen generate --spec project.yml
xcrun simctl list devices available --json > "$ruview_test_dir/devices.json"
ruview_sim_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
ruview_simulator="$(python3 - "$ruview_test_dir/devices.json" "$ruview_sim_sdk" <<'PY'
import json
import re
import sys

def version(value):
    parts = tuple(int(part) for part in re.findall(r"\d+", value))
    return (parts + (0, 0, 0))[:3]

with open(sys.argv[1], encoding="utf-8") as stream:
    device_map = json.load(stream)["devices"]
sdk_version = version(sys.argv[2])
candidates = []
for runtime, devices in device_map.items():
    if ".iOS-" not in runtime:
        continue
    runtime_version = version(runtime.split(".iOS-", 1)[1])
    if runtime_version > sdk_version or runtime_version < (16, 0, 0):
        continue
    for device in devices:
        if device.get("isAvailable") and device.get("name", "").startswith("iPhone"):
            candidates.append((runtime_version, "Pro Max" in device["name"], device["name"], device["udid"]))
if not candidates:
    raise SystemExit("No available iPhone simulator matches the selected Xcode SDK; select a runner with an installed iOS 16+ runtime.")
print(sorted(candidates, reverse=True)[0][3])
PY
)"

printf 'Testing on available iPhone simulator: %s\n' "$ruview_simulator"
xcodebuild \
  -project RuView.xcodeproj \
  -scheme RuView \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination "platform=iOS Simulator,id=$ruview_simulator" \
  -derivedDataPath "$ruview_test_dir/DerivedData" \
  -resultBundlePath "$ruview_test_dir/RuView-tests.xcresult" \
  -parallel-testing-enabled NO \
  -quiet \
  test \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY= \
  DEVELOPMENT_TEAM=

# Capture the app's first screen from the same simulator after passing tests.
# The preview is supplementary; a screenshot-service failure does not turn
# successful tests or a valid device build into a failed release.
mkdir -p "$ruview_source_dir/dist"
if xcrun simctl launch "$ruview_simulator" com.cesarteran219.ruview; then
  sleep 2
  if ! xcrun simctl io "$ruview_simulator" screenshot "$ruview_source_dir/dist/RuView-preview.png"; then
    printf '%s\n' 'Preview capture was unavailable; unit tests passed.' >&2
  fi
else
  printf '%s\n' 'Preview launch was unavailable; unit tests passed.' >&2
fi
