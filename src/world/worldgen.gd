class_name WorldGen extends RefCounted
## Lays out Marrow Creek: street grid, lots, buildings from floor plans, furniture, farms, forest and river.
const Atlas=preload("res://src/world/atlas.gd")
var g:Grid
var world:=0
var seed_value:=0
var districts:=[]
var bridges:=[]
var paved:={}
var lots:={}
var zone_by:={}
var special_sites:={}
var area_cache:=[]
func regions()->Array:
	if area_cache.is_empty(): area_cache=Atlas.areas(world)
	return area_cache
func margin()->Vector2i: return Atlas.SHIFT if world==5 and Grid.W==Grid.COUNTY else Vector2i.ZERO
func local_world(x:float,y:float)->int: return Atlas.local(x-margin().x,y-margin().y) if world==5 else world
func region_name(index:int)->String:
	return tr(regions()[index][0]) if index>=0 and index<regions().size() else tr(Atlas.LABELS[world])
func label()->String: return tr(Atlas.LABELS[world])
func region_id(x:float,y:float)->int:
	if world!=5: return Atlas.region_at(world,x,y)
	var id:=local_world(x,y)
	x-=margin().x; y-=margin().y
	var index:=Atlas.BLOCKS.find(id)
	return index*6+Atlas.region_at(id,x-(624 if x>=630 else 0),y-(624 if y>=628 else 0))
func district_point(index:int)->Vector2:
	var area:Array=regions()[index]
	return Atlas.centre(area[1],area[2])+Vector2(margin())
var rng:=RandomNumberGenerator.new()
var cars:=[]       # [model key, x, z, yaw, condition]
var trees:=[]      # [type, x, z, scale, yaw]
var signs:=[]      # [text, pos, yaw, colour]
var spawns:=[]     # residential building ids
var lines:=[]      # road paint: [x0,z0,x1,z1,width,kind]
const SX:=[36,88,140,192,244]
const SY:=[44,92,140,188,236]
const RW:=7
const STYLE={"siding":[17,["c9c7bd","a9b3b5","b3a98c","8f9f8c","9a8372","b8a6a0","7f8e9c"]],"brick":[18,["8a5746","7a4a3e","9a6a52","84604e"]],"wood":[19,["6e5540","5c4634","7a6248"]],"concrete":[8,["a8a69c","9aa09e","b0a894"]],"metal":[21,["8a9298","7d8a86","94897c"]],"barn":[17,["7a3a30"]]}
const ROOFC=["4a4038","3e4248","5a3e34","484a42","383a3e"]
const BLOCKS=[["res","res","school","res"],["res","grocery","shops","res"],["medical","civic","shops2","flats"],["res","res","fire","industry"]]
const HOUSES=["h_bungalow","h_ranch","h_garage","h_brick","h_two","h_twobrick","h_small","h_two","h_garage"]

var progress:=0
var stream:=false
var pending:={}
var reserved:={}
var order:=[]
var focus:=Vector2i(-100,-100)
const SIDE:=32
func schedule(at:Vector2)->void:
	for z in Grid.H/SIDE:
		for x in Grid.W/SIDE: pending[Vector2i(x,z)]=[]
	for b in g.blds.slice(1):
		if b.rooms.any(func(r): return g.rooms[r].t in ["pumproom","broadcast"]):
			for lv in b.levels: _furnish(b,lv)
		else: pending[Vector2i(b.x/SIDE,b.y/SIDE)].append(b.id)
	prioritize(at)
func prioritize(at:Vector2)->void:
	var center:=Vector2i(at)/SIDE
	if center==focus: return
	focus=center
	# Ring order keeps the closest unfinished parcels at the back of the queue.
	var rings:=[]
	for i in maxi(Grid.W,Grid.H)/SIDE: rings.append([])
	for k:Vector2i in pending:
		var d:Vector2i=(k-center).abs()
		rings[maxi(d.x,d.y)].append(k)
	order.clear()
	for i in range(rings.size()-1,-1,-1): order.append_array(rings[i])
func fill_region(k:Vector2i)->void:
	if not pending.has(k): return
	var saved:=rng.state
	rng.seed=hash([seed_value,k.x,k.y,"region"])
	for id in pending[k]:
		var b:Dictionary=g.blds[id]
		for lv in b.levels: _furnish(b,lv)
	var from:=k*SIDE
	_trees(from,from+Vector2i.ONE*SIDE)
	rng.seed=seed_value; rng.state=saved
	pending.erase(k)
# A worker owns the scratch grid. The live world receives completed parcels only.
var completed_regions:=[]
func worker_copy()->WorldGen:
	var copy:=WorldGen.new()
	copy.seed_value=seed_value; copy.world=world; copy.stream=true
	copy.pending=pending.duplicate(true); copy.lots=lots.duplicate()
	var scratch:=Grid.new(false); copy.g=scratch
	scratch.solid=g.solid.duplicate(); scratch.fl=g.fl; scratch.bld=g.bld; scratch.terr=g.terr
	scratch.en=g.en; scratch.ew=g.ew; scratch.ridge=g.ridge; scratch.ridge_at=g.ridge_at
	scratch.rooms=g.rooms.duplicate(true); scratch.blds=g.blds.duplicate(true)
	for cell in g.at: scratch.at[cell]=[]
	return copy
func prepare_batch(batch:Array)->void:
	completed_regions.clear()
	for k in batch:
		var first:=g.next_obj
		fill_region(k)
		var fixtures:=[]
		for id in range(first,g.next_obj):
			if g.objs.has(id): fixtures.append(g.objs[id])
		completed_regions.append([k,fixtures,trees])
		trees=[]; g.nav_dirty.clear()
func warm(at:Vector2)->void:
	progress=0; schedule(at)
	while not order.is_empty():
		var diff:Vector2i=(order.back()-focus).abs()
		if maxi(diff.x,diff.y)>4: break
		fill_region(order.pop_back())
		progress=mini(99,progress+1)
	progress=100

func run(gr:Grid,sd:int,area:=0,fixed_sites:=false)->void:
	g=gr; rng.seed=sd; seed_value=sd; world=area
	if world!=0:
		_large_terrain(); progress=43; _large_roads(); progress=46; _parcels(); progress=68; _shoreline(); progress=71
		if not stream: _trees()
		progress=100
		return
	_terrain(); _roads()
	var layout:=BLOCKS.duplicate(true)
	var district_rng:=RandomNumberGenerator.new(); district_rng.seed=hash([sd,"Marrow Creek"])
	# Retain the residential fringe and the industrial corner for orientation.
	for group in [[Vector2i(1,1),Vector2i(2,1),Vector2i(1,2),Vector2i(2,2)],[Vector2i(2,0),Vector2i(0,2),Vector2i(3,2),Vector2i(2,3)]]:
		if fixed_sites: group.erase(Vector2i(0,2)) # Keep the clinic on its map pin.
		for k in range(group.size()-1,0,-1):
			var a:Vector2i=group[k]; var b:Vector2i=group[district_rng.randi_range(0,k)]
			var swap:String=layout[a.y][a.x]; layout[a.y][a.x]=layout[b.y][b.x]; layout[b.y][b.x]=swap
	for j in 4: for i in 4: call("_b_"+layout[j][i],SX[i]+RW+2,SY[j]+RW+2)
	_outskirts(); _street_furniture(); _shoreline(); _trees()

func _pick(a:Array): return a[rng.randi()%a.size()]
func terr(x0:int,y0:int,x1:int,y1:int,t:int)->void:
	for y in range(maxi(1,y0),mini(Grid.H-1,y1)): for x in range(maxi(1,x0),mini(Grid.W-1,x1)): g.terr[y*Grid.W+x]=t

