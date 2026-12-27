#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Sfera Guro

# Puts the version in Resources/Info.plist on the public page, where the
# program looks for updates: the source as one commit, without this project's
# history, and the installer from dist as a release. Anyone can then see it.
#   Tools/publish.sh --check   only shows what would go out
#   Tools/publish.sh           publishes
set -euo pipefail
cd "$(dirname "$0")/.."

PUBLIC="valerii369/sfera"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
TAG="v$VERSION"
DMG="dist/Sfera-Guro-$VERSION.dmg"
fail() { echo "✗ $1" >&2; exit 1; }

WORK="$(mktemp -d)"
MOUNT=""
trap '[[ -z "$MOUNT" ]] || hdiutil detach "$MOUNT" -quiet || true; rm -rf "$WORK"' EXIT

[[ -f "$DMG" ]] || fail "$DMG not found: run Tools/make-dmg.sh first"
[[ -z "$(git status --porcelain)" ]] || fail "commit first: the source must match the installer"
codesign --verify --strict "$DMG" || fail "the installer is not signed"
MOUNT="$WORK/mount"; mkdir "$MOUNT"
hdiutil attach "$DMG" -readonly -nobrowse -noautoopen -mountpoint "$MOUNT" -quiet
INSIDE="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$MOUNT/Sfera Guro.app/Contents/Info.plist")"
codesign --verify --deep --strict "$MOUNT/Sfera Guro.app" || fail "the program inside is not signed"
hdiutil detach "$MOUNT" -quiet; MOUNT=""
[[ "$INSIDE" == "$VERSION" ]] || fail "the installer holds $INSIDE, not $VERSION"

awk -v v="## [$VERSION]" 'index($0, v) == 1 {on = 1; next} /^## \[/ {on = 0} on' CHANGELOG.md > "$WORK/notes.md"
# On the page the sections are named in Russian; the program reads both.
sed -i '' -e 's/^### Summary$/### Коротко/' -e 's/^### Added$/### Новое/' \
    -e 's/^### Changed$/### Изменено/' -e 's/^### Fixed$/### Исправлено/' "$WORK/notes.md"
[[ -s "$WORK/notes.md" ]] || fail "CHANGELOG.md says nothing about $VERSION"

zsh Tools/source-tree.sh "$WORK/source"
FOUND="$(grep -rlIiE "$(whoami)|/Users/$(whoami)|[a-z0-9._]+@gmail\.com" "$WORK/source" || true)"
[[ -z "$FOUND" ]] || fail "personal details in: $FOUND"

echo "Sfera Guro $VERSION → https://github.com/$PUBLIC"
echo "  installer: $(du -h "$DMG" | cut -f1)   source: $(find "$WORK/source" -type f | wc -l | tr -d ' ') files, no history"
sed 's/^/  | /' "$WORK/notes.md"
[[ "${1:-}" == "--check" ]] && exit 0

[[ "$(gh repo view "$PUBLIC" --json visibility -q .visibility)" == PUBLIC ]] || fail "$PUBLIC is not public"
gh release view "$TAG" -R "$PUBLIC" >/dev/null 2>&1 && fail "$TAG is already out"
git clone -q "https://github.com/$PUBLIC.git" "$WORK/page"
# The page has one plain line of versions; the working project has more.
[[ -z "$(git -C "$WORK/page" ls-files | grep -E '^(docs/|План)' || true)" ]] || fail "$PUBLIC holds the working project"
mv "$WORK/page/.git" "$WORK/source/.git"
cd "$WORK/source"
git config user.name "Sfera Guro"
git config user.email "valerii369@users.noreply.github.com"
git add -A
git commit -qm "Sfera Guro $VERSION"
git push -q origin HEAD:main
cd - >/dev/null
gh release create "$TAG" "$DMG" -R "$PUBLIC" --target main --title "Sfera Guro $VERSION" --notes-file "$WORK/notes.md" --latest

# What the program itself will see, without any sign-in.
curl -fsS "https://api.github.com/repos/$PUBLIC/releases/latest" | /usr/bin/python3 -c '
import json, os, sys
release = json.load(sys.stdin)
sizes = [a["size"] for a in release["assets"] if a["name"].endswith(".dmg")]
sys.exit(0 if release["tag_name"] == sys.argv[1] and sizes == [os.path.getsize(sys.argv[2])] else 1)' "$TAG" "$DMG" \
    || fail "the page does not offer $VERSION yet"
echo "✓ $VERSION is out"
