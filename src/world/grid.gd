class_name Grid extends RefCounted
## Authoritative world state on a 1 m lattice: floors, wall edges, rooms, blocking objects and door/window records.
## A process runs one world at a time. The size is selected only between
## sessions, after the previous world's mesh and navigation jobs are joined.
const CLASSIC:=320
const LARGE:=640
const COUNTY:=1600
static var W:int=CLASSIC
static var H:int=CLASSIC
const LV:=3
const FH:=3.0
static var N:int=CLASSIC*CLASSIC
static func configure(size:int)->void:
	assert(size==CLASSIC or size==LARGE or size==COUNTY or size==1280)
	W=size; H=size; N=W*H
	RenderingServer.global_shader_parameter_set("g_size",float(size))
static func saved_size(data:Dictionary)->int:
	if not data.get("grid") is Dictionary: return 0
	var terrain=data.grid.get("terr")
	if not terrain is PackedByteArray: return 0
	var side:=roundi(sqrt(float(terrain.size())))
	if side not in [CLASSIC,LARGE,1280,COUNTY] or side*side!=terrain.size(): return 0
	var tiles:=side*side
	for name in ["fl","ft","en","ew","solid","stair","room","roofed","bld"]:
		var array=data.grid.get(name)
		if name in ["ft","room","bld"]:
			if not array is PackedInt32Array: return 0
		elif not array is PackedByteArray: return 0
		if array.size()!=(tiles if name=="bld" else tiles*LV): return 0
	for key in ["cfg","player","zeds","sim","ground","foraged"]:
		if not data.get(key) is Dictionary: return 0
	for key in ["objs","trees","signs","lines","cars","npcs","marks","stains"]:
		if not data.get(key) is Array: return 0
	for key in ["z","c","hordes"]:
		if not data.zeds.get(key) is Array: return 0
	if not data.get("heat") is PackedFloat32Array or data.heat.size()!=tiles/256: return 0
	if not data.zeds.get("pop") is PackedFloat32Array or data.zeds.pop.size()!=tiles/256: return 0
	if not data.grid.get("edges") is Dictionary or not data.grid.get("next_obj") is int: return 0
	for key in ["rooms","blds"]:
		if not data.grid.get(key) is Array or data.grid[key].is_empty(): return 0
	for key in ["name","x","z","l","yaw","body","inv","eq","hot","xp","lv","boost","occ","traits","known","recipes","explored","stats","ach","look"]:
		if not data.player.has(key) or data.player[key]==null: return 0
	if not data.player.inv is Dictionary or not data.player.inv.get("i") is Array or not data.player.eq is Dictionary: return 0
	if not data.player.look is Array or data.player.look.size()<4: return 0
	if not data.cfg.has("seed") or not data.zeds.has("kills"): return 0
	for key in ["home","safe","in_car","preset","time","last_call"]:
		if not data.has(key) or data[key]==null: return 0
	for rec in data.objs:
		if not rec is Array or rec.size()<10 or not rec[8] is Dictionary: return 0
	return side
enum {NONE,WALL,DOOR,WINDOW,FENCE,LOWFENCE,ARCH,GARAGE,GATE,RAIL}
var fl:=PackedByteArray()      # floor surface layer+1 (0 = none / terrain)
var ft:=PackedInt32Array()     # floor tint
var terr:=PackedByteArray()    # terrain layer, 30 = water
var en:=PackedByteArray()      # edge between (x,y) and (x,y-1)
var ew:=PackedByteArray()      # edge between (x,y) and (x-1,y)
var bn:=PackedByteArray()      # blocks movement
var bw:=PackedByteArray()
var on:=PackedByteArray()      # blocks sight
var ow:=PackedByteArray()
var trunks:={}
var solid:=PackedByteArray()   # 0 free, 1 low, 2 tall
var stair:=PackedByteArray()   # 0, 1..4 step, +8 when the flight climbs toward +y
var room:=PackedInt32Array()
var bld:=PackedInt32Array()
var roofed:=PackedByteArray()
var edges:={}                  # key -> door / window / custom wall record
var rooms:=[{}]                # {id,b,t,l,cells,looted}
var blds:=[{}]                 # {id,plan,name,x,y,w,h,style...}
var objs:={}                   # id -> WObj
var at:={}                     # cell -> Array[WObj]
var next_obj:=1
var dirty:={}                  # chunk key -> true, geometry needs rebuilding
var nav_dirty:=[]
var indoor_dirty:=true
signal edge_changed(key:int)
signal obj_added(o:WObj)
signal obj_removed(o:WObj)