func river_x(y:float)->float: return 272.0+sin(y*.031)*9.0+sin(y*.083)*3.0
func _terrain()->void:
	var n:=FastNoiseLite.new(); n.seed=rng.randi(); n.frequency=.022; var n2:=FastNoiseLite.new(); n2.seed=rng.randi(); n2.frequency=.07
	for y in Grid.H: for x in Grid.W:
		var v:=n.get_noise_2d(x,y); var t:=0
		if v>.18: t=1
		if n2.get_noise_2d(x,y)>.42: t=2
		var fr:=forest(x,y)
		if fr>.35 and n2.get_noise_2d(x+90,y)>-.1: t=3
		var rx:=river_x(y); var d:=absf(x-rx); var hw:=6.5+sin(y*.05)*1.5
		var lk:=Vector2((x-292)/20.0,(y-74)/26.0).length()+n2.get_noise_2d(x,y)*.12
		if d<hw or lk<1.0: t=30
		elif d<hw+2.0 or lk<1.1: t=2 if n2.get_noise_2d(x*2,y*2)>-.1 else 3
		g.terr[y*Grid.W+x]=t
var _fn:FastNoiseLite
func forest(x:float,y:float)->float:
	if _fn==null: _fn=FastNoiseLite.new(); _fn.seed=99 if world==0 else absi(seed_value%2000000000)+world*11; _fn.frequency=.03
	if world!=0:
		var base:float=[0.,.31,.53,.15,.73][local_world(x,y)]
		return clampf(base+_fn.get_noise_2d(x,y)*.96,.0,1.3)
	var e:=maxf(maxf(36.0-y,28.0-x)/16.0,(x-280.0)/12.0); if y>262: e=maxf(e,(x-196)/30.0)
	return clampf(e+_fn.get_noise_2d(x,y)*.9,0,1.3)

func _roads()->void:
	var L0:=SX[0]-1; var L1:int=SX[4]+RW+1
	for sy in SY: terr(SX[0]-2,sy-2,SX[4]+RW+2,sy+RW+2,8)
	for sx in SX: terr(sx-2,SY[0]-2,sx+RW+2,SY[4]+RW+2,8)
	for sy in SY: terr(SX[0],sy,SX[4]+RW,sy+RW,4)
	for sx in SX: terr(sx,SY[0],sx+RW,SY[4]+RW,4)
	terr(0,SY[2],Grid.W,SY[2]+RW,4); terr(SX[2],0,SX[2]+RW,Grid.H,4)
	# painted centre lines
	for sy in SY:
		var hi:bool=sy==SY[2]; var a:=2 if hi else SX[0]; var b:=Grid.W-2 if hi else SX[4]+RW; var prev:=a
		for sx in SX+[b]:
			if sx-prev>6: lines.append([prev+1.5,sy+3.5,sx-1.5,sy+3.5,.2,1 if hi else 0])
			prev=sx+RW
	for sx in SX:
		var hi:bool=sx==SX[2]; var a:=2 if hi else SY[0]; var b:=Grid.H-2 if hi else SY[4]+RW; var prev:=a
		for sy in SY+[b]:
			if sy-prev>6: lines.append([sx+3.5,prev+1.5,sx+3.5,sy-1.5,.2,1 if hi else 0])
			prev=sy+RW
	for i in range(1,4): for j in range(1,4):
		var x:int=SX[i]; var y:int=SY[j]
		for k in 5:
			lines.append([x+.7+k*1.4,y-1.7,x+.7+k*1.4,y-.3,.5,2]); lines.append([x+.7+k*1.4,y+RW+.3,x+.7+k*1.4,y+RW+1.7,.5,2])
			lines.append([x-1.7,y+.7+k*1.4,x-.3,y+.7+k*1.4,.5,2]); lines.append([x+RW+.3,y+.7+k*1.4,x+RW+1.7,y+.7+k*1.4,.5,2])
	# bridge deck across the river
	for y in range(SY[2]-1,SY[2]+RW+1):
		for x in range(255,296):
			if g.terr[y*Grid.W+x]==30: g.fl[y*Grid.W+x]=9; g.ft[y*Grid.W+x]=Color.html("7c7a74").to_rgba32(); g.terr[y*Grid.W+x]=30
	for x in range(256,292): g.set_edge(Grid.ek(x,SY[2]-1,0,0),Grid.LOWFENCE); g.set_edge(Grid.ek(x,SY[2]+RW+1,0,0),Grid.LOWFENCE)

# ---- blocks (x,y = inner corner of a 41 x 37 lot area) -------------------------------------------------
func _b_res(x:int,y:int)->void:
	for row in 2: for i in 3:
		var p:Dictionary=DB.plans[_pick(HOUSES)]; var w:int=p.levels[0][0].length(); var h:int=p.levels[0].size(); var lx:=x+int(i*13.67); var top:=row==0
		var bx:=lx+int((13.67-w)*.5); var by:=y+3+rng.randi()%2 if top else y+37-3-h-rng.randi()%2
		var b:=place(p,bx,by,top,rng.randf()<.5); spawns.append(b.id)
		var fx:int=b.door.x; var fy:int=b.door.y
		if top: terr(fx,y-1,fx+1,fy,8)
		else: terr(fx,fy+1,fx+1,y+38,8)
		if b.has("garage"):
			var gx:int=b.garage.x; terr(gx-1,y-1 if top else b.garage.y+1,gx+2,b.garage.y if top else y+38,8)
			if rng.randf()<.6: cars.append([_pick(["car1","car2","suv","sport","pickup"]),gx+.5,(y+2.6 if top else y+34.0),(PI if top else 0.0)+(PI if rng.randf()<.5 else 0.0),rng.randf()])
		g.add_obj("mailbox",clampi(fx+1,x,x+40),y-1 if top else y+37,0,2 if top else 0)
		var ey:=y+18; var hx:=lx+13
		if i<2: for yy in range(y+4,y+18) if top else range(y+19,y+33):
			if rng.randf()<.94: g.set_edge(Grid.ek(hx,yy,0,1),Grid.FENCE)
		if top: for xx in range(lx,lx+13):
			if rng.randf()<.93: g.set_edge(Grid.ek(xx,ey,0,0),Grid.FENCE)
		var yy0=(b.y+b.h+1) if top else y+19; var yy1=(ey-1) if top else b.y-2
		if yy1-yy0>=2:
			var r:=rng.randf(); var ox:=lx+1+rng.randi()%9; var oy:=rng.randi_range(yy0,yy1-1)
			if r<.3: _try("picnic",ox,oy)
			elif r<.5: _try("bin",ox,oy)
			elif r<.6: _try("campfire",ox,oy)
			elif r<.72: _try("bench",ox,oy)
			if rng.randf()<.3 and yy1-yy0>=4: place(DB.plans.shed,lx+8,yy0 if top else yy0,not top,false)

func _try(def:String,x:int,y:int,r:=-1)->WObj:
	if r<0: r=rng.randi()%4
	var o:=WObj.new(); o.def=def; o.x=x; o.y=y; o.r=r
	for c in o.cells():
		if g.solid[c] or g.fl[c] or g.terr[c]==30: return null
	return g.add_obj(def,x,y,0,r,true)

func _lot(x0:int,y0:int,x1:int,y1:int,rows:Array,n:=.45)->void:
	terr(x0,y0,x1,y1,5)
	for yy in rows:
		var x:=x0+1
		while x+3<=x1:
			lines.append([x,yy,x,yy+5,.2,2])
			if rng.randf()<n: cars.append([_pick(["car1","car2","suv","sport","pickup","taxi","car1","car2"]),x+1.5,yy+2.6,(0.0 if rng.randf()<.5 else PI)+rng.randf_range(-.05,.05),rng.randf()])
			x+=3
		lines.append([x,yy,x,yy+5,.2,2])
