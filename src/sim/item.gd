class_name Item extends RefCounted
## One physical thing (or a stack). Static properties live in DB.items; this holds only what varies.
var id:String
var n:=1
var cond:=1.0          # 0 broken .. 1 new
var age:=0.0           # effective days since fresh
var water:=0.0         # litres
var taint:=0.0         # 0 clean .. 1 contaminated
var uses:=0
var ammo:=0
var gas:=0.0
var charge:=1.0
var on:=false
var heat:=0.0
var frozen:=false
var box:ItemBox=null   # nested storage for bags
var tint:=Color(0,0,0,0)
var text:=""
var blood:=0.0
var wet:=0.0
static func make(i:String,c:=1)->Item:
	var o:=Item.new(); o.id=i; var d:Dictionary=DB.items[i]; o.n=c if d.has("stack") else 1
	if d.has("uses"): o.uses=int(d.uses)
	if d.cat=="bag": o.box=ItemBox.new("bag",float(d.cap)); o.box.holder=o
	if d.has("gas"): o.gas=0.0
	if d.cat=="cloth" and d.has("tint") and not d.has("hat"): var h:float=randf(); o.tint=(d.tint as Color).lerp([Color("6a3a34"),Color("34445a"),Color("4a5a40"),Color("7a7468"),Color("2c2c30"),Color("7a5a34")][randi()%6],.75 if h<.5 and i in ["tshirt","hoodie","sweater","shirt","cap","beanie"] else 0.0)
	return o
func d()->Dictionary: return DB.items[id]
func g(k:String,v=0.0): return d().get(k,v)
func has(k:String)->bool: return d().has(k)
func cat()->String: return d().cat
func tags()->PackedStringArray: return str(d().get("tags","")).split(",")
func tag(t:String)->bool: return t in tags() or id==t or (d().has(t) and t in ["meat","veg","fruit","ing"])
func title()->String:
	var s:=tr(d().name)
	if id=="ignitionkey": s+="  ·  #"+text
	if cat()=="food" and not has("drink"):
		var f:=stage()
		if f==2: s=tr("%s (Rotten)")%s
		elif f==1: s=tr("%s (Stale)")%s
		if frozen: s=tr("%s (Frozen)")%s
	if cat()=="water": s+=" (%.1f/%.1f L%s)"%[water,float(g("cap")),tr(", tainted") if taint>.25 and water>0.0 else ""]
	if has("gas"): s+=" (%.1f L)"%gas
	if n>1: s+=" ×%d"%n
	return s
func colour()->Color:
	if tint.a>0.0: return tint
	return g("tint",Color(1,1,1,0))
func stage()->int: # 0 fresh 1 stale 2 rotten
	if cat()!="food": return 0
	var q:=float(g("d",9999)); return 2 if age>q else (1 if age>q*.6 else 0)
func weight()->float:
	var w:float=float(d().kg)*n+water+gas*.75
	if box: w+=box.weight()
	return w
func volume()->float: return float(d().vol)*n
func same(o:Item)->bool: return id==o.id and has("stack") and absf(age-o.age)<.5
func save()->Dictionary:
	var s:={"i":id}
	for k in [["n",1],["cond",1.0],["age",0.0],["water",0.0],["taint",0.0],["uses",0],["ammo",0],["gas",0.0],["charge",1.0],["on",false],["frozen",false],["text",""],["blood",0.0]]: if get(k[0])!=k[1]: s[k[0]]=get(k[0])
	if tint.a>0.0: s.tint=tint
	if box: s.box=box.save()
	return s
static func load_from(s:Dictionary)->Item:
	var o:=Item.make(s.i); for k in s: if k!="i" and k!="box": o.set(k,s[k])
	if not s.has("tint"): o.tint=Color(0,0,0,0)
	if s.has("uses"): o.uses=s.uses
	elif o.has("uses"): o.uses=0
	if s.has("box"): o.box=ItemBox.load_from(s.box); o.box.holder=o
	return o
