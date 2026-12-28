class_name WObj extends RefCounted
## A placed world object: furniture, appliance, crop plot, landmark. Behaviour comes from its row in objects.txt.
var id:int
var def:String
var x:int
var y:int
var l:int
var r:int
var v:int
var base_height:=0.
var centre:=false
var cont            # ItemBox, created on first access
var st:={}          # runtime state (on, fuel, water, crop...)
func d()->Dictionary: return DB.objects.get(def,{})
func has(k:String)->bool: return d().has(k)
func g(k:String,dv=0.0): return d().get(k,dv)
func title()->String: return d().name
func size()->Vector2i:
	var q:=d(); return Vector2i(int(q.d),int(q.w)) if r&1 else Vector2i(int(q.w),int(q.d))
func cells()->Array:
	var s:=size(); var o:=[]
	for j in s.y: for i in s.x: o.append(Grid.ci(x+i,y+j,l))
	return o
func pos()->Vector3:
	var s:=size(); return Vector3(x+s.x*.5,l*Grid.FH+base_height,y+s.y*.5)
func model()->String:
	var m:PackedStringArray=d().models; return m[v%m.size()]
