#!/bin/bash
# tools/t.sh <outdir> <scenario...>  - compile, then run scenarios in parallel; prints failures and script errors only
cd "$(dirname "$0")/.."; O=$1; shift; mkdir -p "$O"; C=$(NOIMP=1 bash tools/check.sh); [ -n "$C" ] && echo "$C" && exit 1
for t in "$@"; do (N=90 bash tools/g.sh ${T:-60} --test=$t --max=${M:-52} --out=$O $X > "$O/$t.log" 2>&1) & done; wait
for t in "$@"; do echo "== $t  $(grep RESULT "$O/$t.log" || echo 'DID NOT FINISH')"; grep -E -A1 "SCRIPT ERROR|FAIL|TIMEOUT|cannot place" "$O/$t.log" | grep -v "  ok \|^--\|leaked" | cut -c1-230 | awk '!a[$0]++' | head -${L:-14}; done
