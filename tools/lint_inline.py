# Flags one-line compounds that GDScript nests differently from how they read:
#  A) `... if c: a; if d: b; e` -> e belongs to the inner if      B) a line ending in a nested inline if, followed by else/elif
import re,glob,sys
def split(s):
    o=[];d=0;q=None;c=''
    i=0
    while i<len(s):
        ch=s[i]
        if q:
            c+=ch
            if ch=='\\': c+=s[i+1]; i+=1
            elif ch==q: q=None
        elif ch in '"\'': q=ch; c+=ch
        elif ch=='#': break
        elif ch in '([{': d+=1; c+=ch
        elif ch in ')]}': d-=1; c+=ch
        elif ch==';' and d==0: o.append(c.strip()); c=''
        else: c+=ch
        i+=1
    o.append(c.strip()); return o
def heads(st): # number of inline block headers opened by a statement
    n=0;d=0;q=None;t='';
    for ch in st:
        if q: q=None if ch==q else q; t+='x'; continue
        if ch in '"\'': q=ch; t+='x'; continue
        if ch in '([{': d+=1
        if ch in ')]}': d-=1
        t+=ch if d==0 and ch not in ')]}' else 'x'
    return len(re.findall(r'(?:^|: ?)(?:if|elif|for|while|else)\b',t))
for f in sorted(glob.glob('src/**/*.gd',recursive=True)):
    L=open(f,encoding='utf8').read().split('\n')
    for i,l in enumerate(L):
        b=l.lstrip('\t'); ind=len(l)-len(b)
        if b.startswith('func') and '->' in b: b=b.split(':',1)[1].strip() if False else b
        S=split(b)
        for k,st in enumerate(S[1:],1):
            if re.match(r'(if|for|while) ',st) and k<len(S)-1 and heads(S[0])>=0: print(f'A {f}:{i+1}: ...{st[:60]} || {S[k+1][:50]}')
        nx=L[i+1] if i+1<len(L) else ''; nb=nx.lstrip('\t')
        if len(nx)-len(nb)==ind and re.match(r'(else|elif)\b',nb) and sum(heads(s) for s in S)>=2: print(f'B {f}:{i+1}: {b[:90]} // {nb[:40]}')
