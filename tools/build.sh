#!/bin/bash
# tools/build.sh - release export (one self-contained exe) plus the zip to hand to other people
cd "$(dirname "$0")/.."; G=../engine/godot/Godot_v4.7.2-stable_win64_console.exe; T=../engine/templates/windows_release_x86_64.exe; V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
[ -f $T ] || { echo "missing $T (from Godot_v4.7.2-stable_export_templates.tpz)"; exit 1; }
C=$(bash tools/check.sh); [ -n "$C" ] && echo "$C" && exit 1
mkdir -p build/new; rm -f build/new/FallowCounty.exe build/new/LICENSES.txt; timeout 110 $G --headless --path . --export-release Windows build/new/FallowCounty.exe </dev/null 2>&1 | grep -E "ERROR|WARNING|rror:" | head -12
[ "$(stat -c %s build/new/FallowCounty.exe 2>/dev/null || echo 0)" -gt 150000000 ] || { echo "export failed (game data not inside the exe)"; exit 1; }
timeout 30 $G --headless --path . --script tools/licenses.gd -- "$(cygpath -m "$PWD/build/new/LICENSES.txt")" >/dev/null 2>&1; [ -s build/new/LICENSES.txt ] || { echo "licence file missing"; exit 1; }
python tools/package_release.py build/new build || exit 1
ls -la build