func _init(allocate:=true)->void:
	if not allocate: return
	for a in [fl,en,ew,bn,bw,on,ow,solid,stair,roofed]: a.resize(N*LV)
	terr.resize(N); bld.resize(N); ft.resize(N*LV); room.resize(N*LV)

static func ci(x:int,y:int,l:int=0)->int: return l*N+y*W+x
static func inside(x:int,y:int)->bool: return x>=1 and y>=1 and x<W-1 and y<H-1
static func ek(x:int,y:int,l:int,west:int)->int: return (l*N+y*W+x)*2+west
static func cell_of(i:int)->Vector3i: return Vector3i(i%W,(i/W)%H,i/N)
## edge key crossed when stepping from a cell in direction d (0 S,1 E,2 N,3 W)
static func edge_key(x:int,y:int,l:int,d:int)->int:
	match d:
		0: return ek(x,y+1,l,0)
		1: return ek(x+1,y,l,1)
		2: return ek(x,y,l,0)
	return ek(x,y,l,1)
const DX:=[0,1,0,-1]
const DY:=[1,0,-1,0]
func kind(k:int)->int: return ew[k>>1] if k&1 else en[k>>1]
func blocked(k:int)->bool: return (bw[k>>1] if k&1 else bn[k>>1])!=0
func opaque(k:int)->bool: return (ow[k>>1] if k&1 else on[k>>1])!=0

func set_edge(k:int,kd:int,rec=null)->void:
	if k&1: ew[k>>1]=kd
	else: en[k>>1]=kd
	if rec!=null: edges[k]=rec
	elif not kd in [DOOR,WINDOW,GARAGE,GATE]: edges.erase(k)
	refresh_edge(k)

func rec(k:int)->Dictionary:
	if not edges.has(k):
		var kd:=kind(k); var hp:float={WALL:900.0,DOOR:160.0,WINDOW:24.0,FENCE:220.0,LOWFENCE:90.0,GARAGE:420.0,GATE:140.0,RAIL:400.0}.get(kd,100.0)
		edges[k]={"open":false,"lock":false,"hp":hp,"max":hp,"plank":0,"curtain":0,"broken":false}
	return edges[k]

## Recomputes movement and sight blocking from the edge kind and its door/window record.
func refresh_edge(k:int)->void:
	var kd:=kind(k); var b:=0; var o:=0; var r:Dictionary=edges.get(k,{})
	match kd:
		WALL: b=1; o=1
		DOOR,GARAGE: b=0 if (r.get("open",false) or r.get("broken",false)) and r.get("plank",0)==0 else 1; o=b
		GATE: b=0 if r.get("open",false) or r.get("broken",false) else 1
		WINDOW: b=1; o=1 if r.get("curtain",0)==2 or r.get("plank",0)>=2 else 0
		FENCE: b=1; o=1
		LOWFENCE,RAIL: b=1
	if k&1: bw[k>>1]=b; ow[k>>1]=o
	else: bn[k>>1]=b; on[k>>1]=o
	touch(k>>1); nav_dirty.append(k>>1); edge_changed.emit(k)

func touch(i:int)->void:
	var c:=cell_of(i); dirty[ck(c.x>>4,c.y>>4)]=true
	if c.x&15==0: dirty[ck((c.x>>4)-1,c.y>>4)]=true
	if c.y&15==0: dirty[ck(c.x>>4,(c.y>>4)-1)]=true
static func ck(cx:int,cy:int)->int: return cy*128+cx

