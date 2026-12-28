extends Node
## Data tables. Everything the simulation knows about items, furniture, rooms and floor plans comes from res://data.
var items:={}
var objects:={}
var rooms:={}
var plans:={}
const DEFAULT_ROOMS={"L":"living","K":"kitchen","D":"dining","H":"hall","A":"master","B":"bedroom","C":"bedroom","T":"bathroom","U":"bathroom","G":"garage","O":"study","X":"closet"}

func _ready()->void:
	for r in table("items"): items[r[0]]=_row(r,["name","cat","kg","vol","model"],6)
	for r in table("objects"):
		var d:=_row(r,["name","model","w","d","h","block"],7); d.models=(d.model as String).split(","); d.id=r[0]
		if d.has("cont"): var c:PackedStringArray=str(d.cont).split(":"); d.cont_type=c[0]; d.cap=float(c[1])
		objects[r[0]]=d
	for r in table("rooms"):
		var f:=[]
		for t in r[5].split(","):
			if t=="": continue
			var at:="w"; var n:=1; var id:String=t
			if "@" in id: at=id.split("@")[1]; id=id.split("@")[0]
			if "*" in id: n=int(id.split("*")[1]); id=id.split("*")[0]
			f.append([id,n,at])
		rooms[r[0]]={"floor":int(r[1]),"wall":int(r[2]),"ft":Color.html(r[3]),"wt":Color.html(r[4]),"furn":f}
	_plans()
	for i in items: items[i].id=i

func table(n:String)->Array:
	var out:=[]
	if not FileAccess.file_exists("res://data/%s.txt"%n): return out
	for l in FileAccess.get_file_as_string("res://data/%s.txt"%n).split("\n"):
		l=l.strip_edges()
		if l!="" and not l.begins_with("#"): out.append(l.split("|"))
	return out

func val(s:String):
	if s.is_valid_float(): return s.to_float()
	return s

func _row(r:PackedStringArray,names:Array,pi:int)->Dictionary:
	var d:={}
	for i in names.size(): d[names[i]]=val(r[i+1]) if names[i]!="model" and names[i]!="name" else r[i+1]
	if r.size()>pi:
		for kv in r[pi].split(";"):
			if "=" in kv:
				var k:=kv.get_slice("=",0); var v:=kv.get_slice("=",1); d[k]=Color.html(v) if k=="tint" else val(v)
	return d

func _plans()->void:
	var cur:={}
	for l in FileAccess.get_file_as_string("res://data/buildings.txt").split("\n"):
		l=l.strip_edges()
		if l=="" or l.begins_with("#"): continue
		if l.begins_with("@"):
			var p:=l.substr(1).split("|"); cur={"id":p[0],"name":p[1],"style":p[2],"roof":p[3],"front":p[4],"back":p[5],"win":int(p[6]),"map":DEFAULT_ROOMS.duplicate(),"levels":[[]]}
			for kv in p[7].split(";"):
				if "=" in kv: cur.map[kv.get_slice("=",0)]=kv.get_slice("=",1)
			plans[p[0]]=cur
		elif l=="~": cur.levels.append([])
		else: cur.levels[-1].append(l)