func _shopfront(id:String,x:int,y:int,top:bool,mir:=false)->Dictionary:
	var p:Dictionary=DB.plans[id]; var b:=place(p,x,y,top,mir); var w:int=p.levels[0][0].length(); var h:int=p.levels[0].size()
	signs.append([p.name,Vector3(x+w*.5,p.levels.size()*3.0+.15 if p.levels.size()==1 else 3.1,(y-.16) if top else (y+h+.16)),PI if top else 0.0,_pick(["d8cfa8","c8d4d8","d8b088","b8c8a0"]),float(w)]); return b

func _b_school(x:int,y:int)->void:
	_shopfront("school",x+4,y+20,false); terr(x+14,y+33,x+17,y+38,8); terr(x+2,y+2,x+24,y+16,5); lines.append([x+3,y+9,x+23,y+9,.2,2]); lines.append([x+13,y+3,x+13,y+15,.2,2])
	for i in 4: _try("parkbench",x+26+i*4,y+4,0)
	for xx in range(x,x+41): g.set_edge(Grid.ek(xx,y,0,0),Grid.LOWFENCE)
	_lot(x+27,y+8,x+40,y+18,[y+10],.4)
func _b_grocery(x:int,y:int)->void:
	_shopfront("grocery",x+2,y+2,false); _lot(x+1,y+16,x+40,y+37,[y+17,y+28],.42); terr(x+1,y+14,x+20,y+16,8); _shopfront("pharmacy",x+24,y+6,false); terr(x+20,y+14,x+41,y+16,8)
	_try("dumpster",x+19,y+3,1); for i in 3: _try("cone",x+6+i*9,y+23,0)
func _b_shops(x:int,y:int)->void:
	terr(x,y+26,x+41,y+38,8); terr(x,y-1,x+41,y+4,8)
	_shopfront("conv",x+1,y+28,false); _shopfront("clothes",x+12,y+28,false); _shopfront("bookstore",x+23,y+28,false); _shopfront("bar",x+31,y+27,false)
	_shopfront("diner",x+2,y+2,true); _shopfront("office",x+17,y+2,true); _shopfront("bookstore",x+30,y+2,true)
	_lot(x+1,y+13,x+40,y+25,[y+16],.35); _try("dumpster",x+20,y+22,0); _try("trashbag",x+24,y+22); _try("trashbag",x+25,y+23)
func _b_medical(x:int,y:int)->void:
	_shopfront("clinic",x+2,y+2,false); terr(x+1,y+15,x+40,y+17,8); _lot(x+1,y+17,x+40,y+37,[y+18,y+29],.35); _shopfront("pharmacy",x+22,y+4,false); cars.append(["ambulance",x+13.0,y+19.0,PI*.5,.6])
	_try("plant",x+16,y+15)
func _b_civic(x:int,y:int)->void:
	_shopfront("police",x+2,y+24,false); _shopfront("library",x+25,y+26,false); terr(x+1,y+35,x+41,y+38,8); _lot(x+1,y+10,x+18,y+22,[y+12],.3); cars.append(["cop",x+5.5,y+19.5,PI*.5,.7]); cars.append(["cop",x+12.0,y+19.5,PI*.5,.4])
	_shopfront("office",x+22,y+3,true); terr(x+20,y+13,x+40,y+24,0); for i in 3: _try("parkbench",x+22+i*6,y+17,0)
	_try("roadblock",x+4,y+37,0); _try("roadblock",x+9,y+37,0)
func _b_shops2(x:int,y:int)->void:
	terr(x,y-1,x+41,y+3,8); _shopfront("hardware",x+1,y+2,true); _shopfront("diner",x+15,y+2,true); _shopfront("conv",x+30,y+2,true)
	_lot(x+1,y+13,x+40,y+24,[y+15],.4); _shopfront("gas",x+3,y+25,false); terr(x+1,y+31,x+22,y+38,5)
	for i in 3: g.add_obj("gaspump",x+4+i*4,y+34,0,0,true)
	_shopfront("clothes",x+26,y+29,false); terr(x+23,y+36,x+41,y+38,8); _try("dumpster",x+13,y+24,0)
func _b_flats(x:int,y:int)->void:
	_shopfront("apartment",x+2,y+3,true); _shopfront("apartment",x+22,y+3,true); _shopfront("apartment",x+2,y+24,false); _lot(x+22,y+22,x+40,y+36,[y+24,y+30],.5); terr(x,y+14,x+41,y+16,8)
	for i in 4: _try("bin",x+4+i*2,y+16,0)
	_try("dumpster",x+16,y+19,0); _try("picnic",x+8,y+19,0)
func _b_fire(x:int,y:int)->void:
	_shopfront("fire",x+2,y+23,false); terr(x+2,y+34,x+12,y+38,5); cars.append(["firetruck",x+5.5,y+30.7,0.0,.7]); _shopfront("church",x+27,y+24,false); terr(x+30,y+34,x+32,y+38,8)
	_shopfront("radio",x+3,y+3,true); g.add_obj("watertower",x+33,y+5,0,0,true); _lot(x+14,y+4,x+29,y+15,[y+6],.3); for i in 6: _try("parkbench",x+4+i*6,y+18,0)
func _b_industry(x:int,y:int)->void:
	_shopfront("warehouse",x+1,y+2,true); _shopfront("autoshop",x+23,y+3,true); terr(x,y-1,x+41,y+3,5); terr(x,y+14,x+41,y+22,5); _shopfront("factory",x+2,y+25,false); terr(x,y+34,x+41,y+38,5)
	g.add_obj("shipcontainer",x+24,y+17,0,0,true); g.add_obj("shipcontainer",x+32,y+17,0,0,true); g.add_obj("substation",x+31,y+27,0,0,true); g.add_obj("fuelstation",x+24,y+30,0,0,true)
	for i in range(28,37): g.set_edge(Grid.ek(x+i,y+25,0,0),Grid.LOWFENCE)
	cars.append(["van",x+8.0,y+18.0,PI*.5,.5]); cars.append(["pickup",x+29.0,y+14.0,.3,.2]); cars.append(["car1",x+36.0,y+13.5,1.2,.05])

