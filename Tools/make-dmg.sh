#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint

# Packages the built app into a styled, distributable DMG
# (dist/Sfera-Guro-<version>.dmg): a window with the app icon, an arrow and
# the Applications folder for drag-and-drop install. Run ./build.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Sfera Guro"
APP="build/stage/$APP_NAME.app"
VOLUME="$APP_NAME"
STAGING=""
WORK=""
MOUNT=""

cleanup() {
    if [[ -n "$MOUNT" ]]; then
        hdiutil detach "$MOUNT" -quiet 2>/dev/null \
            || hdiutil detach "$MOUNT" -force -quiet 2>/dev/null \
            || true
    fi
    [[ -n "$STAGING" ]] && rm -rf "$STAGING"
    [[ -n "$WORK" ]] && rm -rf "$WORK"
}
trap cleanup EXIT

if [[ ! -d "$APP" ]]; then
    echo "✗ $APP not found — run ./build.sh first" >&2
    exit 1
fi
xattr -cr "$APP"
codesign --verify --deep --strict "$APP"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
OUT="dist/Sfera-Guro-$VERSION.dmg"

echo "▸ Rendering installer background…"
swift Tools/MakeDMGBackground.swift build/dmg-background.png

echo "▸ Staging DMG contents…"
STAGING="$(mktemp -d)"
ditto "$APP" "$STAGING/$APP_NAME.app"
xattr -cr "$STAGING/$APP_NAME.app"
codesign --verify --deep --strict "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"
mkdir "$STAGING/.background"
cp build/dmg-background.png "$STAGING/.background/background.png"

echo "▸ Creating writable image…"
WORK="$(mktemp -d)"
RW="$WORK/rw.dmg"
# Clear any stale mount left by a previous attempt on the same runner.
hdiutil detach "/Volumes/$VOLUME" -force 2>/dev/null || true
# hdiutil can fail transiently on CI runners; retry a few times. No -quiet, so a
# real error is visible in the build log rather than swallowed.
created=0
for attempt in 1 2 3; do
    if hdiutil create -volname "$VOLUME" -srcfolder "$STAGING" -fs HFS+ -format UDRW -ov "$RW"; then
        created=1
        break
    fi
    echo "  hdiutil create failed (attempt $attempt of 3), retrying…" >&2
    rm -f "$RW"
    sleep 3
done
if [[ $created -ne 1 ]]; then
    echo "✗ Could not create the disk image after 3 attempts" >&2
    exit 1
fi
ATTACH_OUTPUT="$(hdiutil attach "$RW" -nobrowse)"
MOUNT="$(printf '%s\n' "$ATTACH_OUTPUT" | awk '/\/Volumes\// {print substr($0, index($0, "/Volumes/")); exit}')"
if [[ -z "$MOUNT" || ! -d "$MOUNT" ]]; then
    echo "✗ Could not find mounted volume in hdiutil output" >&2
    printf '%s\n' "$ATTACH_OUTPUT" >&2
    exit 1
fi

echo "▸ Arranging window (icons, arrow, background)…"
# The icons stay near the middle so both are in view even when Finder adds its
# sidebar. Finder lays out the window and writes it down in .DS_Store when it closes.
# It can close before it has written, so what was written is read back.
arrange() {
    osascript <<APPLESCRIPT &
tell application "Finder"
    tell disk "$VOLUME"
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 920, 588}
        set theOptions to the icon view options of container window
        set arrangement of theOptions to not arranged
        set icon size of theOptions to 144
        set text size of theOptions to 16
        set background picture of theOptions to file ".background:background.png"
        set position of item "$APP_NAME.app" of container window to {235, 210}
        set position of item "Applications" of container window to {485, 210}
        update without registering applications
        delay 2
        close
        delay 1
    end tell
end tell
APPLESCRIPT
    local pid=$!
    for _ in {1..25}; do
        kill -0 "$pid" 2>/dev/null || { wait "$pid"; return; }
        sleep 1
    done
    kill "$pid" 2>/dev/null || true
    return 1
}

arranged() {
    /usr/bin/python3 - "$1" <<'PYTHON'
import plistlib, sys
data = open(sys.argv[1], "rb").read()
start = data.find(b"icvpblob") + 8
size = int.from_bytes(data[start:start + 4], "big")
view = plistlib.loads(data[start + 4:start + 4 + size])
sys.exit(0 if view.get("iconSize") == 144 and view.get("backgroundType") == 2 else 1)
PYTHON
}

styled=0
for attempt in 1 2 3; do
    arrange || true
    sync
    if arranged "$MOUNT/.DS_Store" 2>/dev/null; then
        cp "$MOUNT/.DS_Store" "$WORK/layout"
        styled=1
        break
    fi
    echo "  Finder did not keep the layout (attempt $attempt of 3)" >&2
done
if [[ $styled -ne 1 ]]; then
    echo "✗ The installer window has no layout; the file was not made" >&2
    exit 1
fi

sync
hdiutil detach "$MOUNT" -quiet \
    || hdiutil detach "$MOUNT" -force -quiet
MOUNT=""

# Finder may write its own idea of the window once more while it lets go of
# the disk, so the good layout goes back in where Finder does not look.
MOUNT="$WORK/mount"
mkdir "$MOUNT"
hdiutil attach "$RW" -nobrowse -noautoopen -mountpoint "$MOUNT" -quiet
cp "$WORK/layout" "$MOUNT/.DS_Store"
sync
hdiutil detach "$MOUNT" -quiet || hdiutil detach "$MOUNT" -force -quiet
MOUNT=""

echo "▸ Compressing…"
mkdir -p dist
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT" -quiet

# The updater accepts only a disk image signed by the same signer as the app.
SIGNER="$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=//p' | head -1)"
if [[ -n "$SIGNER" ]]; then
    codesign --force --sign "$SIGNER" "$OUT"
    codesign --verify --strict "$OUT"
fi

MOUNT="$WORK/mount"
hdiutil attach "$OUT" -readonly -nobrowse -noautoopen -mountpoint "$MOUNT" -quiet
arranged "$MOUNT/.DS_Store" || { echo "✗ The finished file lost its layout" >&2; exit 1; }
codesign --verify --deep --strict "$MOUNT/$APP_NAME.app"
hdiutil detach "$MOUNT" -quiet || hdiutil detach "$MOUNT" -force -quiet
MOUNT=""

echo "✓ DMG ready: $OUT"
