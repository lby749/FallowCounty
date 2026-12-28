#!/bin/bash
# tools/g.sh <seconds> [game args]  - registers scripts, then runs the game off-screen with trimmed output
cd "$(dirname "$0")/.."; G=../engine/godot/Godot_v4.7.2-stable_win64_console.exe; T=$1; shift

timeout $T $G --path . --headless -- "$@" </dev/null 2>&1 | grep -vE "^$|GDScript backtrace|^ +[0-9]+ \||^ +\[|^Godot|Vulkan|D3D12|main/main" | cut -c1-240 | awk '++a[$0]<3' | head -${N:-40}