func _outskirts()->void:
	# farms south of town
	for f in [[52,262],[158,264]]:
		var x:int=f[0]; var y:int=f[1]; var b:=place(DB.plans.h_farm,x,y,false,rng.randf()<.5); spawns.append(b.id); place(DB.plans.barn,x+22,y+2,false,false); g.add_obj("silo",x+35,y+2,0,0,true); g.add_obj("well",x+15,y+4,0,0,true)
		g.add_obj("coop",x+17,y+12,0,0,true); g.add_obj("trough",x+23,y+15,0,0,true); terr(x+4,245 if false else 243,x+7,y+14,7); terr(x+7,y+11,x+30,y+14,7); cars.append(["tractor",x+20.0,y+11.5,rng.randf()*6.0,.6]); cars.append(["pickup",x+9.0,y+12.0,PI*.5,.5])
		terr(x-10,y+20,x+34,y+44,3)
		for i in range(-12,37): g.set_edge(Grid.ek(x+i,y+18,0,0),Grid.LOWFENCE if absi(i-6)>1 else 0); g.set_edge(Grid.ek(x+i,y+46,0,0),Grid.LOWFENCE)
		for j in range(18,46): g.set_edge(Grid.ek(x-12,y+j,0,1),Grid.LOWFENCE); g.set_edge(Grid.ek(x+37,y+j,0,1),Grid.LOWFENCE)
		for r in 6: for c in 18:
			if rng.randf()<.34:
				var o:=g.add_obj("planter",x-8+c*2,y+22+r*4,0,0,true); o.st={"crop":_pick(["corn","wheat","corn","pumpkin"]),"stage":rng.randf_range(1.5,3.0),"moist":45.0,"fert":0.0,"health":70.0,"wild":true}
	# cabins, camp, waterworks
	for c in [[60,14,false],[14,84,false],[296,150,false],[288,214,false]]:
		var b:=place(DB.plans.h_cabin,c[0],c[1],false,rng.randf()<.5); spawns.append(b.id); _try("campfire",c[0]+3,c[1]+8); _try("picnic",c[0]+6,c[1]+8,0)
	for c in [[104,18],[14,200],[300,250]]: _try("tent",c[0],c[1],0); _try("campfire",c[0]+4,c[1]+2); _try("crate",c[0]+4,c[1]+5)
	place(DB.plans.waterworks,254,100,false,false); terr(252,108,264,111,7); terr(251,92,254,110,7)
	place(DB.plans.h_small,18,146+8,true,false); terr(8,150,34,153,7)
	# pile-up on the western road
	for i in 5: cars.append([_pick(["car1","car2","suv","sport","pickup"]),16.0+i*4.6,SY[2]+1.8+(i%2)*3.2,PI*.5+rng.randf_range(-.6,.6),.04])
	_try("roadblock",12,SY[2]+1,1); _try("roadblock",12,SY[2]+4,1)

func _street_furniture()->void:
	for j in SY.size():
		for x in range(SX[0]+14,SX[4],26): g.add_obj("streetlight",x,SY[j]-1,0,0,true)
		for x in range(SX[0]+20,SX[4],34):
			if g.solid[Grid.ci(x,SY[j]+RW+1)]==0 and (j<4): g.add_obj("powerpole",x,SY[j]+RW+1,0,0,true)
	for i in SX.size():
		for y in range(SY[0]+20,SY[4],30): g.add_obj("streetlight",SX[i]-1,y,0,1,true)
	for i in range(1,4): for j in range(1,4): g.add_obj("trafficlight",SX[i]-1,SY[j]-1,0,rng.randi()%4,true)
	for k in 26:
		var x:int=_pick(SX)+RW+1; var y:=rng.randi_range(SY[0],SY[4]); _try("hydrant" if k%3==0 else ("trashbag" if k%3==1 else "bin"),x,y,1)
	for k in 26:
		var ew:=rng.randf()<.5; var a:int=_pick(SY) if ew else _pick(SX); var p:=rng.randf_range(SX[0]+10,SX[4]); var off:float=1.3 if rng.randf()<.5 else 5.7
		if ew: cars.append([_pick(["car1","car2","suv","sport","pickup","taxi","van","camper","bus"]),p,a+off,PI*.5*(1 if off<3 else -1)+rng.randf_range(-.12,.12),rng.randf()*.8])
		else: cars.append([_pick(["car1","car2","suv","sport","pickup","taxi","van"]),a+off,p,(0.0 if off<3 else PI)+rng.randf_range(-.12,.12),rng.randf()*.8])

func thin_summit()->void:
	for idx in range(trees.size()-1,-1,-1):
		var t:Array=trees[idx]
		var h:=g.altitude(t[1],t[2])
		if h<7 or (h<14 and t[0]==2 and idx%3==0): continue
		if t[0]!=3: g.solid[Grid.ci(int(t[1]),int(t[2]))]=0
		trees.remove_at(idx)

# Clear only the trailhead after rolling the forest to preserve all other trees.
func clear_trailhead(site:int)->void:
	var center:=Atlas.site_anchor(world,site)+Vector2(2,1)
	for idx in range(trees.size()-1,-1,-1):
		var t:Array=trees[idx]
		if center.distance_squared_to(Vector2(t[1],t[2]))>31: continue
		if t[0]!=3: g.solid[Grid.ci(int(t[1]),int(t[2]))]=0
		trees.remove_at(idx)
	var camp:=Vector2i(Atlas.site_anchor(world,site))
	_try("tent",camp.x-2,camp.y-1,0)
	_try("campfire",camp.x+1,camp.y-2,0)
func _trees(from:=Vector2i.ZERO,to:=Vector2i(9999,9999))->void:
	for y in range(maxi(3,from.y),mini(Grid.H-3,to.y)): for x in range(maxi(3,from.x),mini(Grid.W-3,to.x)):
		if not stream and x==3: progress=71+int(29.*y/Grid.H)
		var i:=Grid.ci(x,y); var t:=g.terr[i]
		if t>3 or g.bld[i] or g.solid[i] or g.fl[i]: continue
		var f:=forest(x,y); var p:=.006
		if f>.25: p=.035+f*.05
		var town:bool=x>SX[0] and x<SX[4] and y>SY[0] and y<SY[4]
		if world!=0:
			var pc:=Vector2i(floori((x-29)/52.),floori((y-28)/48.))
			town=lots.has(pc)
			if not town:
				p*=.68 if world!=4 else .88
				if Grid.W==Grid.COUNTY and mini(mini(x,y),mini(Grid.W-x,Grid.H-y))<100: p=maxf(.093,p)
			elif lots[pc] in ["B","X","P","D","I"]: p=.004
			else: p=.017
		elif town: p=.02
		if rng.randf()>p: continue
		var ok:=true
		for dy in range(-1,2): for dx in range(-1,2):
			var j:=Grid.ci(x+dx,y+dy)
			if g.solid[j] or g.bld[j] or g.terr[j]>=4: ok=false
		if not ok: continue
		var ty:int=[0,0,1,2,2,4][rng.randi()%6] if f>.25 else [0,1,1,0,3,3][rng.randi()%6]
		if f>.8: ty=[2,2,2,0,4,1][rng.randi()%6]
		if local_world(x,y)==4 and rng.randf()<.70: ty=2
		if rng.randf()<.25: ty=3
		if stream and (g.altitude(x+.5,y+.5)>9. or g.at.has(i) or reserved.has(i)): continue
		trees.append([ty,x+.5,y+.5,rng.randf_range(.8,1.25),rng.randf()*TAU,100.0])
		if ty!=3: g.solid[i]=1

# ---- building stamping ------------------------------------------------------------------------------------
func place(p:Dictionary,bx:int,by:int,rot:bool,mir:bool)->Dictionary:
	var w:int=p.levels[0][0].length(); var h:int=p.levels[0].size(); var st:Array=STYLE[p.style]
	var b:={"id":g.blds.size(),"plan":p.id,"name":p.name,"x":bx,"y":by,"w":w,"h":h,"rot":rot,"wl":st[0],"wc":Color.html(_pick(st[1])),"rc":Color.html(_pick(ROOFC)),"roof":p.roof,"levels":p.levels.size(),"rooms":[],"looted":0.0,"decay":rng.randf()*.3}
	g.blds.append(b); var L:=[]
	for lv in p.levels.size():
		var m:=[]
		for y in h:
			var row:=[]
			for x in w:
				var c:String=p.levels[lv][(h-1-y) if rot else y][(w-1-x) if mir!=rot else x]; row.append(c)
			m.append(row)
		L.append(m)
	var fd:=2 if rot else 0
	for lv in L.size(): _level(p,b,L[lv],bx,by,lv,fd)
	if not stream:
		for lv in L.size(): _furnish(b,lv)
	return b

