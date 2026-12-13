#!/bin/bash
set -euo pipefail
ROOT="/Users/davidsun/Documents/kimi/tasks/2026-12-11/18-43-21-c28ae257"
PKG="$ROOT/packaging"
DIST="$ROOT/dist"
APP="$DIST/TouchBar OS.app"
SDK=$(xcrun --show-sdk-path)
TARGET=arm64-apple-macos13.0
IDENTITY="-"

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

cd "$ROOT"
python3 "$PKG/prepare_activities_preset.py"
python3 -m json.tool "$PKG/activity-prototype.json" > /dev/null
mkdir -p "$ROOT/build"
bash build_classic.sh > "$ROOT/build/mtmr-studio-engine-build.log" 2>&1

swiftc -target "$TARGET" -sdk "$SDK" \
  "$ROOT/TouchIsland/Sources/IslandState.swift" \
  "$ROOT/TouchIsland/Sources/RealtimeIslandSource.swift" \
  "$ROOT/TouchIsland/Sources/MicrophoneModeController.swift" \
  "$ROOT/TouchIsland/Sources/CapsulePlugin.swift" \
  "$ROOT/TouchIsland/PluginTests/main.swift" \
  -o "$ROOT/build/capsule-plugin-tests" \
  -framework Cocoa -framework Foundation -framework AVFoundation
"$ROOT/build/capsule-plugin-tests" "$ROOT"

rm -rf "$DIST"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Studio" "$DIST/dmg"

swiftc -O -target "$TARGET" -sdk "$SDK" \
  "$ROOT/TouchIsland/Sources/IslandState.swift" \
  "$ROOT/TouchIsland/Sources/RealtimeIslandSource.swift" \
  "$ROOT/TouchIsland/Sources/MicrophoneModeController.swift" \
  "$ROOT/TouchIsland/Sources/CapsulePlugin.swift" \
  "$PKG/StudioLauncher.swift" \
  -o "$APP/Contents/MacOS/TouchBar OS" \
  -framework Cocoa -framework WebKit -framework AVFoundation

cp "$PKG/StudioInfo.plist" "$APP/Contents/Info.plist"
cp "$PKG/MTMRStudio.icns" "$APP/Contents/Resources/MTMRStudio.icns"
cp "$ROOT/app/server.py" "$ROOT/app/index.html" "$ROOT/app/logo.png" "$APP/Contents/Resources/Studio/"
cp "$PKG/activity-prototype.json" "$ROOT/TouchIsland/Plugins/capsule-plugin.json" "$APP/Contents/Resources/Studio/"
ditto --noextattr "$ROOT/build/mtmr-classic-build/MTMR.app" "$APP/Contents/Resources/MTMR Enhanced.app"

ENGINE="$APP/Contents/Resources/MTMR Enhanced.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.mtmr.studio.activities.engine" "$ENGINE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName TouchBar OS Engine" "$ENGINE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string TouchBar OS Engine" "$ENGINE/Contents/Info.plist" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName TouchBar OS Engine" "$ENGINE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 1.5-studio" "$ENGINE/Contents/Info.plist"
cp "$PKG/activity-prototype.json" "$ENGINE/Contents/Resources/defaultPreset.json"
/usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$ENGINE/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Delete :SUPublicDSAKeyFile" "$ENGINE/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Delete :SUPublicEDKey" "$ENGINE/Contents/Info.plist" 2>/dev/null || true

# Stage outside iCloud Drive / FileProvider for deterministic strict codesign and DMG creation.
STAGE="$(mktemp -d /tmp/mtmr-studio-sign.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
STAGE_APP="$STAGE/TouchBar OS.app"
STAGE_ENGINE="$STAGE_APP/Contents/Resources/MTMR Enhanced.app"
STAGE_DMG="$STAGE/dmg"
mkdir -p "$STAGE_DMG"

ditto --noextattr "$APP" "$STAGE_APP"
xattr -cr "$STAGE_APP"
python3 "$PKG/clean_code_dirs.py" "$STAGE_APP"
python3 "$PKG/clean_xattrs.py" "$STAGE_APP"
clean_engine_metadata "$STAGE_ENGINE"
codesign --force --deep --timestamp=none --sign "$IDENTITY" "$STAGE_ENGINE"
codesign --verify --deep --strict "$STAGE_ENGINE"
xattr -cr "$STAGE_APP"
python3 "$PKG/clean_code_dirs.py" "$STAGE_APP"
python3 "$PKG/clean_xattrs.py" "$STAGE_APP"
codesign --force --timestamp=none --sign "$IDENTITY" "$STAGE_APP"
codesign --verify --deep --strict --verbose=2 "$STAGE_APP"

ditto --noextattr "$STAGE_APP" "$STAGE_DMG/TouchBar OS.app"
codesign --verify --deep --strict "$STAGE_DMG/TouchBar OS.app"
ln -s /Applications "$STAGE_DMG/Applications"
hdiutil create -volname "TouchBar OS" -srcfolder "$STAGE_DMG" -ov -format UDZO \
  "$STAGE/TouchBar-OS-2.1.dmg" > "$ROOT/build/mtmr-studio-dmg.log"
hdiutil verify "$STAGE/TouchBar-OS-2.1.dmg"

rm -rf "$APP" "$DIST/dmg" "$DIST/TouchBar-OS-2.1.dmg" "$DIST/MTMR-Studio-2.1.dmg" "$DIST/MTMR Studio Activities.app"
ditto --noextattr "$STAGE_APP" "$APP"
cp "$STAGE/TouchBar-OS-2.1.dmg" "$DIST/TouchBar-OS-2.1.dmg"
hdiutil verify "$DIST/TouchBar-OS-2.1.dmg"
clean_engine_metadata "$ENGINE"
xattr -d 'com.apple.fileprovider.fpfs#P' "$APP" 2>/dev/null || true
xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
xattr -d com.apple.ResourceFork "$APP" 2>/dev/null || true

printf '\nBUILD OK\n%s\n%s\n' "$APP" "$DIST/TouchBar-OS-2.1.dmg"
