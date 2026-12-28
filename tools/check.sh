#!/bin/bash
# tools/check.sh - import once, auto-fix untyped inference errors, list anything left
cd "$(dirname "$0")/.."; G=../engine/godot/Godot_v4.7.2-stable_win64_console.exe
LOG=$(cygpath -m "${TMPDIR:-/tmp}/fc.log")
[ -z "$NOIMP" ] && timeout 100 $G --headless --path . --import </dev/null >/dev/null 2>&1
for r in 1 2 3 4 5; do
 timeout 60 $G --headless --path . --quit-after 2 -- --check </dev/null > "$LOG" 2>&1
 python - "$LOG" <<'P' || break
import re,os
import sys
s=open(sys.argv[1],encoding='utf8',errors='replace').read()
E=re.findall(r'(?:Parse|Compile) Error: (.*)\n\s+at: GDScript::reload \(res://(.*?):(\d+)\)',s); n=0
for m,f,l in dict.fromkeys(E):
    q=re.search(r'Cannot infer the type of "(\w+)"',m)
    if q:
        L=open(f,encoding='utf8').read().split('\n'); i=int(l)-1; t=re.sub(r'var '+q[1]+r':=','var '+q[1]+'=',L[i])
        if t!=L[i]: L[i]=t; n+=1; open(f,'w',encoding='utf8',newline='\n').write('\n'.join(L))
    elif 'global class' not in m and 'depended' not in m: print(f+':'+l,m[:200])
raise SystemExit(0 if n else 1)
P
done
grep -A3 "SHADER ERROR" "$LOG" | head -12