func _level(p:Dictionary,b:Dictionary,m:Array,bx:int,by:int,lv:int,fd:int)->void:
	var h:=m.size(); var w:int=m[0].size(); var ids:={}
	var is_st:=func(c): return c>="1" and c<="4"
	for y in h: for x in w:
		if m[y][x]=="." or ids.has(Vector2i(x,y)): continue
		var c:String=m[y][x]; var stq:bool=is_st.call(c); var r:={"id":g.rooms.size(),"b":b.id,"c":"*" if stq else c,"t":"stair" if stq else p.map.get(c,"storage"),"l":lv,"cells":[]}
		g.rooms.append(r); b.rooms.append(r.id); var q:=[Vector2i(x,y)]; ids[q[0]]=r.id
		while q.size()>0:
			var a:Vector2i=q.pop_back(); r.cells.append(Grid.ci(bx+a.x,by+a.y,lv))
			for d in 4:
				var n:=a+Vector2i(Grid.DX[d],Grid.DY[d])
				if n.x<0 or n.y<0 or n.x>=w or n.y>=h or ids.has(n): continue
				if m[n.y][n.x]==c or (stq and is_st.call(m[n.y][n.x])): ids[n]=r.id; q.append(n)
		var rd:Dictionary=DB.rooms.get(r.t,DB.rooms.hall)
		for i in r.cells:
			g.room[i]=r.id; g.bld[i%Grid.N]=b.id; g.roofed[i]=1; g.ft[i]=rd.ft.to_rgba32()
			var cc:=Grid.cell_of(i)
			if stq:
				var s:int=int(m[cc.y-by][cc.x-bx])
				if lv==0 or b.levels>lv+1: g.stair[i]=s+(8 if fd==2 else 0); g.fl[i]=rd.floor+1
				if lv>0 and g.stair[i-Grid.N]>0: g.fl[i]=0; g.stair[i]=0
			else: g.fl[i]=rd.floor+1
	# walls between different rooms
	for y in range(0,h+1): for x in range(0,w+1):
		var a:int=ids.get(Vector2i(x,y),0)
		if y<=h and x<w and a!=ids.get(Vector2i(x,y-1),0): g.set_edge(Grid.ek(bx+x,by+y,lv,0),Grid.WALL)
		if x<=w and y<h and a!=ids.get(Vector2i(x-1,y),0): g.set_edge(Grid.ek(bx+x,by+y,lv,1),Grid.WALL)
	# stair openings
	var up:=2 if fd==0 else 0; var root:=0; var linked:={}
	for y in h: for x in w:
		var c:String=m[y][x]
		if c=="1" and b.levels>lv+1:
			var k:=Grid.edge_key(bx+x,by+y,lv,(up+2)%4); g.set_edge(k,Grid.NONE); linked[ids[Vector2i(x,y)]]=true
		if c=="4" and lv>0: 
			var k:=Grid.edge_key(bx+x,by+y,lv,up); g.set_edge(k,Grid.NONE); root=ids.get(Vector2i(x+Grid.DX[up],y+Grid.DY[up]),0); linked[ids[Vector2i(x,y)]]=true
	# shared borders
	var adj:={}; var ext:={}
	for v in ids:
		for d in 4:
			var o:int=ids.get(v+Vector2i(Grid.DX[d],Grid.DY[d]),0); var a:int=ids[v]
			if o==a: continue
			if o==0:
				if not ext.has(a): ext[a]=[]
				ext[a].append([bx+v.x,by+v.y,d])
			else:
				var kk:=Vector2i(a,o)
				if not adj.has(kk): adj[kk]=[]
				adj[kk].append([bx+v.x,by+v.y,d])
	var find:=func(ch:String,pub:bool)->int:
		var best:=0; var bs:=-1
		for r in b.rooms:
			var R:Dictionary=g.rooms[r]
			if R.l!=lv or R.c!=ch: continue
			var n:=0
			for e in ext.get(r,[]): if e[2]==fd or not pub: n+=1
			if n>bs: bs=n; best=r
		return best
	if lv==0:
		var fr:PackedStringArray=p.front.split(",")
		for i in fr.size():
			var r:int=find.call(fr[i],true)
			if root==0: root=r
			var ty:String=g.rooms[r].t; var es:=[]
			for e in ext.get(r,[]): if e[2]==fd: es.append(e)
			es.sort_custom(func(q,s): return q[0]<s[0])
			if es.is_empty(): continue
			if ty in ["garage","firebay","autobay","warehouse","factory","barn"]:
				var wd:=2 if ty=="garage" else 3; var n:=1 if es.size()<9 else 2
				for q in n:
					var s:int=int(es.size()*(q+1.0)/(n+1.0)-wd*.5)
					for z in wd:
						var e:Array=es[clampi(s+z,0,es.size()-1)]; g.set_edge(Grid.edge_key(e[0],e[1],lv,fd),Grid.GARAGE); g.rec(Grid.edge_key(e[0],e[1],lv,fd)).lock=ty=="garage" and rng.randf()<.5
					if q==0: b.garage=Vector2i(es[clampi(s+wd/2,0,es.size()-1)][0],es[0][1]); if not b.has("door"): b.door=b.garage
				if i==0 or fr.size()==1:
					var e:Array=es[0] ; g.set_edge(Grid.edge_key(e[0],e[1],lv,fd),Grid.DOOR); g.rec(Grid.edge_key(e[0],e[1],lv,fd)); b.door=Vector2i(e[0],e[1])
			else:
				var mid:=es.size()/2; var wide=es.size()>=6 and p.win==2
				for z in (2 if wide else 1):
					var e:Array=es[mid-z]; var k:=Grid.edge_key(e[0],e[1],lv,fd); g.set_edge(k,Grid.DOOR); g.rec(k).lock=rng.randf()<.35 and not wide
					if not b.has("door") or i==0: b.door=Vector2i(e[0],e[1])
		var br:int=find.call(p.back,false); var bs:=[]
		for e in ext.get(br,[]): if e[2]==(fd+2)%4: bs.append(e)
		if bs.is_empty(): for e in ext.get(br,[]): if e[2]!=fd: bs.append(e)
		if bs.size()>0 and p.id!="shed": var e:Array=bs[bs.size()/2]; var k:=Grid.edge_key(e[0],e[1],lv,e[2]); g.set_edge(k,Grid.DOOR); g.rec(k).lock=rng.randf()<.45
	# interior doors: cheapest tree through public rooms
	var pri:=func(t:String)->int: return {"hall":0,"lobby":0,"living":1,"living_apt":1,"waiting":1,"dining":3,"kitchen":4,"breakroom":4,"stair":99,"bathroom":40,"restroom":40,"closet":50,"garage":30,"cell":60}.get(t,8 if not t in ["grocery","convenience","restaurant","bar","pharmacy","hardware","clothing","library","warehouse","autobay","factory","firebay","chapel"] else 1)
	if root==0 and b.rooms.size()>0:
		for r in b.rooms: if g.rooms[r].l==lv and g.rooms[r].t!="stair": root=r; break
	var inn:={root:true}; var todo:={}
	for r in b.rooms: if g.rooms[r].l==lv and r!=root and g.rooms[r].t!="stair": todo[r]=true
	var opn:=["living","living_apt","dining","kitchen","hall"]
	while todo.size()>0:
		var bk:=Vector2i(-1,-1); var bc:=9999.0
		for kk in adj:
			if inn.has(kk.x) and todo.has(kk.y):
				var c:float=pri.call(g.rooms[kk.x].t)*3.0+pri.call(g.rooms[kk.y].t)-minf(adj[kk].size(),4)*.3
				if c<bc: bc=c; bk=kk
		if bk.x<0: break
		var L:Array=adj[bk]; var e:Array=L[L.size()/2] if L.size()<5 else L[1+rng.randi()%(L.size()-2)]
		var t1:String=g.rooms[bk.x].t; var t2:String=g.rooms[bk.y].t; var k:=Grid.edge_key(e[0],e[1],lv,e[2])
		if t1 in opn and t2 in opn and not (t1=="hall" and t2=="kitchen"): g.set_edge(k,Grid.ARCH)
		else:
			g.set_edge(k,Grid.DOOR); g.rec(k).open=rng.randf()<.25; g.rec(k).lock=t2 in ["armory","pharmstore"] and rng.randf()<.8
			if t2=="cell": g.rec(k).open=true
			g.refresh_edge(k)
		inn[bk.y]=true; todo.erase(bk.y)
	# windows
	for r in ext:
		var R:Dictionary=g.rooms[r]
		if R.t in ["garage","closet","stair","firebay","armory","storage","barn","shed"]: continue
		for e in ext[r]:
			var k:=Grid.edge_key(e[0],e[1],lv,e[2]); var s:int=(e[0]-bx) if e[2]%2==0 else (e[1]-by); var sp:int=p.win if e[2]==fd or p.win>2 else 4
			if R.t in ["bathroom","restroom"]: sp=4
			if g.kind(k)!=Grid.WALL or s%sp!=1: continue
			g.set_edge(k,Grid.WINDOW); var rc:=g.rec(k)
			if R.t in ["living","living_apt","bedroom","master","dining","study"]: rc.curtain=1 if rng.randf()<.7 else 0
			if rng.randf()<.07: rc.broken=true
			g.refresh_edge(k)