# A local elevation patch, shared by collision queries and the terrain mesh.
const RWIDTH:=113
const RDEPTH:=225
var ridge:=PackedFloat32Array()
var ridge_at:=Vector2i.ZERO
func make_ridge(offset:Vector2i)->void:
	ridge_at=Vector2i(524,148)+offset
	ridge.resize(RWIDTH*RDEPTH)
	for j in RDEPTH:
		for i in RWIDTH:
			var x:=i+524; var z:=j+148
			var cell:=ci(x+offset.x,z+offset.y)
			var idx:=j*RWIDTH+i
			if i<2 or j<2 or i>=RWIDTH-2 or j>=RDEPTH-2 or terr[cell]>=4 or bld[cell] or fl[cell]: continue
			var p:=Vector2(x,z)
			var crest:=26.*(1.-smoothstep(0.,60.,p.distance_to(Vector2(594,267))))
			var spur:=16.*(1.-smoothstep(0.,51.,p.distance_to(Vector2(589,203))))
			var shelf:=11.5*(1.-smoothstep(8.,45.,p.distance_to(Vector2(586,310))))
			var h:=maxf(maxf(crest,spur),shelf)
			var rock:=sin(.31*x+.17*z)*.62+cos(.52*z-.22*x)*.37+sin(.81*x+.93*z)*.18
			h+=rock*smoothstep(0.,6.,h)*smoothstep(7.,17.,p.distance_to(Vector2(586,310)))
			ridge[idx]=h
	# Feather to zero beside roads, buildings and water. Cap each metre of rise.
	for pass_id in 2:
		var step:=1 if pass_id==0 else -1
		for n in range(RWIDTH,ridge.size()-RWIDTH):
			var k:=n if step==1 else ridge.size()-1-n
			ridge[k]=minf(ridge[k],minf(ridge[k-step],ridge[k-step*RWIDTH])+.63)
	# Break up planar cut slopes but keep the camp and the road shoulders level.
	for j in RDEPTH:
		for i in RWIDTH:
			var k:=j*RWIDTH+i
			var amp:=smoothstep(1.,8.,ridge[k])*smoothstep(9.,18.,Vector2(i,j).distance_to(Vector2(62,162)))
			ridge[k]+=amp*(.69*sin(.22*i+.16*j)+.43*cos(.35*j-.11*i)+.15*sin(.66*i+.45*j))
func altitude(x:float,z:float)->float:
	if ridge.is_empty(): return 0.
	x-=ridge_at.x; z-=ridge_at.y
	if x<0 or z<0 or x>=RWIDTH-1 or z>=RDEPTH-1: return 0.
	var idx:=int(z)*RWIDTH+int(x)
	var u:=x-int(x); var v:=z-int(z)
	var a:=ridge[idx]; var d:=ridge[idx+RWIDTH+1]
	if v<=u: return a*(1.-u)+ridge[idx+1]*(u-v)+d*v
	return a*(1.-v)+ridge[idx+RWIDTH]*(v-u)+d*u

## height of the walkable surface under a world position
func ground_y(x:float,z:float,l:int)->float:
	var cx:=int(x); var cy:=int(z)
	if not inside(cx,cy): return l*FH
	if l==0 and not ridge.is_empty():
		var h:=altitude(x,z)
		if h>0.: return h
	var s:=stair[ci(cx,cy,l)]
	if s>0:
		var st:=(s&7)-1; var f:=z-cy
		return l*FH+(st+(f if s&8 else 1.0-f))*FH/4.0
	return l*FH

func room_at(x:int,y:int,l:int)->Dictionary:
	if not inside(x,y): return rooms[0]
	return rooms[room[ci(x,y,l)]]

## Glass transmits light but blocks touch. At a grid corner the line must have
## at least one complete orthogonal route, independent of traversal direction.
func los(ax:float,ay:float,bx:float,by:float,l:int)->bool:
	return _ray(ax,ay,bx,by,l,ow,on)

func reach(ax:float,ay:float,bx:float,by:float,l:int)->bool:
	return _ray(ax,ay,bx,by,l,bw,bn)

func projectile_clear(a:Vector2,b:Vector2,l:int)->bool:
	# Reach deliberately accepts a solid destination when interacting with
	# furniture. A moving shaft must stop on entry, also at high frame rates.
	if not reach(a.x,a.y,b.x,b.y,l): return false
	return solid[ci(int(b.x),int(b.y),l)]!=2
