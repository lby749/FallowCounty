class_name ItemBox extends RefCounted
## Any storage: pockets, bags, furniture, car trunks, corpses, the ground.
var type:String
var cap:=20.0
var items:Array[Item]=[]
var cold:=0            # 1 fridge, 2 freezer (only while powered)
# Owners keep the box alive. The reverse pointer must not form a RefCounted cycle.
var _owner:WeakRef
var holder:
	get: return _owner.get_ref() if _owner else null
	set(value): _owner=weakref(value) if value!=null else null
var name:=""
func _init(t:="",c:=20.0)->void: type=t; cap=c
func weight()->float:
	var w:=0.0
	for i in items: w+=i.weight()
	return w
func fits(i:Item)->bool: return weight()+i.weight()<=cap+.001 and not (holder is Item and (holder==i or i.box!=null and i.box.weight()>0.0))
func add(i:Item)->void:
	for o in items: if o.same(i): o.n+=i.n; return
	items.append(i)
func take(i:Item,n:=-1)->Item:
	if n>0 and n<i.n: i.n-=n; var o:=Item.load_from(i.save()); o.n=n; return o
	items.erase(i); return i
func count(id:String)->int:
	var c:=0
	for i in items: if i.id==id: c+=i.n
	return c
func save()->Dictionary: return {"t":type,"c":cap,"cold":cold,"n":name,"i":items.map(func(i): return i.save())}
static func load_from(s:Dictionary)->ItemBox:
	var b:=ItemBox.new(s.t,s.c); b.cold=s.cold; b.name=s.n
	for i in s.i: b.items.append(Item.load_from(i))
	return b