# ---- furniture --------------------------------------------------------------------------------------------
func _furnish(b:Dictionary,lv:int)->void:
	for rid in b.rooms:
		var R:Dictionary=g.rooms[rid]
		if R.l!=lv or R.t=="stair" or not DB.rooms.has(R.t): continue
		var keep:={}; var cells:={}
		for i in R.cells:
			cells[i]=0
			if reserved.has(i): keep[i]=true
		for i in R.cells:
			var c:=Grid.cell_of(i)
			for d in 4:
				var kd:=g.kind(Grid.edge_key(c.x,c.y,lv,d))
				# Low bits are wall directions, next nibble is windows, upper bits count walls.
				if kd==Grid.WALL or kd==Grid.WINDOW: cells[i]+=256+(1<<d)+(16<<d if kd==Grid.WINDOW else 0)
				if kd in [Grid.DOOR,Grid.ARCH,Grid.GARAGE] or (kd==Grid.NONE and not cells.has(Grid.ci(c.x+Grid.DX[d],c.y+Grid.DY[d],lv))): keep[i]=true
		var tables:=[]
		for f in DB.rooms[R.t].furn:
			for n in f[1]:
				if n>0 and rng.randf()<.12 and f[2]!="r": continue
				var o:=_place_in(R,cells,keep,f[0],f[2],tables)
				if o and f[0] in ["diningtable","roundtable","table"]: tables.append(o)

func _place_in(R:Dictionary,cells:Dictionary,keep:Dictionary,def:String,how:String,tables:Array)->WObj:
	var D:Dictionary=DB.objects.get(def,{}); if D.is_empty(): push_warning("no object "+def); return null
	var cand:=[]; var dw:=int(D.w); var dd:=int(D.d); var lv:int=R.l; var flat:=D.has("flat") and def!="pallet"
	for i in R.cells:
		var c:=Grid.cell_of(i)
		for r in 4:
			var sw:=dd if r&1 else dw; var sh:=dw if r&1 else dd; var ok:=true; var back:=0; var side:=0; var low:=true
			for y in sh:
				for x in sw:
					var j:int=i+x+y*Grid.W
					var flags:int=cells.get(j,-1)
					if flags<0 or (stream and (reserved.has(j) or g.at.has(j))) or (not flat and (g.solid[j] or keep.has(j) or g.at.has(j))): ok=false; break
					if flags:
						var rear:=(r+2)%4
						var has_back:=(flags>>rear)&1
						back+=has_back; side+=(flags>>8)-has_back
						if flags&(16<<rear): low=false
				if not ok: break
			if not ok: continue
			var sc:=rng.randf()
			match how:
				"w": if back<dw or (not low and float(D.h)>1.2): continue
				"k":
					if back<1: continue
					sc+=side*2.0
				"c": if back+side>0 and R.cells.size()>14: sc-=2.0
				"r":
					if r!=0 or (c.y-R_min(R).y)%3!=1 or keep.size()==0: continue
					if (c.x-R_min(R).x)%7==6: continue
					sc=1.0-(c.y*Grid.W+c.x)*.00001 if rng.randf()<.9 else .1
				"f": 
					var nd:=99.0
					for q in keep: var kc:=Grid.cell_of(q); nd=minf(nd,Vector2(kc.x-c.x,kc.y-c.y).length())
					if r!=(1 if c.x<g.blds[R.b].x+g.blds[R.b].w/2 else 3): continue
					sc=-absf(nd-2.5)
				"t":
					var hit:=false
					for t in tables:
						var fx:int=c.x+Grid.DX[r]; var fy:int=c.y+Grid.DY[r]
						if Grid.ci(fx,fy,lv) in t.cells(): hit=true
					if not hit: continue
			cand.append([sc,c.x,c.y,r])
	cand.sort_custom(func(a,b): return a[0]>b[0])
	for q in mini(cand.size(),6):
		var a:Array=cand[q]; var o:=g.add_obj(def,a[1],a[2],lv,a[3],how in ["c","r"])
		if int(D.block)==0 or _connected(R,cells,keep): return o
		g.remove_obj(o)
	return null
func R_min(R:Dictionary)->Vector2i:
	if not R.has("mn"):
		var m:=Vector2i(9999,9999)
		for i in R.cells: var c:=Grid.cell_of(i); m=Vector2i(mini(m.x,c.x),mini(m.y,c.y))
		R.mn=m
	return R.mn
func _connected(R:Dictionary,cells:Dictionary,keep:Dictionary)->bool:
	if keep.is_empty(): return true
	var q:=[keep.keys()[0]]; var seen:={q[0]:true}; var offsets:=[Grid.W,1,-Grid.W,-1]
	while q.size()>0:
		var i:int=q.pop_back()
		for offset:int in offsets:
			var j:=i+offset
			if cells.has(j) and not seen.has(j) and g.solid[j]==0: seen[j]=true; q.append(j)
	for k in keep: if not seen.has(k): return false
	var free:=0
	for i in R.cells: if g.solid[i]==0: free+=1
	return seen.size()>=free-1

# ---- large counties -------------------------------------------------------------------------------------------
# Noise is seeded per band. Only the owner writes the shared grid.
static func _band(seed_:int,area:int,width:int,start:int,end:int)->PackedByteArray:
	var n:=FastNoiseLite.new(); n.seed=absi(seed_%1900000000)+61; n.frequency=.021
	var fine:=FastNoiseLite.new(); fine.seed=n.seed+97; fine.frequency=.083
	var woods:=FastNoiseLite.new(); woods.seed=absi(seed_%2000000000)+area*11; woods.frequency=.03
	var out:=PackedByteArray(); out.resize((end-start)*width)
	var shift:=Atlas.SHIFT if width==1600 else Vector2i.ZERO
	var bases:=[0.,.31,.53,.15,.73]
	for y in range(start,end):
		for x in width:
			var i:=(y-start)*width+x
			if (Atlas.county_water(x,y) if width==1600 else Atlas.water(area,x,y)):
				out[i]=30; continue
			var district:=Atlas.local(x-shift.x,y-shift.y) if area==5 else area
			var v:=n.get_noise_2d(x,y); var patch:=fine.get_noise_2d(x,y)
			var ground:=1 if v>.18 else 0
			if patch>.42: ground=2
			if patch>-.05 and bases[district]+woods.get_noise_2d(x,y)*.96>.51: ground=3
			if district==3 and (x>350 or v>.45): ground=2
			out[i]=ground
	return out
