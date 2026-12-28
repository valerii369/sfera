#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Sfera Guro

# Lays the source of the last commit out in a folder as other people get it:
# without history, plans and pictures. Usage: Tools/source-tree.sh <folder>
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$1"
mkdir -p "$OUT"
# Seven coin sounds come from Mixkit: its licence allows them inside the app,
# not next to the source.
git archive HEAD -- Sources Tests format Tools Resources build.sh Package.swift LICENSE NOTICE.txt README.md CHANGELOG.md .gitignore \
    ':(exclude)Resources/Sounds/SferaPay*' | tar -x -C "$OUT"
cat > "$OUT/ПРОЧТИ.txt" <<'T'
Исходный код Sfera Guro. Сборка: ./build.sh (нужны macOS 26 или новее и Xcode).
Звуков монет (Resources/Sounds/SferaPay*.m4a) здесь нет: лицензия Mixkit
разрешает их внутри программы, но не вместе с исходным кодом.
Программа собирается и работает без них, на их месте тишина.
T
