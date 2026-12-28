#!/bin/bash
# tools/regress.sh <outdir> <scenario...> - runs scenarios in parallel against the packaged build/FallowCounty.exe
cd "$(dirname "$0")/../build"; O=$1; shift; mkdir -p "$O"
for t in "$@"; do (timeout 62 ./FallowCounty.exe --headless -- --test=$t --max=${M:-55} --out="$O" > "$O/$t.log" 2>&1; echo "exit $?" >> "$O/$t.log") & done; wait
for t in "$@"; do echo "$(grep RESULT "$O/$t.log" || echo "$t NO RESULT")  $(tail -1 "$O/$t.log")"; grep -h -E "FAIL|SCRIPT ERROR" "$O/$t.log" | head -4; done
