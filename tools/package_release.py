"""Build a distributable from an already-exported, self-contained Windows EXE."""
from pathlib import Path
import hashlib
import re
import shutil
import sys
import zipfile
from fieldbook import make as make_fieldbook

ROOT = Path(__file__).resolve().parent.parent
VERSION = re.search(r'^config/version="([^"]+)"', (ROOT / "project.godot").read_text(encoding="utf-8"), re.M).group(1)

def pack(stage: Path, out: Path) -> Path:
    out.mkdir(parents=True,exist_ok=True)
    exe=stage/"FallowCounty.exe"
    assert exe.stat().st_size>150_000_000 and (stage/"LICENSES.txt").stat().st_size>20_000
    shutil.copy2(ROOT / "CREDITS.txt", stage / "CREDITS.txt")
    for src,name in [("tools/dist/readme.txt","使用说明.txt"), ("docs/COOP.md","联机指南.txt")]:
        text=(ROOT/src).read_text(encoding="utf8")
        if src.endswith(".md"):
            text=re.sub(r'\[([^\]]+)\]\(([^)]+)\)',r'\1 (\2)',text)
            text=re.sub(r'^#+ +','',text,flags=re.M).replace('**','')
        (stage/name).write_bytes(text.replace('\n','\r\n').encode("utf-8-sig"))
    (stage/"兼容模式.bat").write_bytes((ROOT/"tools/dist/compat.bat").read_bytes())
    make_fieldbook(stage/"制作图鉴.html")
    listing=["制作图鉴.html","FallowCounty.exe","CREDITS.txt","LICENSES.txt","兼容模式.bat","使用说明.txt","联机指南.txt"]
    target=out/f"FallowCounty-{VERSION}-win64.zip"
    tmp=target.with_name(target.name+".tmp")
    with zipfile.ZipFile(tmp,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for key in listing: z.write(stage/key,"FallowCounty/"+key)
    with zipfile.ZipFile(tmp) as z:
        assert z.testzip() is None and len(z.namelist())==len(listing)
        digest=hashlib.sha256(exe.read_bytes()).hexdigest()
        assert digest==hashlib.sha256(z.read("FallowCounty/FallowCounty.exe")).hexdigest()
    tmp.replace(target)
    for name in listing:
        if (stage/name).resolve()!=(out/name).resolve():
            shutil.copy2(stage/name,out/name)
    print("Standalone EXE",exe.stat().st_size,digest)
    print("ZIP",target.stat().st_size,hashlib.sha256(target.read_bytes()).hexdigest())
    return target

if __name__=="__main__":
    if len(sys.argv)!=3: raise SystemExit("python tools/package_release.py <export-directory> <output-directory>")
    pack(Path(sys.argv[1]),Path(sys.argv[2]))