func _ray(ax:float,ay:float,bx:float,by:float,l:int,west:PackedByteArray,north:PackedByteArray)->bool:
	var x:=int(ax); var y:=int(ay); var ex:=int(bx); var ey:=int(by)
	if not inside(x,y) or not inside(ex,ey) or l<0 or l>=LV: return false
	var dx:=bx-ax; var dy:=by-ay; var o:=l*N
	if l==0 and not ridge.is_empty() and (altitude(ax,ay)>0 or altitude(bx,by)>0 or Rect2(Vector2(ridge_at),Vector2(RWIDTH,RDEPTH)).intersects(Rect2(Vector2(ax,ay),Vector2(dx,dy)).abs().grow(1))):
		var samples:=ceili(maxf(absf(dx),absf(dy)))
		var a:=altitude(ax,ay); var b:=altitude(bx,by)
		for q in range(1,samples):
			var f:=float(q)/samples
			if altitude(ax+dx*f,ay+dy*f)>lerpf(a,b,f)+1.36: return false
	var sx:=1 if dx>0 else -1; var sy:=1 if dy>0 else -1
	var tdx:=absf(1.0/dx) if dx!=0.0 else 1e9; var tdy:=absf(1.0/dy) if dy!=0.0 else 1e9
	var tx:=((x+1-ax) if dx>0 else (ax-x))*tdx; var ty:=((y+1-ay) if dy>0 else (ay-y))*tdy
	while x!=ex or y!=ey:
		var c:=o+y*W+x
		var ix:=c+(1 if sx>0 else 0); var iy:=c+(W if sy>0 else 0)
		if x!=ex and y!=ey and absf(tx-ty)<.000001:
			var via_x:=west[ix]==0 and north[iy+sx]==0 and solid[c+sx]<2
			var via_y:=north[iy]==0 and west[ix+sy*W]==0 and solid[c+sy*W]<2
			if not via_x and not via_y: return false
			x+=sx; y+=sy; tx+=tdx; ty+=tdy
		elif y==ey or (x!=ex and tx<ty):
			if west[ix]: return false
			x+=sx; tx+=tdx
		else:
			if north[iy]: return false
			y+=sy; ty+=tdy
		if solid[o+y*W+x]==2 and (x!=ex or y!=ey): return false
	return true

func touches_edge(px:float,pz:float,l:int,k:int)->bool:
	if k<0 or k>=N*LV*2: return false
	var c:=Grid.cell_of(k>>1)
	var i:=ci(int(px),int(pz),l)
	return c.z==l and (i==(k>>1) or i==(k>>1)-(1 if k&1 else W))

func can_step(x:int,y:int,l:int,d:int)->bool:
	var nx:int=x+DX[d]; var ny:int=y+DY[d]
	if not inside(nx,ny) or blocked(edge_key(x,y,l,d)): return false
	var i:=ci(nx,ny,l); return solid[i]==0 and walkable(nx,ny,l)
func walkable(x:int,y:int,l:int)->bool:
	var i:=ci(x,y,l)
	if l==0: return terr[i]!=30 or fl[i]>0
	return fl[i]>0 or stair[i]>0

func add_obj(def:String,x:int,y:int,l:int,r:int,centre:=false)->WObj:
	var o:=WObj.new(); o.id=next_obj; next_obj+=1; o.def=def; o.x=x; o.y=y; o.l=l; o.r=r; o.centre=centre; o.v=hash(o.id*7919)&1023; put(o); return o
func put(o:WObj)->void:
	if objs.has(o.id):
		if objs[o.id]!=o: push_error("Duplicate world object %d"%o.id)
		return
	o.base_height=0.
	if o.l==0 and not ridge.is_empty():
		var extent:=o.size(); o.base_height=altitude(o.x+extent.x*.5,o.y+extent.y*.5)
	objs[o.id]=o; var d:=o.d()
	if d.is_empty(): return
	for c in o.cells():
		if not at.has(c): at[c]=[]
		at[c].append(o)
		if int(d.block)>solid[c] and not o.st.get("off",false): solid[c]=int(d.block); nav_dirty.append(c)
	obj_added.emit(o)
func remove_obj(o:WObj)->void:
	if not objs.erase(o.id): return
	for c in o.cells():
		if at.has(c):
			at[c].erase(o)
			if at[c].is_empty(): at.erase(c)
		solid[c]=0
		for q in at.get(c,[]): solid[c]=maxi(solid[c],int(q.d().block))
		nav_dirty.append(c)
	obj_removed.emit(o)
func objs_at(x:int,y:int,l:int)->Array: return at.get(ci(x,y,l),[])
