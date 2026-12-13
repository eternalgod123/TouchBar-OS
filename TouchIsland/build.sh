#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/TouchIsland"
OUT="$ROOT/build/touch-island"
APP="$OUT/TouchIsland.app"
SDK="$(xcrun --show-sdk-path)"
TARGET="arm64-apple-macos13.0"

rm -rf "$OUT"
mkdir -p "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -target "$TARGET" -sdk "$SDK" \
  "$PROJECT/Sources/IslandState.swift" \
  "$PROJECT/Sources/IslandPreviewModel.swift" \
  "$PROJECT/Sources/RealtimeIslandSource.swift" \
  "$PROJECT/Sources/MicrophoneModeController.swift" \
  "$PROJECT/Sources/IslandViews.swift" \
  "$PROJECT/Sources/main.swift" \
  -o "$APP/Contents/MacOS/TouchIsland" \
  -framework Cocoa -framework SwiftUI -framework Combine -framework AVFoundation

cp "$PROJECT/Info.plist" "$APP/Contents/Info.plist"
cp "$PROJECT/PreviewResources/"*.png "$APP/Contents/Resources/"
plutil -lint "$APP/Contents/Info.plist"

xattr -cr "$APP"
codesign --force --timestamp=none --sign - "$APP"
codesign --verify --deep --verbose=2 "$APP"

swiftc -target "$TARGET" -sdk "$SDK" \
  "$PROJECT/Sources/IslandState.swift" "$PROJECT/Sources/RealtimeIslandSource.swift" \
  "$PROJECT/Tests/main.swift" -o "$OUT/island-state-tests"
"$OUT/island-state-tests" "$ROOT/reference/system-components/island-real-live-validation-capture.log"
"$APP/Contents/MacOS/TouchIsland" --render-preview "$OUT/TouchIsland-preview.png"
"$APP/Contents/MacOS/TouchIsland" --render-preview "$OUT/TouchIsland-access.png" access
"$APP/Contents/MacOS/TouchIsland" --render-preview "$OUT/TouchIsland-activity.png" activity
"$APP/Contents/MacOS/TouchIsland" --self-test-ui "$OUT/TouchIsland-live-access.png"
"$APP/Contents/MacOS/TouchIsland" --self-test-realtime "$OUT/TouchIsland-realtime.png"

printf '\nBUILD OK\n%s\n%s\n' "$APP" "$OUT/TouchIsland-preview.png"
