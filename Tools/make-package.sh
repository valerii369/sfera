#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Sfera Guro

# Puts together what is given to another person: the installer, the source
# code the licence asks for and the instruction. Run Tools/make-dmg.sh first.
# The source is the last commit, without history, plans and pictures.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
DMG="dist/Sfera-Guro-$VERSION.dmg"
NAME="Sfera Guro $VERSION"
SOURCE="Sfera-Guro-$VERSION-source"
[[ -f "$DMG" ]] || { echo "✗ $DMG not found: run Tools/make-dmg.sh first" >&2; exit 1; }
[[ -z "$(git status --porcelain -- Sources Resources Tools Tests build.sh Package.swift LICENSE NOTICE.txt)" ]] \
    || { echo "✗ commit first: the source must match the installer" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/$NAME" "$WORK/$SOURCE"
zsh Tools/source-tree.sh "$WORK/$SOURCE"
cp "$DMG" "$WORK/$NAME/"
sed "s/ВЕРСИЯ/$VERSION/" "Tools/package/Как установить.txt" > "$WORK/$NAME/Как установить.txt"
(cd "$WORK" && ditto -c -k --norsrc --keepParent "$SOURCE" "$NAME/Исходный код.zip")
rm -f "dist/$NAME.zip"
(cd "$WORK" && ditto -c -k --norsrc --keepParent "$NAME" out.zip)
mv "$WORK/out.zip" "dist/$NAME.zip"
echo "✓ dist/$NAME.zip"
