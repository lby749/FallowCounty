"""Offline Chinese index derived directly from the shipped content tables."""
from pathlib import Path
from html import escape
import sys
BASE=Path(__file__).resolve().parents[1]/"data"
def rows(t):
    for s in (BASE/(t+".txt")).read_text(encoding="utf8").splitlines():
        if s and not s.startswith("#"):
            yield s.split("|")
def make(path):
    lang=dict(s.split("=>",1) for s in (BASE/"zh.txt").read_text(encoding="utf8").splitlines() if "=>" in s)
    def tr(s):
        return lang.get(s,s)
    items={r[0]:tr(r[1]) for r in rows("items")}
    tags={k:"、".join(tr(r[1]) for r in rows("items") if k+"=" in str(r[6:])) for k in ("meat","veg","fruit")}
    def name(k):
        if k.startswith("tag:"):return tr("any "+k[4:])
        if k=="water": return "净水"
        return items[k]
    def part(p):
        key,n=p.split("*")
        return " 或 ".join(name(k) for k in key.split("/"))+" × "+n
    groups=[];cards=[]
    for r in [*rows("recipes"),*rows("builds")]:
        construction=len(r)==11
        group="建造" if construction else tr(r[2])
        if group not in groups:groups.append(group)
        terms=r[6].split(",") if r[6]!="-" else []
        materials=[part(term) for term in terms]
        tools=[tr(k.capitalize()) for k in r[5].split(",")] if r[5]!="-" else []
        skill,rank=r[4].split(":")
        station=("选址放置" if construction else {"bench":"工作台","stove":"通电炉灶或点燃的火堆","-":"徒手或随身工具"}[r[8]])
        result=tr(r[1]) if construction else " + ".join(part(s) for s in r[7].split(","))
        hidden=" ".join([r[1],r[6],*(tags[k] for k in tags if "tag:"+k in r[6])])
        mat="".join("<span>"+escape(m)+"</span>" for m in materials) if materials else "<span>无需消耗材料</span>"
        detail=station+("　·　需要"+"、".join(tools) if tools else "")
        caption=tr(skill.capitalize())+" "+rank+" 级"
        if construction:caption+="　/　"+tr(r[2])
        cards.append(f'<article data-group="{group}" data-words="{escape(hidden)}"><small>{group}　/　{caption}</small><h2>{escape(tr(r[1]))}</h2><div class="mat">{mat}</div><p>{escape(detail)}</p><strong>→　{escape(result)}</strong></article>')
    switches="".join('<button type="button">'+g+'</button>' for g in ["全部"]+groups)
    html="""<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>弗洛县　制作图鉴</title>
<style>
*{box-sizing:border-box}body{background:#0b1519;color:#f5edda;font:15px/1.6 "Microsoft YaHei",sans-serif;margin:0 auto;max-width:1240px;padding:28px 4vw}small,b{color:#feb164;letter-spacing:.04em}h1{font-size:32px;margin:6px 0}p{margin:5px 0 12px;color:#bed0c9}header{border-top:3px solid #feb164;padding-top:20px}nav{position:sticky;top:0;background:#0b1519;padding:10px 0 15px;box-shadow:0 5px 9px #091417b0}input,button{color:inherit;background:#1d3034;border:1px solid #465c5b;border-radius:5px;padding:7px 12px;margin:3px 3px 4px 0;font:inherit}button{cursor:pointer}button:focus,button.on,button:hover{color:#ffc078;border-color:#d19a56;background:#3a3023}input{width:min(78%,480px);background:#0f2025}section{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(315px,100%),1fr));gap:12px}article{background:#122329;padding:17px;border:1px solid #344b4e;border-radius:6px;display:flex;flex-direction:column}article[hidden]{display:none}h2{font-size:20px;margin:6px 0 10px}strong{color:#9fdcb5;margin-top:auto;border-top:1px solid #324c4f;padding-top:10px}.mat span{display:inline-block;border-radius:3px;padding:3px 7px;color:#b8e2ea;background:#20383f;margin:1px 4px 5px 0}output{color:#86c9d6;margin-left:10px}footer{padding:18px 0;color:#b9c9c5}a{color:#ffc078}@media(max-width:640px){nav{position:static}}@media print{nav,footer{display:none}article{break-inside:avoid}}
</style><header><small>FALLOW COUNTY　 /　 0.5.5</small><h1>手里的东西能做什么？</h1>
<p>输物品、成品或工具名都能查。游戏里按 N 追踪配方，打开容器点「只拿所需」。随身工具可以重复用。</p>
<p>试试搜 <b>布条</b>、<b>木弓</b>、<b>树枝</b> 或 <b>废金属</b>。草地能捡树枝和石头，毛巾能拆出布条。带「或」的原料凑够总数即可。</p></header>
<nav><input type="search" id="q" placeholder="搜索材料、工具、成品…" aria-label="查配方"><output id="n" aria-live="polite"></output><div>SWITCHES</div></nav><section>CARDS</section>
<footer>建造模式可免技能门槛。背包里的物品先卸下再升级，装了物资的包需要先清空。<a href="#">回到顶部</a></footer>
<script>
const cards=Array.from(document.querySelectorAll('article')),buttons=Array.from(document.querySelectorAll('button')),q=document.getElementById('q')
let group='全部'
function redraw(){
 const key=q.value.trim().toLowerCase()
 let total=0
 for(const el of cards){
 el.hidden=(group!=='全部'&&el.dataset.group!==group)||!(el.textContent+' '+el.dataset.words).toLowerCase().includes(key)
 if(!el.hidden)total++
 }
 for(const b of buttons){b.classList.toggle('on',b.textContent===group);b.setAttribute('aria-pressed',String(b.textContent===group))}
 document.getElementById('n').textContent=total+' / '+cards.length+' 项'
}
for(const b of buttons)b.onclick=()=>{group=b.textContent;redraw();window.scrollTo(0,0)}
q.oninput=()=>{group='全部';redraw();window.scrollTo(0,0)}
redraw()
</script></html>"""
    path.write_text(html.replace("SWITCHES",switches).replace("CARDS","".join(cards)),encoding="utf8")
if __name__=="__main__":
    make(Path(sys.argv[1]))
