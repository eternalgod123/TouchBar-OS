#!/bin/bash
# 经典版 MTMR + 居中 Dock 补丁：手动编译（无 Xcode）
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC="$ROOT/mtmr-classic-src"
OUT="$ROOT/build/mtmr-classic-build"
APP="$OUT/MTMR.app"
SDK=$(xcrun --show-sdk-path)
TARGET=arm64-apple-macos13.0

clean_engine_metadata() {
  local engine="$1"
  local paths=(
    "$engine"
    "$engine/Contents/Resources/Base.lproj/Main.storyboardc"
    "$engine/Contents/Frameworks/Sparkle.framework"
    "$engine/Contents/Frameworks/Sparkle.framework/Updater.app"
    "$engine/Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app"
    "$engine/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Downloader.xpc"
    "$engine/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Installer.xpc"
  )
  local path
  local pass
  for pass in 1 2; do
    for path in "${paths[@]}"; do
      [ -e "$path" ] || continue
      xattr -d 'com.apple.fileprovider.fpfs#P' "$path" 2>/dev/null || true
      xattr -d com.apple.FinderInfo "$path" 2>/dev/null || true
      xattr -d com.apple.ResourceFork "$path" 2>/dev/null || true
    done
  done
}

rm -rf "$OUT"
mkdir -p "$OUT/obj" "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

RESOURCES="$SRC/MTMR/Resources-official"
[ -f "$RESOURCES/Assets.car" ]
[ -f "$RESOURCES/Base.lproj/Main.storyboardc/Info.plist" ]
[ -f "$RESOURCES/AppIcon.icns" ]

echo "== objc =="
for f in "$SRC/MTMR/CBridge/"*.m; do
  [ -e "$f" ] || continue
  clang -c -fobjc-arc -fmodules -fmodules-cache-path="$OUT/module-cache" \
    -O2 -target "$TARGET" -isysroot "$SDK" \
    -include Cocoa/Cocoa.h \
    -I"$SRC/MTMR/CBridge" "$f" -o "$OUT/obj/$(basename "$f").o"
done
echo "== c =="
for f in "$SRC/MTMR/CBridge/"*.c; do
  [ -e "$f" ] || continue
  clang -c -O2 -target "$TARGET" -isysroot "$SDK" \
    -I"$SRC/MTMR/CBridge" "$f" -o "$OUT/obj/$(basename "$f").o"
done

echo "== swift =="
cd "$SRC"
# shellcheck disable=SC2046
swiftc -O -target "$TARGET" -sdk "$SDK" \
  -import-objc-header "$SRC/MTMR/CBridge/TouchBarPrivateApi-Bridging.h" \
  $(find MTMR -name '*.swift' -not -path 'MTMR/Customizer/*') \
  MTMR/Customizer/JSONValue.swift \
  "$ROOT/TouchIsland/Sources/IslandState.swift" \
  "$ROOT/TouchIsland/Sources/IslandPreviewModel.swift" \
  "$ROOT/TouchIsland/Sources/RealtimeIslandSource.swift" \
  "$ROOT/TouchIsland/Sources/MicrophoneModeController.swift" \
  "$ROOT/TouchIsland/Sources/IslandViews.swift" \
  "$OUT/obj/"*.o \
  -o "$APP/Contents/MacOS/MTMR" \
  -F "$SRC" -F "$SDK/System/Library/PrivateFrameworks" -framework Sparkle \
  -framework Cocoa -framework Carbon -framework IOKit \
  -framework CoreGraphics -framework CoreLocation -framework CoreWLAN \
  -framework AVFoundation -framework WebKit -framework SwiftUI \
  -framework ServiceManagement -framework MultitouchSupport \
  -framework CoreDisplay -framework DFRFoundation -framework CoreBrightness \
  -framework MediaRemote \
  -lc++ \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks

echo "== Info.plist =="
cp "$SRC/MTMR/Info.plist" "$APP/Contents/Info.plist"
for key in CFBundleExecutable CFBundleName; do
  /usr/libexec/PlistBuddy -c "Set :$key MTMR" "$APP/Contents/Info.plist"
done
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.toxblh.mtmr" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion 13.0" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 0.29.1-kimi" "$APP/Contents/Info.plist"

echo "== Sparkle =="
cp -R "$SRC/Sparkle.framework" "$APP/Contents/Frameworks/"

echo "== resources（整体复用官方包） =="
ditto --noextattr "$RESOURCES" "$APP/Contents/Resources"

echo "== codesign =="
# Stage outside iCloud Drive / FileProvider so fileproviderd cannot re-stamp fpfs#P/FinderInfo mid-sign.
STAGE="$(mktemp -d /tmp/mtmr-classic-sign.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
ditto --noextattr "$APP" "$STAGE/MTMR.app"
xattr -rc "$STAGE/MTMR.app"
python3 "$ROOT/packaging/clean_code_dirs.py" "$STAGE/MTMR.app"
python3 "$ROOT/packaging/clean_xattrs.py" "$STAGE/MTMR.app"
clean_engine_metadata "$STAGE/MTMR.app"
codesign --force --deep --timestamp=none --sign - "$STAGE/MTMR.app"
codesign --verify --deep --strict --verbose=2 "$STAGE/MTMR.app"
rm -rf "$APP"
ditto --noextattr "$STAGE/MTMR.app" "$APP"
clean_engine_metadata "$APP"
echo "BUILD OK: $APP"