func _large_terrain()->void:
	var count:=clampi(OS.get_processor_count()-2,1,6)
	var bands:=[]
	for i in count:
		var job:=_band.bind(seed_value,world,Grid.W,i*Grid.H/count,(i+1)*Grid.H/count)
		var worker:=Thread.new()
		if worker.start(job)==OK: bands.append(worker)
		else: bands.append(job.call())
	var joined:=PackedByteArray()
	for i in count:
		var band:PackedByteArray=bands[i].wait_to_finish() if bands[i] is Thread else bands[i]
		joined.append_array(band); progress=int(40.*(i+1)/count)
	g.terr=joined
	# A narrow, irregular strand follows the waterline.
	for y in range(2,Grid.H-2):
		for x in range(2,Grid.W-2):
			var i:=Grid.ci(x,y)
			if g.terr[i]!=30 and (g.terr[i-2]==30 or g.terr[i+2]==30 or g.terr[i-2*Grid.W]==30 or g.terr[i+2*Grid.W]==30): g.terr[i]=2
func _large_roads()->void:
	paved=Atlas.county_roads() if Grid.W==Grid.COUNTY else Atlas.network(world)
	var ends:={}
	for key in paved:
		var a:=Atlas.corner(key.x,key.y)
		var v:=Vector2i.DOWN if key.z else Vector2i.RIGHT
		var len_:=48 if key.z else 52
		var b:=a+v*len_
		ends[a]=int(ends.get(a,0))+1; ends[b]=int(ends.get(b,0))+1
		var water_count:=0
		for j in len_:
			var q:=a+v*j+Vector2i(3,3)
			if g.terr[Grid.ci(q.x,q.y)]==30: water_count+=1
		if water_count>3: bridges.append([a,b])
		var t:int=paved[key]
		terr(a.x-1,a.y-1,b.x+8,b.y+8,8 if t==4 else 2)
	for key in paved:
		var a:=Atlas.corner(key.x,key.y)
		var v:=Vector2i.DOWN if key.z else Vector2i.RIGHT
		var b:=a+v*(48 if key.z else 52); var t:int=paved[key]
		terr(a.x,a.y,b.x+7,b.y+7,t)
		if t==4:
			var start:=Vector2(a)+Vector2(3.5,3.5)+Vector2(v)*4.5
			var end:=Vector2(b)+Vector2(3.5,3.5)-Vector2(v)*4.5
			lines.append([start.x,start.y,end.x,end.y,.16,1 if (key.y in [2,6,10] and key.z==0) or (key.x in [2,7] and key.z==1) else 0])
			var lamp:=a+v*17+(Vector2i(-1,1) if key.z else Vector2i(0,-1))
			if (world!=4 and world!=2) or rng.randf()<.58: g.add_obj("streetlight",lamp.x,lamp.y,0,key.z,true)
			if rng.randf()<.17:
				var spot:=Vector2(a)+Vector2(v)*rng.randf_range(14,35)+(Vector2(1.15,0.) if key.z else Vector2(0.,1.15))
				cars.append([_pick(["pickup","car1","car2","taxi","van","suv"]),spot.x,spot.y,(0.0 if key.z else PI*.5)+rng.randf_range(-.11,.11),rng.randf_range(.03,.7)])
	for pos in ends:
		if ends[pos]<4: continue
		var x:int=pos.x; var y:int=pos.y
		g.add_obj("trafficlight",x-1,y-1,0,rng.randi()%4,true)
		for j in 5:
			lines.append([x+.7+j*1.4,y-1.7,x+.7+j*1.4,y-.3,.5,2])
			lines.append([x-1.7,y+.7+j*1.4,x-.3,y+.7+j*1.4,.5,2])
	for bridge in bridges:
		var a:Vector2i=bridge[0]; var b:Vector2i=bridge[1]; var vertical:=a.y!=b.y
		for j in range(10,(b.y-a.y if vertical else b.x-a.x)-3):
			for offset in [-1,8]:
				var c:=a+(Vector2i(offset,j) if vertical else Vector2i(j,offset))
				var sample:=a+(Vector2i(-3 if offset<0 else 10,j) if vertical else Vector2i(j,-3 if offset<0 else 10))
				if g.terr[Grid.ci(sample.x,sample.y)]==30:
					g.set_edge(Grid.ek(c.x,c.y,0,1 if vertical else 0),Grid.RAIL)

func _parcels()->void:
	var rows:Array=Atlas.rows(world)
	for y in rows.size():
		for x in rows[y].length():
			var letter:String=rows[y][x]
			if letter!=".": lots[Vector2i(x,y)+(Vector2i(3,3) if Grid.W==Grid.COUNTY else Vector2i.ZERO)]=letter
	if Grid.W==Grid.COUNTY: lots.merge(Atlas.RURAL)
	# Exchange stores, villages and housing locally without moving a bridge,
	# utility plant, campsite or a district's defining landmark.
	var donor:={}
	for p in lots:
		if not lots[p] in ["R","A","S","G","V","O"]: continue
		var name_:=region_id(Atlas.centre(p.x,p.y).x,Atlas.centre(p.x,p.y).y)
		if not donor.has(name_): donor[name_]=[]
		donor[name_].append(p)
	for group in donor.values():
		for j in range(group.size()-1,0,-1):
			if rng.randf()<.44: continue
			var a:Vector2i=group[j]; var b:Vector2i=group[rng.randi_range(0,j)]
			var temp:String=lots[a]; lots[a]=lots[b]; lots[b]=temp
	var built:=0
	for pos in lots:
		built+=1; progress=46+int(22.*built/lots.size())
		var point:=Atlas.corner(pos.x,pos.y)+Vector2i(9,9)
		var x:=point.x; var y:=point.y; var k:String=lots[pos]
		for yy in range(y-1,y+39):
			for xx in range(x-1,x+43):
				if g.terr[Grid.ci(xx,yy)]==30: g.terr[Grid.ci(xx,yy)]=5 if k in ["D","I","P"] else 0
		var before:=g.blds.size(); var people_pos:=Atlas.centre(pos.x,pos.y)
		var district:=region_id(people_pos.x,people_pos.y)
		call("_b_"+Atlas.LETTERS[k],x,y)
		for i in range(before,g.blds.size()):
			g.blds[i].district=district; g.blds[i].parcel=k
			zone_by[i]=district
			if k=="P" and local_world(x,y)==3: g.blds[i].wc=Color("677377")
			if local_world(x,y)==4 and g.blds[i].plan.begins_with("h_"): g.blds[i].rc=Color("4b5c68")
	for index in regions().size():
		var anchor:=district_point(index); var nearest:=0; var d:=INF
		for b in g.blds.slice(1):
			var dist:=anchor.distance_to(Vector2(b.x+b.w*.5,b.y+b.h*.5))
			if dist<d and b.has("door"): d=dist; nearest=b.id
		districts.append(nearest)

