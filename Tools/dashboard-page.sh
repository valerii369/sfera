#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Sfera Guro
# The dashboard's page with its fonts inside it: the page may not open other
# files or the network, so they travel as data. Usage: dashboard-page.sh OUT.html
# [PAGE]: dashboard (as it was) or looks (the new ones).
set -euo pipefail
out="${1:A}"
cd "${0:A:h}/../Resources/Dashboard"
page="${2:-dashboard}.html"
[[ "$(grep -c '^<style>$' "$page")" == 1 ]] || { echo "✗ $page: one <style> line expected" >&2; exit 1; }
face() {   # family, weights, the rest of the rule, file
    local kind=truetype type=ttf
    [[ "$4" == *.woff2 ]] && kind=woff2 type=woff2
    printf '@font-face{font-family:"%s";font-weight:%s;%ssrc:url(data:font/%s;base64,%s) format("%s")}\n' \
        "$1" "$2" "$3" "$type" "$(base64 -i "$4" | tr -d '\n')" "$kind"
}
{
    sed '/^<style>$/q' "$page"
    if [[ "$page" == looks.html ]]; then
        # Its second font, PT Mono, is a part of macOS: the page asks for it by name.
        face "Tektur" "400 900" "font-stretch:100%;" fonts/Tektur.ttf
    else
        face "Tektur" "400 900" "font-stretch:75% 100%;" fonts/Tektur.ttf
        face "Sofia Sans Semi Condensed" "1 1000" "" fonts/SofiaSansSemiCondensed.ttf
    fi
    sed '1,/^<style>$/d' "$page"
} > "$out"
