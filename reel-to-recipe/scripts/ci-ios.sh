#!/usr/bin/env bash
# Build the Stills app and run its UI tests on an iOS Simulator (used by CI; also works locally).
# Usage: scripts/ci-ios.sh [package|build|test]
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-test}"

# Pick the newest installed Xcode 26 or later (CI runners ship several).
if [[ -d /Applications ]] && [[ -z "${DEVELOPER_DIR:-}" ]]; then
  best=""
  best_ver="0"
  for app in /Applications/Xcode*.app; do
    [[ -d "$app" ]] || continue
    ver=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist" 2>/dev/null || echo 0)
    (( ${ver%%.*} >= 26 )) || continue
    if [[ "$(printf '%s\n%s\n' "$best_ver" "$ver" | sort -V | tail -1)" == "$ver" ]]; then
      best="$app"
      best_ver="$ver"
    fi
  done
  if [[ -z "$best" ]]; then
    echo "error: Xcode 26 or later is required (iOS 26 SDK). Installed:" >&2
    ls -d /Applications/Xcode*.app >&2 || true
    exit 1
  fi
  export DEVELOPER_DIR="$best/Contents/Developer"
fi
echo "Using $(xcodebuild -version | tr '\n' ' ')"

if [[ "$MODE" == "package" ]]; then
  # Compile every StillsKit module (including the Apple-only ones) for the iOS Simulator.
  (cd Packages/StillsKit && xcodebuild -scheme StillsKit-Package -destination "generic/platform=iOS Simulator" \
     -derivedDataPath ../../DerivedData-pkg build) | tee package.log | grep -E "error:|BUILD" || true
  grep -q "BUILD SUCCEEDED" package.log
  exit 0
fi

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate --spec project.yml

COMMON=(-project Stills.xcodeproj -scheme Stills -derivedDataPath DerivedData
        CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)

if [[ "$MODE" == "build" ]]; then
  xcodebuild "${COMMON[@]}" -destination "generic/platform=iOS Simulator" build | tee build.log | grep -E "error:|warning: .*Stills|BUILD" || true
  grep -q "BUILD SUCCEEDED" build.log
  exit 0
fi

# Newest available iPhone simulator.
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
data = json.load(sys.stdin)["devices"]
best = None
for runtime, devices in data.items():
    if "iOS" not in runtime:
        continue
    ver = tuple(int(p) for p in runtime.split("iOS-")[-1].split("-") if p.isdigit())
    for d in devices:
        if d.get("isAvailable") and d["name"].startswith("iPhone"):
            key = (ver, d["name"])
            if best is None or key > best[0]:
                best = (key, d["udid"])
print(best[1] if best else "")
')
if [[ -z "$UDID" ]]; then
  echo "error: no available iPhone simulator" >&2
  exit 1
fi
echo "Testing on simulator $UDID"
xcodebuild "${COMMON[@]}" -destination "id=$UDID" test | tee test.log | grep -E "error:|Test Case|Executed|TEST" || true
grep -q "TEST SUCCEEDED" test.log