func _b_farmland(x:int,y:int)->void:
	var b:=place(DB.plans.h_farm,x+2,y+3,false,rng.randf()<.5); spawns.append(b.id)
	place(DB.plans.barn,x+24,y+4,false,rng.randf()<.5)
	terr(x+1,y+14,x+40,y+18,7); terr(x+18,y-2,x+22,y+38,7)
	g.add_obj("well",x+15,y+7,0,0,true); g.add_obj("silo",x+36,y+4,0,0,true)
	g.add_obj("coop",x+28,y+20,0,0,true); g.add_obj("trough",x+32,y+23,0,0,true)
	cars.append(["tractor",x+17.,y+20.,0.,.65])
	terr(x+1,y+19,x+16,y+36,3)
	for row in 6:
		for j in 6:
			var v:=g.add_obj("planter",x+2+2*j,y+20+row*2,0,0,true)
			if rng.randf()<.7: v.st={"crop":_pick(["wheat","corn","tomato","carrot","potato"]),"stage":rng.randf_range(1.1,3.1),"moist":52.,"fert":0.,"health":76.,"wild":true}
	for a in range(23,40): g.set_edge(Grid.ek(x+a,y+29,0,0),Grid.LOWFENCE)
func _b_orchard(x:int,y:int)->void:
	place(DB.plans.h_small,x+3,y+3,false,false)
	place(DB.plans.shed,x+18,y+6,false,false)
	for a in 6:
		for b in 4:
			var tx:=x+3+6*a; var ty:=y+14+6*b
			trees.append([0,tx+.5,ty+.5,.82,rng.randf()*TAU,100.]); g.solid[Grid.ci(tx,ty)]=1
	g.add_obj("well",x+24,y+9,0,0,true); _try("crate",x+25,y+8); _try("crate",x+26,y+8)
func _b_village(x:int,y:int)->void:
	terr(x-1,y+15,x+42,y+21,7)
	for q in 3:
		var dx:=x+q*14; var top:=q==1
		var b:=place(DB.plans[_pick(HOUSES)],dx+1,y+(23 if top else 2),top,rng.randf()<.5)
		spawns.append(b.id); _try("mailbox",dx+7,y+(22 if top else 14),0)
	place(DB.plans.shed,x+3,y+30,true,false)
	g.add_obj("well",x+32,y+30,0,0,true)
	cars.append(["pickup",x+26.,y+19.,1.57,.66])
func _b_camp(x:int,y:int)->void:
	var b:=place(DB.plans.h_cabin,x+3,y+6,false,rng.randf()<.5); spawns.append(b.id)
	place(DB.plans.h_cabin,x+26,y+25,true,false)
	terr(x+12,y-1,x+17,y+38,7); terr(x+2,y+13,x+33,y+17,7)
	g.add_obj("tent",x+21,y+9,0,0,true); g.add_obj("campfire",x+23,y+10,0,0,true)
	_try("archery_target",x+9,y+30,0); _try("picnic",x+6,y+18,0); _try("crate",x+4,y+18); _try("parkbench",x+21,y+18)
	cars.append(["camper",x+15.,y+25.,0.,.66])
func _b_lodge(x:int,y:int)->void:
	place(DB.plans.h_twobrick,x+3,y+3,false,false)
	_shopfront("diner",x+23,y+5,false)
	place(DB.plans.h_cabin,x+4,y+27,true,false)
	place(DB.plans.h_cabin,x+26,y+27,true,false)
	_lot(x+1,y+14,x+38,y+24,[y+16],.24)
	g.add_obj("campfire",x+18,y+27,0,0,true); _try("archery_target",x+19,y+32,0); _try("picnic",x+20,y+26)
func _b_mill(x:int,y:int)->void:
	_shopfront("warehouse",x+2,y+3,true)
	place(DB.plans.barn,x+25,y+3,false,false)
	terr(x,y+14,x+41,y+22,7)
	for q in 3:
		_try("crate",x+3+q*3,y+25)
		_try("barrel",x+15+q*3,y+31)
	place(DB.plans.h_cabin,x+27,y+26,true,false)
	cars.append(["pickup",x+20.,y+16.,1.57,.83])
func _b_freight(x:int,y:int)->void:
	terr(x,y,x+41,y+38,5); _shopfront("warehouse",x+2,y+2,true)
	_shopfront("autoshop",x+22,y+2,true)
	for col in 4:
		for row in 2:
			g.add_obj("shipcontainer",x+1+col*10,y+22+row*8,0,0,true)
		g.add_obj("barrel",x+8+col*10,y+24,0,0,true)
	cars.append(["van",x+31.,y+17.,1.57,.48])
func _b_quay(x:int,y:int)->void:
	terr(x-1,y-1,x+43,y+39,5 if local_world(x,y)==3 else 8)
	_shopfront("conv",x+2,y+4,true); place(DB.plans.shed,x+19,y+5,false,false)
	terr(x+10,y+12,x+43,y+17,7)
	# Water fingers between timber piers. Each landing still connects to shore.
	for row in [0,1]:
		var z:int=y+19+row*9
		terr(x+14,z,x+43,z+6,30)
		for i in range(12,32):
			var tile:=Grid.ci(x+i,z+2); g.fl[tile]=10; g.ft[tile]=Color("998160").to_rgba32()
		_try("barrel",x+11,z)
		_try("crate",x+12,z+4)
	for a in [26,34]: g.add_obj("shipcontainer",x+a,y+4,0,0,true)
	cars.append(["pickup",x+6.,y+24.,.0,.61])
func _b_water(x:int,y:int)->void:
	terr(x,y+12,x+42,y+17,7); place(DB.plans.waterworks,x+5,y+5,false,false)
	g.add_obj("watertower",x+19,y+6,0,0,true)
	place(DB.plans.h_cabin,x+25,y+24,true,false)
	terr(x+1,y+21,x+21,y+36,30); terr(x+10,y+17,x+13,y+25,8)
	_try("parkbench",x+14,y+18,0); _try("barrel",x+22,y+17)
func _b_truckstop(x:int,y:int)->void:
	terr(x,y,x+41,y+37,5); _shopfront("gas",x+3,y+4,false)
	for q in 4: g.add_obj("gaspump",x+2+q*4,y+14,0,0,true)
	_shopfront("diner",x+24,y+25,true)
	_lot(x+22,y+2,x+40,y+14,[y+5],.47)
	cars.append(["van",x+11.,y+23.,1.57,.72])
func _b_market(x:int,y:int)->void:
	_shopfront("conv",x+3,y+4,false); _shopfront("bookstore",x+24,y+5,false)
	terr(x,y+15,x+42,y+21,8)
	for q in 6:
		var xx:=x+3+6*q
		g.add_obj("table",xx,y+24,0,0,true); g.add_obj("crate",xx+1,y+27,0,0,true)
	_try("picnic",x+4,y+32); _try("bench",x+30,y+32)

func _shoreline()->void:
	for y in Grid.H:
		for x in Grid.W:
			var depth:=mini(mini(x,y),mini(Grid.W-1-x,Grid.H-1-y))
			if depth>30 or not Atlas.shore(x,y,Grid.W): continue
			var i:=Grid.ci(x,y)
			if not g.bld[i] and not g.at.has(i) and g.fl[i]==0: g.terr[i]=30
func _b_works(x:int,y:int)->void:
	terr(x,y,x+41,y+37,5)
	_shopfront("factory",x+1,y+2,true)
	_shopfront("warehouse",x+23,y+3,true)
	_shopfront("autoshop",x+2,y+24,false)
	for i in 3:
		_try("shipcontainer",x+23,y+21+5*i,0)
		_try("crate",x+31,y+21+5*i,0)
	_try("solar",x+34,y+28,0)
	var bank:=_try("batterybank",x+34,y+30,0)
	if bank: bank.st.health_cell=rng.randf_range(.32,.72); bank.st.kwh=rng.randf_range(2.,7.)
	cars.append(["van",x+21.,y+17.,PI*.5,.54])
