"""Cross-check the physical item, recipe, construction and loot tables offline."""
from pathlib import Path
from collections import Counter

ROOT = Path(__file__).resolve().parents[1] / "data"
def table(name):
    lines = (ROOT / (name+".txt")).read_text(encoding="utf8").splitlines()
    rows = [s.strip().split("|") for s in lines if s.strip() and not s.startswith("#")]
    keys = Counter(row[0] for row in rows)
    assert max(keys.values()) == 1, (name, [i for i in keys if keys[i] > 1])
    return rows

def pieces(spec):
    for term in spec.split(","):
        if term=="-":
            continue
        key, _, n=term.partition("*")
        assert not n or int(n)>0, term
        yield key

def check():
    items = {r[0]: r for r in table("items")}
    objects = {r[0]:r for r in table("objects")}
    names=set(items)
    tags=set(names)
    loot=set()
    for r in items.values():
        if len(r)>6:
            for tag in r[6].split(";"):
                if tag.startswith("tags="):
                    tags.update(tag[5:].split(","))
    recipes = table("recipes")
    builds = table("builds")
    pools = table("loot")
    kits = table("bundles")
    for r in pools:
        for item in r[2].split(","):
            key=item.split(":")[0]
            assert key in items, (r[0], key)
            loot.add(key)
    for r in kits:
        assert r[0] in {p[0] for p in pools}, r[0]
        for variant in r[1:]:
            for k in pieces(variant):
                assert k in names, (r[0],k)
                loot.add(k)
    for r in recipes+builds:
        assert len(r) in (10,11), r
        if r[5]!="-":
            for tool in r[5].split(","):
                assert tool in tags, (r[0],tool)
        for k in pieces(r[6]):
            for alt in k.split("/"):
                if alt.startswith("tag:"):
                    assert any(alt[4:]+"=" in str(v[6:]) for v in items.values()), (r[0], k)
                else:
                    assert alt in names or alt=="water", (r[0],alt)
        if len(r)==10:
            for output in pieces(r[7]):
                assert output in names, (r[0],output)
            assert r[8] in ("-","stove","bench"), r
        elif r[7]=="obj":
            assert r[8] in objects, r[8]
    for r in items.values():
        if r[2]=="gun":
            ammo=next(p[5:] for p in r[6].split(";") if p.startswith("ammo="))
            assert ammo in items and items[ammo][2]=="ammo", r[0]
    for key in ("shortbow","bowstring","grip","flake","spear","arrows","longbow","broadheads"):
        assert key in {r[0] for r in recipes}
    print("items",len(items), "categories",dict(Counter(r[2] for r in items.values())))
    print("recipes",len(recipes),"blueprints",len(builds),"weapon recipes",sum(r[2]=="Weapons" for r in recipes))
    print("loot pools",len(pools),"bundle types",len(kits),"bundle variants",sum(len(r)-1 for r in kits),"unique loot",len(loot))
if __name__=="__main__":
    check()
