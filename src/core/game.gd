class_name Game extends Control
## Owns the running world and wires every module together. Other modules reach each other only through this object.
const Workshop=preload("res://src/sim/workshop.gd")
var workshop:Workshop
const Outbreak=preload("res://src/sim/outbreak.gd")
var outbreak:Outbreak
const DEF:={"spawn_site":0,"origin":1,"world":1,"grace":1,"age_days":0,"zpop":1.0,"zspeed":1.0,"zsense":1.0,"rush":4.0,"zmax":260,"loot":1.0,"season":0,"weather":1.0,"infect":1,"power":1.0,"water":1.0,"needs":1.0,"xp":1.0,"decay":1.0,"migrate":1.0,"respawn":.4,"permadeath":0,"kit":1,"seed":0,"day_len":25.0,"start":0,"npcs":64}
var cfg:=DEF.duplicate()
const Trails=preload("res://src/sim/trails.gd")
var trails:Trails
var preset:="classic"
var world_id:=Crypto.new().generate_random_bytes(12).hex_encode()
var start_bld:=-1
var legacy_file:=""
var legacy_stamp:=0
var g:Grid; var gen:WorldGen; var nav:Nav; var view:WorldView; var stage:Stage; var vis:Vision; var crowd:Crowd; var player:Player; var zeds:Zeds; var npcs:Npcs; var cars:Cars; var sim:WorldSim; var sfx:Sfx; var view_fx:Fx; var inter:Interact; var ui
var people:={"o":{},"t":{}}
var rng:=RandomNumberGenerator.new()
var time:=0.0; var real:=0.0; var speed:=1; var paused:=true
var inspection:=-1
var night:=0.0; var threat:=0.0; var threat_close:=0; var hurt_flash:=0.0; var zed_weather:=1.0; var see_far:=30.0; var indoors:=false; var in_bld:=-1; var safe_bld:=-1; var static_v:=0.0
var sound_heat:=PackedFloat32Array(); var rings:=[]
var ground:={}; var gnodes:={}; var marks:=[]; var foraged:={}; var home:WObj=null; var last_call:=-9999.0
var god:=false; var ui_dirty:=true; var build=null; var sleeping:=false; var sleep_obj=null; var slot:="save1"; var lit_cells:={}; var perf:={}
var _min:=0.0; var _slow:=0.0; var _lamp:=0.0; var _shake:=0.0; var over:=false; var fast_forward:=0.0; var _st:=0.0; var auto_t:=0.0
func _init()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter=Control.MOUSE_FILTER_IGNORE
	for r in DB.table("people"): people[r[0]][r[1]]=Array(r).slice(1)
	sound_heat.resize(Grid.N/256)
var net:Net=null; var guests:={}
func online()->bool: return net!=null and net.online()
func client()->bool: return net!=null and net.client()
func rate_min()->float: return 1440.0/(float(cfg.day_len)*60.0)*speed
# ---- lifecycle --------------------------------------------------------------------------------------------------
func _frame(gr:Grid)->void:
	g=gr; sound_heat.resize(Grid.N/256); outbreak=Outbreak.new(self); workshop=Workshop.new(self); stage=Stage.new(); stage.terrain=gr; add_child(stage); move_child(stage,0); nav=Nav.new(g); view=WorldView.new(); stage.vp.add_child(view); crowd=Crowd.new(); stage.vp.add_child(crowd); vis=Vision.new(g); stage.overlay.set_shader_parameter("ray_tex",vis.tex)
	view_fx=Fx.new(); view_fx.G=self; stage.vp.add_child(view_fx); player=Player.new(self); player.hum=Humanoid.new(); player.hum.track_local(); stage.vp.add_child(player.hum); zeds=Zeds.new(self); npcs=Npcs.new(self); cars=Cars.new(self); sim=WorldSim.new(self); inter=Interact.new(self); trails=Trails.new(self); view.power=sim.powered; sfx.G=self; sfx.attach(stage.vp)
	var f:=SpotLight3D.new(); f.spot_range=24; f.spot_angle=38; f.spot_attenuation=.55; f.spot_angle_attenuation=.7; f.light_energy=26; f.light_color=Color(1,.94,.8); f.shadow_enabled=true; f.light_specular=0; f.position=Vector3(0,2.1,.45); f.rotation=Vector3(-.36,PI,0); f.visible=false; player.hum.add_child(f); player.flashlight=f
	var o:=OmniLight3D.new(); o.omni_range=9; o.light_energy=3.2; o.light_color=Color(1,.84,.6); o.position=Vector3(0,1.3,.3); o.light_specular=0; o.visible=false; player.hum.add_child(o); player.lantern=o
	var ow:=OmniLight3D.new(); ow.omni_range=5.5; ow.light_energy=0.0; ow.light_color=Color(.75,.82,1); ow.position=Vector3(0,2.6,0); ow.light_specular=0; player.hum.add_child(ow); aura=ow
signal loading_step(value:int,label:String)
var load_task:=-1
func _background(job:Callable,source:RefCounted,low:int,high:int,label:String,heartbeat:=Callable())->void:
	load_task=WorkerThreadPool.add_task(job,true,"County "+label)
	var previous:=-1
	while not WorkerThreadPool.is_task_completed(load_task):
		var amount:int=source.progress
		if amount!=previous:
			previous=amount
			var section:=label
			if source is WorldGen and low==3: section="Terrain and rivers" if amount<43 else ("Roads and buildings" if amount<71 else "Forests and trails")
			loading_step.emit(low+int((high-low)*amount*.01),section)
		if heartbeat.is_valid(): heartbeat.call()
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(load_task); load_task=-1
func new_game(c:Dictionary,ch:Dictionary)->void:
	cfg=DEF.duplicate(); cfg.merge(c,true)
	cfg.world=clampi(int(cfg.world),0,5)
	if int(cfg.spawn_site) not in WorldGen.Atlas.sites_for(cfg.world): cfg.spawn_site=0
	cfg.age_days=clampi(int(cfg.age_days),0,365)
	if cfg.age_days>0: cfg.grace=0; time=cfg.age_days*1440.
	Grid.configure(Grid.CLASSIC if cfg.world==0 else (Grid.COUNTY if cfg.world==5 else Grid.LARGE))
	cfg.population_scale=[1.,2.25,1.9,2.8,1.72,8.65][cfg.world]
	if int(cfg.seed)==0: cfg.seed=randi()%99999+1
	cfg.rush=clampf(float(cfg.rush),0,100)
	rng.seed=int(cfg.seed); var fresh:=Grid.new(); gen=WorldGen.new(); gen.stream=cfg.world!=0
	await _background(gen.run.bind(fresh,int(cfg.seed),int(cfg.world),int(cfg.spawn_site)>0),gen,3,49,"Terrain and rivers")
	loading_step.emit(50,"Vehicles and supplies"); await get_tree().process_frame
	g=fresh
	var near:=Vector2.ZERO
	if gen.stream:
		if cfg.spawn_site>=5: near=WorldGen.Atlas.site_anchor(gen.world,cfg.spawn_site)
		else:
			var first:=_choose_house(int(ch.get("start",cfg.start)))
			initial_house=first.id; near=Vector2(first.x+first.w*.5,first.y+first.h*.5)
		await _background(gen.warm.bind(near),gen,50,60,"Starting area")
	_frame(fresh)
	if cfg.world in [4,5]:
		cfg.alpine=true
		g.make_ridge(gen.margin())
		gen.thin_summit()
	if cfg.spawn_site>=5: gen.clear_trailhead(int(cfg.spawn_site))
	view.paint=gen.lines; view.setup(g,gen.trees,gen.signs); sim.roll()
	for q in gen.cars: cars.add(q[0],q[1],q[2],q[3],q[4])
	if gen.stream:
		nav.begin_local()
		var local_cell:=Grid.ci(int(near.x),int(near.y))
		nav._span(local_cell,local_cell,2)
	else: await _background(nav.build,nav,54,84,"Walking routes")
	loading_step.emit(85,"Survivors and supplies"); await get_tree().process_frame
	for f in g.objs.values():
		if f.def=="coop": f.st.hens=rng.randi_range(2,4); f.st.health=70
		if f.has("lock"): f.st.locked=rng.randf()<.75
		if f.has("light") and not f.has("street") and rng.randf()<.35: f.st.on=true
	make_char(ch); var p:=player; _spawn_point(int(ch.get("start",cfg.start))); p.dress(); zeds.rng.seed=int(cfg.seed); outbreak.roll()
	cfg.initial_people=cfg.npcs
	if cfg.age_days>0:
		sim.over=minf(1.,cfg.age_days*.013*float(cfg.decay))
		cfg.npcs=npcs.population_goal()
		for house in g.blds.slice(1):
			if house.id!=safe_bld: house.looted=maxf(house.looted,rng.randf_range(.15,.70)*minf(1.,cfg.age_days/90.))
	npcs.populate(int(cfg.npcs))
	start_bld=safe_bld
	if int(cfg.kit)==1 and start_bld>0: _starter_cloth()
	loading_step.emit(91,"Local leads"); await get_tree().process_frame
	p.stats.born=time; trails.setup(); trails.scatter_roads(); sim.gc=sim.cloud; sim.snow=.62 if int(cfg.season)==3 else 0.0; sim.minute(); relight(); _begin()
## occupation, traits, clothes and starting kit
func make_char(ch:Dictionary)->void:
	var p:=player; p.occ=ch.occ; p.pname=ch.name; p.traits=ch.traits; p.hum.female=ch.fem; p.hum.head=ch.head; p.hum.skin=ch.skin; p.hum.hair=ch.hair
	for e in str(people.o[p.occ][3]).split(",",false): p.lv[e.get_slice(":",0)]+=int(e.get_slice(":",1))
	p.lv.fitness+=3; p.lv.strength+=3
	for t in p.traits: for e in str(people.t[t][3]).split(","):
		var k:=e.get_slice(":",0); var v:=float(e.get_slice(":",1))
		if p.lv.has(k): p.lv[k]=clampi(p.lv[k]+int(v),0,10)
		else: p.body.fx[k]=float(p.body.fx.get(k,0))+v
	if p.occ=="electrician": p.recipes.generator=true
	for e in str(people.o[p.occ][4]).split(",",false):
		var i:=Item.make(e.get_slice("*",0),maxi(1,int(e.get_slice("*",1)) if "*" in e else 1))
		if i.has("slot") and p.eq.get(i.g("slot"))==null: p.eq[i.g("slot")]=i
		else: p.inv.add(i)
	if ch.has("tint") and p.eq.get("top"): p.eq.top.tint=ch.tint
	if int(cfg.kit)==1:
		p.inv.add(Item.make("pebble",2))
		for i in ["beans","waterbottle","flashlight","schoolbag","canopener"]: var it:=Item.make(i); it.water=float(it.g("cap",0)) if it.cat()=="water" else 0.0; (p.equip(it) if i=="schoolbag" else p.inv.add(it))
	# Put real starting items on the belt. Never replace a returning player's bindings.
	var weapon:=p.find(func(i): return i.cat()=="melee")
	if weapon:
		p.hot[0]=weapon.id
		p.equip(weapon,"primary")
	for pair in [[1,"flashlight"],[2,"waterbottle"],[3,"beans"],[4,"bandage"]]:
		if p.find(func(i): return i.id==pair[1])!=null: p.hot[pair[0]]=pair[1]
var initial_house:=-1
func _choose_house(k:int)->Dictionary:
	var b:Dictionary; var pl:String={0:"h_",1:"h_",2:"apartment",3:"h_farm",4:"h_cabin",5:"factory",6:"warehouse",7:"autoshop"}[k]; var c:=[]
	for q in g.blds.slice(1): if q.plan.begins_with(pl) and (k!=0 or not q.plan in ["h_farm","h_cabin"]): c.append(q)
	if c.is_empty():
		for q in g.blds.slice(1):
			if q.plan.begins_with("h_"): c.append(q)
	var district:=clampi(int(cfg.origin),0,4)
	if gen.world==5 and district>0:
		var local:=c.filter(func(t): return gen.local_world(t.x,t.y)==district)
		if not local.is_empty(): c=local
	if k==0 and gen.world!=0 and (gen.world!=5 or district>0):
		var cell:Vector2i=WorldGen.Atlas.HOME[gen.world]
		if gen.world==5: cell=WorldGen.Atlas.HOME[district]+WorldGen.Atlas.offset(WorldGen.Atlas.BLOCKS.find(district))
		var origin:=WorldGen.Atlas.centre(cell.x,cell.y)+Vector2(gen.margin())
		c.sort_custom(func(a,b2): return origin.distance_squared_to(Vector2(a.x,a.y))<origin.distance_squared_to(Vector2(b2.x,b2.y)))
		c=c.slice(0,mini(c.size(),9))
	var site:=int(cfg.get("spawn_site",0))
	if site>0:
		var anchor:=WorldGen.Atlas.site_anchor(gen.world,site)
		var nearest:=INF
		for house in g.blds.slice(1):
			if house.plan!=WorldGen.Atlas.SITES[site][1]: continue
			var dist:=anchor.distance_squared_to(Vector2(house.x,house.y))
			if dist<nearest: nearest=dist; b=house
	if b.is_empty(): b=c[rng.randi()%c.size()]
	return b
func _spawn_point(k:int)->void:
	if int(cfg.spawn_site)>=5:
		var wild:=WorldGen.Atlas.site_anchor(gen.world,int(cfg.spawn_site))
		var best_tile:=-1
		var weight:=INF
		for y in range(int(wild.y)-10,int(wild.y)+11):
			for x in range(int(wild.x)-10,int(wild.x)+11):
				var tile:=Grid.ci(x,y)
				if g.bld[tile]>0 or g.terr[tile]>3 or g.at.has(tile) or not nav.star.has_point(tile): continue
				if nav.star.get_point_connections(tile).size()<3: continue
				var distance:=wild.distance_squared_to(Vector2(x,y))
				if distance<weight: weight=distance; best_tile=tile
		if best_tile>=0:
			var here:=Grid.cell_of(best_tile)
			player.x=here.x+.5; player.z=here.y+.5; safe_bld=-1
			player.known.wild_start=Vector2(player.x,player.z)
			return
	var site:=int(cfg.spawn_site)
	var b:Dictionary=g.blds[initial_house] if initial_house>0 else _choose_house(k)
	initial_house=-1
	safe_bld=b.id
	# Prefer an open space near the middle of the living room. The old scan
	# selected its final tile, typically a corner behind a wardrobe.
	var best:=-INF
	for rn in b.rooms:
		var room:Dictionary=g.rooms[rn]
		if room.l!=0: continue
		for i in room.cells:
			if not nav.star.has_point(i) or g.stair[i]>0: continue
			var cell:=Grid.cell_of(i)
			var score:=6.0 if room.t in ["living","living_apt"] else (3.0 if room.t=="hall" else .0)
			for d in 4:
				if g.can_step(cell.x,cell.y,0,d): score+=2.0
			var delta:=Vector2(cell.x+.5-b.x-b.w*.5,cell.y+.5-b.y-b.h*.5)
			score-=.20*delta.length()
			if score>best:
				best=score; player.x=cell.x+.5; player.z=cell.y+.5
	if k==4 and site==0:
		var f:=arrival(Vector2(b.x+4,b.y+9),Vector2(player.x,player.z)); player.x=f.x; player.z=f.y; safe_bld=-1
	elif b.has("door"):
		player.yaw=atan2(b.door.x+.5-player.x,b.door.y+.5-player.z)
	for e in g.edges:
		var edge_cell:int=e>>1
		if g.bld[edge_cell%Grid.N]==b.id or g.bld[(edge_cell-(1 if e&1 else Grid.W))%Grid.N]==b.id: g.edges[e].lock=false
func approach(o:WObj,from:=-1)->int:
	for cell in o.cells():
		var pos:=Grid.cell_of(cell)
		for dy in range(-1,2):
			for dx in range(-1,2):
				var a:=pos.x+dx; var b:=pos.y+dy
				if not Grid.inside(a,b): continue
				var idx:=Grid.ci(a,b,pos.z)
				if not nav.star.has_point(idx) or not g.reach(a+.5,b+.5,pos.x+.5,pos.y+.5,pos.z): continue
				if from<0 or idx==from or not nav.star.get_id_path(from,idx).is_empty(): return idx
	return -1
func _starter_cloth()->void:
	# Pick a fixture the survivor can approach from this exact starting tile.
	var candidates:=[]
	for o in g.objs.values():
		if o.l!=0 or not o.has("cont") or o.st.get("locked",false) or g.bld[Grid.ci(o.x,o.y)]!=start_bld: continue
		var kind:String=o.d().cont_type
		if not kind in ["sofa","dresser","wardrobe","bathcab","laundry","bed","undersink","table","box"]: continue
		var d:=Vector2(player.x-o.x-.5,player.z-o.y-.5).length()
		candidates.append([d,o])
	candidates.sort_custom(func(a,b): return a[0]<b[0])
	for opt in candidates:
		var where:WObj=opt[1]
		if approach(where,Grid.ci(int(player.x),int(player.z),0))<0: continue
		var box:=box_of(where)
		if not box.items.any(func(i): return i.id in ["towel","shirt","tshirt","jeans","trousers","shorts"]):
			var it:=Item.make("towel")
			if not box.fits(it): continue
			box.add(it)
		player.known.linen=where.id
		return
	drop(Item.make("towel"),int(player.x),int(player.z),0)
func _begin()->void:
	view_fx.G=self; paused=false; over=false; player.y=g.ground_y(player.x,player.z,player.l); stage.target=Vector3(player.x,player.y,player.z); trails.bind_player(); set_process(true)
	for q in 60: view.update(stage.target,-1,0,4); if view.chunks.size()>=81: break
## background jobs hold references into the grid: always let them finish before anything is freed
func _join()->void:
	if detail_task>=0: WorkerThreadPool.wait_for_task_completion(detail_task); detail_task=-1
	detail_worker=null; prepared.clear()
	if load_task>=0: WorkerThreadPool.wait_for_task_completion(load_task); load_task=-1
	if nav and nav.ff_task>=0: WorkerThreadPool.wait_for_task_completion(nav.ff_task); nav.ff_task=-1
	if vis and vis.task>=0: WorkerThreadPool.wait_for_task_completion(vis.task); vis.task=-1
	if view and is_instance_valid(view):
		for j in view.jobs.values(): WorkerThreadPool.wait_for_task_completion(j.id)
		view.jobs.clear()
var closed:=false
func _exit_tree()->void: _release()
func _release()->void:
	if closed: return
	if stage and stage.immersive: Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	closed=true; set_process(false); _join()
	if player: player.cancel()
	if vis: vis.close()
	if sim: sim.close()
	if npcs:
		for n in npcs.L: n.then=Callable()
	if cars:
		for c in cars.L: c.tow=null; c.towed=null
	if zeds:
		for a in zeds.L: a.tgt=null
	if is_instance_valid(view): view.power=Callable()
func close()->void:
	_release()
	if stage: stage.queue_free()
	stage=null; player=null; sfx.G=null; sfx.ear=null; sfx.pool.clear(); sfx.loops.clear()
	for b in sfx.beds: sfx.beds[b][0].stop(); sfx.beds[b][1]=0.0
# ---- frame --------------------------------------------------------------------------------------------------------
var walk_forward:=Vector2.ZERO
var steering_pointer:=Vector2.INF
func controls()->Dictionary:
	if ui and ui.typing(): return {"move":Vector2.ZERO,"aim":false,"run":false,"sprint":false,"thr":0.0,"steer":0.0,"brake":false}
	var v:=Input.get_vector("left","right","up","down")
	var face:=Vector2.INF
	var guided:=not stage.immersive and player.car==null
	var forward:=Vector2(-sin(stage.yaw),-cos(stage.yaw))
	if guided:
		if ui: face=ui.facing_input()
		# Never use the turning body as the basis for the next frame's turn.
		if ui and ui.aiming and Vector2(player.aim_at.x-player.x,player.aim_at.z-player.z).length_squared()>.01:
			walk_forward=Vector2(player.aim_at.x-player.x,player.aim_at.z-player.z).normalized()
		elif face.is_finite() and not face.is_zero_approx(): walk_forward=face.normalized()
		elif walk_forward.is_zero_approx(): walk_forward=forward
		forward=walk_forward
		# Let the last steering input own the heading until the cursor actually moves.
		if ui and v!=Vector2.ZERO: steering_pointer=ui.pointer
		elif ui and steering_pointer.is_finite():
			if ui.pointer.distance_squared_to(steering_pointer)>36. or ui.aiming: steering_pointer=Vector2.INF
			else: face=Vector2.ZERO
	else:
		walk_forward=Vector2.ZERO; steering_pointer=Vector2.INF
	var right:=Vector2(-forward.y,forward.x)
	var travel:=right*v.x-forward*v.y
	return {"move":travel,"face":face,"guided":guided,"forward":forward,"back":guided and v.y>.01,"aim":ui.aiming if ui else false,"run":Input.is_action_pressed("run"),"sprint":Input.is_action_pressed("run"),"thr":Input.get_axis("down","up"),"steer":Input.get_axis("right","left"),"brake":Input.is_action_pressed("shove")}
func _process(dt:float)->void:
	if player==null: return
	real+=dt; dt=minf(dt,.05)
	if online(): paused=false; speed=1
	if not paused:
		var c:=controls(); var n:=mini(speed,4) if speed>1 else 1
		if sleeping:
			n=1
			if not online() or (not client() and net.all_asleep()): _sleep_tick(dt)
			else: _rouse()
		for q in n: _step(dt,c)
	if not gen.pending.is_empty(): stream_nearby()
	var tp:=Time.get_ticks_usec(); _present(dt); perf.present=Time.get_ticks_usec()-tp
var detail_worker:WorldGen
var detail_task:=-1
var prepared:=[]
func stream_nearby(all:=false)->void:
	if gen.pending.is_empty(): return
	if not detail_worker: detail_worker=gen.worker_copy()
	var pos:=Vector2(player.x,player.z)
	gen.prioritize(pos)
	var deadline:=Time.get_ticks_usec()+2200
	gen.reserved.clear()
	gen.reserved[Grid.ci(int(pos.x),int(pos.y),player.l)]=true
	for n in npcs.L: gen.reserved[Grid.ci(int(n.x),int(n.z),n.l)]=true
	for z in zeds.L: gen.reserved[Grid.ci(int(z.x),int(z.z),z.l)]=true
	for cell in ground: gen.reserved[cell]=true
	while not gen.pending.is_empty():
		if prepared.is_empty():
			if detail_task>=0:
				if not all and not WorkerThreadPool.is_task_completed(detail_task): return
				WorkerThreadPool.wait_for_task_completion(detail_task); detail_task=-1
				prepared=detail_worker.completed_regions.duplicate()
			else:
				var batch:=[]
				while batch.size()<12 and not gen.order.is_empty():
					var tile:Vector2i=gen.order.pop_back()
					if gen.pending.has(tile): batch.append(tile)
				if batch.is_empty(): return
				detail_task=WorkerThreadPool.add_task(detail_worker.prepare_batch.bind(batch),false,"Nearby terrain")
				if not all: return
				continue
		var work:Array=prepared.pop_front()
		var region:Vector2i=work[0]
		gen.pending.erase(region)
		var first:=g.next_obj; var old_size:=gen.trees.size()
		for o:WObj in work[1]:
			var blocked:=false
			for cell in o.cells():
				if g.at.has(cell) or g.solid[cell] or gen.reserved.has(cell): blocked=true; break
			if blocked: continue
			o.id=g.next_obj; g.next_obj+=1; g.put(o)
		for tree in work[2]:
			var cell:=Grid.ci(int(tree[1]),int(tree[2]))
			if g.at.has(cell) or g.bld[cell] or g.solid[cell] or gen.reserved.has(cell) or g.fl[cell]: continue
			if tree[0]!=3: g.solid[cell]=1
			gen.trees.append(tree)
		var roll:=RandomNumberGenerator.new(); roll.seed=hash([cfg.seed,region,"fixtures"])
		for id in range(first,g.next_obj):
			var o:WObj=g.objs.get(id)
			if not o: continue
			if o.has("lock"): o.st.locked=roll.randf()<.75
			if o.has("light") and not o.has("street") and roll.randf()<.35: o.st.on=true
			sim.track(o)
		for i in range(old_size,gen.trees.size()):
			var tree:Array=gen.trees[i]; var x:=int(tree[1]); var z:=int(tree[2])
			var cell:=Grid.ci(x,z); var key:=Grid.ck(x>>4,z>>4)
			if tree[0]!=3:
				g.trunks[cell]=tree
				if nav.ready_cells.has(region): g.nav_dirty.append(cell)
			if not view.tree_by.has(key): view.tree_by[key]=[]
			view.tree_by[key].append(tree)
			if view.chunks.has(key): view._unload(key)
		if not all and not gen.pending.is_empty() and Time.get_ticks_usec()>=deadline: break
	if gen.pending.is_empty(): detail_worker=null; gen.order.clear()
	if all: nav.flush()
func _step(dt:float,c:Dictionary)->void:
	var t0:=Time.get_ticks_usec(); var p:=player; nav.budget=5; nav.flush(); player.tick(dt,c); var t1:=Time.get_ticks_usec(); zeds.tick(dt) if not client() else net.ztick(dt); var t2:=Time.get_ticks_usec(); npcs.tick(dt) if not client() else net.ntick(dt); cars.tick(dt,c); var t3:=Time.get_ticks_usec()
	_slow-=dt
	if zeds.pursuers>0 and _slow<=0 and not client(): _slow=.25; nav.field_update(int(p.x),int(p.z),p.l)
	_mood(dt); trails.tick(); _min+=dt*rate_min()/maxi(1,mini(speed,4))
	if sleeping and (not online() or net.all_asleep()): _min=0
	if client(): # the host owns the clock; catch up with it, quickly if everyone slept
		_min=0
		for q in 12: if time<net.htime and player!=null: tick_minute()
	while _min>=1.0: _min-=1.0; tick_minute()
	perf={"player":t1-t0,"zeds":t2-t1,"actors":t3-t2,"sim":Time.get_ticks_usec()-t3}
func tick_minute(testing:=false)->void:
	time+=1; outbreak.update(); var p:=player
	if client():
		if sleeping and o_q(): p.body.fatigue-=.03
	else:
		sim.minute()
		if int(time)%60==0: npcs.hourly()
		if int(time)%5==0: zeds.stream(net.points() if online() else [Vector2(p.x,p.z)])
	var ox:=int(p.x); var oz:=int(p.z); var env:=sim.indoor_temp(ox,oz,p.l) if indoors else sim.temp-(sim.gw*3.0)+sim.heat_at(p.x,p.z,p.l)
	if p.car: env=lerpf(sim.temp,20,.7 if p.car.eng else .3)
	p.body.tick(1.0,env,p.insulation(),p.exert,sim.wetting() if not indoors and p.car==null else 0.0,p.rainproof(),float(cfg.needs),indoors,npcs.members().any(func(n): return Vector2(n.x-p.x,n.z-p.z).length()<14))
	trails.tick()
	if p.body.hp<=0 and not over: die()
	if int(time)%30==0 and sim.day()>1:
		for e in [[3,"Three days alive"],[7,"One week alive"],[14,"Two weeks alive"],[30,"A month alive"]]: if sim.day()-p.stats.born/1440.0>=e[0]: achieve(e[1])
	if testing: return
	auto_t+=1; if auto_t>720 and not sleeping: auto_t=0; save_game("autosave")
func _mood(dt:float)->void:
	var p:=player; var n:=0; var cl:=0
	for a in zeds.L:
		if a.fade<.5:
			var d:=absf(a.x-p.x)+absf(a.z-p.z)
			if d<16: n+=1; if d<3: cl+=1
	threat=n; threat_close=cl; var goal:=clampf((n*4.5+cl*16)*(1.0+p.body.f("panic"))*(1.0-minf(.6,zeds.kills*.004)),0,100)
	p.body.panic=move_toward(p.body.panic,goal if p.body.calm<20 else goal*.4,dt*(16 if goal>p.body.panic else 5)); if n>2: p.body.stress=minf(100,p.body.stress+dt*.12*n*.3); p.body.bored=maxf(0,p.body.bored-dt*2)
func _steady()->void:
	var p:=player; stage.hero=Vector2(.6,1.1) if p.car==null else Vector2(2.6,2.0)
	if p.car==null: p.hum.position=Vector3(p.x,p.y+p.lift,p.z)+stage.body
	else: p.car.vis.position=Vector3(p.car.x,p.car.vis.position.y,p.car.z)+Vector3(stage.body.x,0,stage.body.z)
## Only a transparent aperture in the tile being touched permits deliberate peeking.
## The real indoor state and every interaction continue to use the player's feet.
func aperture()->int:
	var p:=player
	if p.l!=0 or p.car or p.dead or sleeping or g.bld[Grid.ci(int(p.x),int(p.z))]!=0: return -1
	var chosen:=-1; var score:=-.02
	for dir in 4:
		var k:=Grid.edge_key(int(p.x),int(p.z),p.l,dir)
		if g.opaque(k) or not g.kind(k) in [Grid.WINDOW,Grid.DOOR,Grid.GARAGE,Grid.ARCH]: continue
		var j:=Grid.ci(int(p.x)+Grid.DX[dir],int(p.z)+Grid.DY[dir],p.l)
		if g.bld[j]==0 or g.room[j]==0: continue
		var value:float=sin(p.yaw)*Grid.DX[dir]+cos(p.yaw)*Grid.DY[dir]
		if value>score: score=value; chosen=j
	return chosen
func _present(dt:float)->void:
	var p:=player; p.hum.position=Vector3(p.x,p.y+p.lift,p.z); p.hum.rotation.y=p.yaw; var ci:=Grid.ci(clampi(int(p.x),0,Grid.W-1),clampi(int(p.z),0,Grid.W-1),p.l); indoors=g.roofed[ci]==1 and p.car==null; var b:=g.bld[ci%Grid.N]; in_bld=b if b>0 and (indoors or p.l>0) else -1
	night=stage.light(sim.hour(),sim.gc,sim.yday()/WorldSim.YEAR); view.night=night; aura.light_energy=night*.65+(.56*(1.0-night) if indoors else .0)
	if view_fx.bolt>0: stage.env.ambient_light_energy+=view_fx.bolt*1.6
	view.camera_yaw=stage.yaw
	view.perspective=stage.immersive!=0
	var looking:bool=not stage.immersive and Input.is_action_pressed("peek") and ui!=null and not ui.typing() and not paused and not p.busy()
	inspection=aperture() if looking else -1
	var visual_bld:=g.bld[inspection] if inspection>=0 else in_bld
	view.peek(inspection,Vector3(p.x,p.y,p.z))
	view.update(Vector3(p.x,p.y,p.z),visual_bld,p.l); view.display_items(self); _ground_visibility(); vis.update(Vector3(p.x,p.y,p.z),p.l,65.0 if stage.immersive else 46.0)
	if stage.immersive: stage.perspective(self,dt)
	else: stage.follow(Vector3(p.x,p.y,p.z),dt,Vector3(p.aim_at.x-p.x,0,p.aim_at.z-p.z)*.14 if p.aim else Vector3.ZERO)
	_steady()
	_lamp-=dt; if _lamp<=0: _lamp=.7; _lit()
	var li:Item=p.eq.get("light"); var torch:=li!=null and li.on and li.charge>0; see_far=lerpf(59.0 if stage.immersive else 40.0,10.0 if not torch else 21.0,clampf(night*1.15,0,1))*(1.0-sim.gf*.62)*(1.0-sim.gr*.18)*(1.0+p.body.f("sight")); if p.car and p.car.lamp: see_far=maxf(see_far,26)
	zed_weather=1.0-sim.snow*.22; zeds.draw(crowd,dt); view_fx.tick(dt); sfx.tick(dt)
	var sea:=sim.yday()/WorldSim.YEAR; var au:=clampf(1.0-absf(sea-.66)*7.0,0,1); var sc:=Color(.60,.66,.38).lerp(Color(.56,.58,.36),clampf(1.0-absf(sea-.4)*5,0,1)).lerp(Color(.78,.52,.26),au); if sea>.75 or sea<.03: sc=Color(.62,.54,.36)
	var leaf:=1.0; if sea>.66: leaf=clampf(1.0-(sea-.66)*10.0,.0,1.0)
	elif sea<.12: leaf=clampf(sea*9.0,0,1)
	RenderingServer.global_shader_parameter_set("g_env",Vector4(sim.snow,sim.wet,clampf(sim.over+.05,0,1),fmod(real,900.0))); RenderingServer.global_shader_parameter_set("g_season",Vector4(sc.r,sc.g,sc.b,leaf)); RenderingServer.global_shader_parameter_set("g_player",Vector4(p.x,p.y,p.z,0.0 if p.car==null else 1.0)); RenderingServer.global_shader_parameter_set("g_cut",Vector4(-1 if stage.immersive else visual_bld,p.l,1 if visual_bld>0 and g.blds[visual_bld].plan=="custom" else 0,2 if stage.immersive else (1 if inspection>=0 else 0)))
	var o:=stage.overlay; o.set_shader_parameter("facing",Vector2(sin(p.yaw),cos(p.yaw))); o.set_shader_parameter("cone",0.0); o.set_shader_parameter("dark",lerpf(.30,.63,night)); o.set_shader_parameter("fogd",sim.gf*.075+sim.gr*.006); var fc:=Color(.52,.54,.56)*lerpf(1.0,.10,night); o.set_shader_parameter("fogc",Vector3(fc.r,fc.g,fc.b))
	hurt_flash=maxf(0,hurt_flash-dt*1.4); _shake=maxf(0,_shake-dt*.7); var ps:=stage.post; ps.set_shader_parameter("hurt",clampf(hurt_flash+(100-p.body.hp)*.0045,0,1)); ps.set_shader_parameter("desat",clampf((100-p.body.hp)*.004+p.body.sick*.002,0,.6)); ps.set_shader_parameter("vig",0.0); ps.set_shader_parameter("grain",.009); stage.kick=Vector2(sin(real*62.0),sin(real*53.0))*_shake*.16
	static_v=0.0
func _lit()->void:
	lit_cells.clear()
	for e in view.lamps: if e[0].visible and view.nodes.has(e[1].id): var q:Vector3=e[0].global_position; var r:float=e[0].omni_range*.75; for a in range(int((q.x-r)/4),int((q.x+r)/4)+1): for b in range(int((q.z-r)/4),int((q.z+r)/4)+1): lit_cells[Vector2i(a,b)]=true
func can_see(x:float,z:float,l:int,lim:float)->bool:
	var p:=player; var dx:=x-p.x; var dz:=z-p.z; var d:=sqrt(dx*dx+dz*dz)
	if l!=p.l or god_eye: return god_eye
	if d>lim and not (d<36 and night>.4 and lit_cells.has(Vector2i(int(x/4),int(z/4)))): return false
	if d>3.0 and p.car==null and (dx*sin(p.yaw)+dz*cos(p.yaw))/d<-.22: return false
	# A nearby sound can alert us, but a body must actually be on our side of a wall.
	return g.los(p.x,p.z,x,z,l)
var god_eye:=false
var aura:OmniLight3D
func lit()->bool: return night<.55 or (indoors and lit_cells.has(Vector2i(int(player.x/4),int(player.z/4)))) or lit_cells.has(Vector2i(int(player.x/4),int(player.z/4))) or (player.eq.get("light")!=null and player.eq.light.on)
func sight_to_player()->float:
	var p:=player; var s:=lerpf(21.0,7.0,night)
	if night>.4 and lit(): s=maxf(s,16)
	if indoors and night<.4: s=15.0
	s*=(1.0-sim.gf*.55)*(1.0-sim.gr*.2)*((.55-p.level("stealth")*.02) if p.crouch else 1.0)
	if p.car: s=30.0
	return s
# ---- sound, feedback -------------------------------------------------------------------------------------------------
func noise(x:float,z:float,l:int,r:float,kind:="",hearz:=true)->void:
	if hearz and r>.8: zeds.hear(x,z,l,r)
	var i:=zeds.region(x,z)
	if r>12: sound_heat[i]=minf(60,sound_heat[i]+r*.06)
	if r>30:
		for d in 4:
			var col:int=i%zeds.RW+Grid.DX[d]; var row:int=i/zeds.RW+Grid.DY[d]
			if col>=0 and row>=0 and col<zeds.RW and row<zeds.RW:
				var j:=row*zeds.RW+col; sound_heat[j]=minf(60,sound_heat[j]+r*.03)
	rings.append([x,z,r,real,kind]); if rings.size()>40: rings.pop_front()
func say(t:String,kind:="")->void: if ui: ui.message(t,kind)
func bubble(n,t:String)->void:
	if online() and not client(): net.all(["bub",n.id,t])
	if ui: ui.bubble(n,t)
func shake(v:float)->void: _shake=minf(.5,_shake+v*shake_k)
var shake_k:=0.0
func thunder(d:float)->void: view_fx.bolt=1.0-d*.6; get_tree().create_timer(.4+d*4.0).timeout.connect(func(): if player: sfx.far("thunder",player.x+20,player.z)); noise(player.x+randf_range(-80,80),player.z+randf_range(-80,80),0,20,"thunder")
func compass(x:float,z:float)->String: return tr(["east","south-east","south","south-west","west","north-west","north","north-east"][posmod(int(roundf(atan2(z-player.z,x-player.x)/(PI/4))),8)])
func distant(t:String,x:float,z:float)->void: say(tr(t)%compass(x,z),"warn")
func hears_radio()->bool:
	var i:Item=player.eq.get("light"); if i and i.has("radio") and i.on and i.charge>0: return true
	for t in ["tv","radiobase"]: for o in sim.all(t): if o.st.get("on",false) and absf(o.x-player.x)<9 and absf(o.y-player.z)<9 and sim.powered(o): return true
	return false
func radio(t:String,a:="")->void:
	if online() and not client() and not net.quiet: net.all(["radio",t,a])
	var s:=tr(t); if a!="": s=s%tr(a)
	sim.note("radio: "+s); if hears_radio(): static_v=1.0; sfx.ui("beep"); say(tr("[Radio] ")+s,"radio")
func achieve(n:String)->void:
	if player.ach.has(n): return
	player.ach[n]=time; say(tr("Milestone: %s")%tr(n),"good"); sfx.ui("page")
# ---- containers, ground, stock ------------------------------------------------------------------------------------------
func box_of(o:WObj)->ItemBox:
	if o.cont==null:
		var d:=o.d(); var b:=ItemBox.new(d.get("cont_type",""),float(d.get("cap",10))); b.cold=int(d.get("cold",0)); b.holder=o; b.name=d.name; o.cont=b
		if o.st.get("own",false): return b
		var bl:=g.bld[Grid.ci(o.x,o.y)]; var B:Dictionary=g.blds[bl] if bl>0 else {"looted":0.0}; var r:RandomNumberGenerator=RandomNumberGenerator.new(); r.seed=hash([int(cfg.seed),o.id]); Loot.fill(b,b.type,g.rooms[g.room[Grid.ci(o.x,o.y,o.l)]].get("t",""),r,float(cfg.loot)*(1.0-B.looted),sim.day(),minf(sim.day(),sim.power_day),gen.local_world(o.x,o.y))
	return o.cont
func open_box(o:WObj)->void:
	if o.has("field") and not o.st.locked: trails.receive(o); return
	if not player.can_touch(o) or o.st.get("locked",false): return
	player.start(tr("Searching"),.58,func():
		if player.can_touch(o) and not o.st.get("locked",false):
			ui.open_box(box_of(o),tr(o.title()),o)
	,{"at":o.pos(),"snd":"rummage","noise":3.5})
func open_corpse(c:Dictionary)->void:
	if not player.reaches(c.x,c.z,c.l,1.8): return
	if not c.open: c.open=true; Loot.fill(c.box,"corpse","",rng,float(cfg.loot),0,0); for i in [["tshirt","shirt","hoodie","workvest"],["jeans","trousers","shorts"],["shoes","boots"]]: if randf()<.4: var it:=Item.make(i.pick_random()); it.cond=randf_range(.1,.6); it.blood=1.0; c.box.add(it)
	player.start(tr("Searching"),1.6,func(): ui.open_box(c.box,tr(c.box.name)),{"snd":"cloth","noise":3})
func near_boxes(x:int,y:int,l:int,r:float)->Array:
	var o:=[]; var k:=int(ceilf(r))
	for b in range(y-k,y+k+1): for a in range(x-k,x+k+1): if Grid.inside(a,b): for q in g.at.get(Grid.ci(a,b,l),[]): if q.x==a and q.y==b and q.has("cont") and not q.st.get("locked",false) and Vector2(a-x,b-y).length()<=r: o.append(box_of(q))
	return o
func drop(i:Item,x:int,y:int,l:int)->void:
	var c:=nav.near_free(x,y,l,3); if c<0: c=Grid.ci(x,y,l)
	if not ground.has(c): ground[c]=ItemBox.new("ground",500); ground[c].name="Ground"
	ground[c].add(i); ground_changed(c); ui_dirty=true
func ground_changed(c:int)->void:
	if gnodes.has(c): gnodes[c].queue_free(); gnodes.erase(c)
	if not ground.has(c): return
	if ground[c].items.is_empty(): ground.erase(c); return
	var v:=Grid.cell_of(c); var n:=Node3D.new(); stage.vp.add_child(n); n.position=Vector3(v.x+.5,g.ground_y(v.x+.5,v.y+.5,v.z)+.04,v.y+.5); gnodes[c]=n; var q:=0
	for i in ground[c].items.slice(0,7):
		var m:=MeshInstance3D.new(); m.mesh=Lib.mesh(i.d().model); var a:=Lib.aabb(i.d().model).size; m.scale=Vector3.ONE*float(i.g("fit",.28))/maxf(a.x,maxf(a.y,a.z)); m.position=Vector3([0,.27,-.27,.2,-.22,.0,.3][q],0,[0,.2,-.2,-.28,.26,.33,.02][q]); m.rotation.y=q*1.3+c%7
		if i.colour().a>0: Lib.par(m,"tint",Color(i.colour(),.8))
		n.add_child(m); q+=1
func _ground_visibility()->void:
	for cell in gnodes:
		var c:=Grid.cell_of(cell)
		var show:=c.z==player.l and absf(c.x-player.x)<45 and absf(c.y-player.z)<45
		if show and g.bld[cell%Grid.N]!=0:
			show=view.in_bld==g.bld[cell%Grid.N] and view.section[(cell%Grid.N)*4]>0
		gnodes[cell].visible=show
func box_with(i:Item)->ItemBox:
	for b in player.carried(): if i in b.items: return b
	return ui.loot_box if ui.loot_box and i in ui.loot_box.items else null
func storage()->Array:
	if home==null: return []
	var o:=[]
	for q in g.objs.values(): if q.has("cont") and not q.st.get("locked",false) and not q.has("field") and q.st.get("own",false) and absf(q.x-home.x)<24 and absf(q.y-home.y)<24: o.append(q)
	if o.is_empty(): for q in g.objs.values(): if q.has("cont") and not q.st.get("locked",false) and not q.has("field") and absf(q.x-home.x)<13 and absf(q.y-home.y)<13 and not q.has("out"): o.append(q)
	return o
func stock(cat:String)->Variant:
	for o in storage(): for i in box_of(o).items: if i.cat()==cat: return [box_of(o),i]
	return null
func stock_id(id:String)->Variant:
	for o in storage(): for i in box_of(o).items: if i.id==id: return [box_of(o),i]
	return null
func take_stock(id:String,n:int)->void:
	var e:Variant=stock_id(id)
	if e: _take_n(e[0],e[1],mini(n,e[1].n))
func free_near(x:float,z:float)->Vector2:
	var i:=nav.near_free(clampi(int(x),2,Grid.W-3),clampi(int(z),2,Grid.W-3),0,9)
	if i<0: return Vector2.ZERO
	var c:=Grid.cell_of(i); return Vector2(c.x+.5,c.y+.5)
func arrival(preferred:Vector2,previous:Vector2)->Vector2:
	nav.flush()
	var candidates:=[preferred,previous]
	if start_bld>0 and start_bld<g.blds.size():
		var b:Dictionary=g.blds[start_bld]
		candidates.append(Vector2(b.x+b.w*.5,b.y+b.h*.5))
	for point in candidates:
		if not point.is_finite(): continue
		var f:=free_near(point.x,point.y)
		if f!=Vector2.ZERO and nav.star.get_point_connections(Grid.ci(int(f.x),int(f.y))).size()>0: return f
	# A host may be in a boat-sized pocket of water or a newly sealed room.
	for id in nav.star.get_point_ids():
		if id>=Grid.N or nav.star.get_point_connections(id).size()<2: continue
		var c:=Grid.cell_of(id)
		return Vector2(c.x+.5,c.y+.5)
	return previous
func drop_body(x:float,z:float)->void:
	var b:=ItemBox.new("corpse",60); b.name="Survivor"; for i in ["ammo9","bandage","beans","huntingknife"]: if randf()<.6: b.add(Item.make(i,5))
	zeds.corpses.append({"x":x,"z":z,"l":0,"yaw":randf()*6,"kind":randi()%11,"sd":randi()%900,"t":0.0,"box":b,"day":time,"blood":.7,"open":true}); view_fx.stain(x,0,z,.3)
# ---- water -----------------------------------------------------------------------------------------------------------------
func water_source(o:WObj)->WObj:
	if o.has("well") or o.has("collect"): return o
	if o.has("filter") or o.st.get("own",false) or not sim.water_on():
		var radius:=7 if o.has("filter") else 8
		for q in sim.all("collect"):
			if absf(q.x-o.x)<radius and absf(q.y-o.y)<radius and float(q.st.get("water",0))>.001: return q
	return o
func unlimited(o:WObj)->bool:
	return o.has("well") or (sim.water_on() and not o.has("collect") and not o.st.get("own",false))
func water_in(o:WObj)->float:
	var source:=water_source(o)
	return 99. if unlimited(source) else float(source.st.get("water",source.g("tank",.0)))
func taint_in(o:WObj)->float:
	if o.has("filter"): return .0
	if o.has("well"): return .1
	if water_source(o).has("collect"): return .3
	if unlimited(o): return .0
	return .5 if o.has("dirty") else .1
func draw_water(o:WObj,n:float)->float:
	var source:=water_source(o); var h:=water_in(source); var t:=minf(maxf(0.,n),h)
	if not unlimited(source): source.st.water=h-t
	return t
func drink(n:float,taint:float)->void:
	var b:=player.body; b.thirst=maxf(0,b.thirst-n*95.0)
	if taint>.25 and randf()<taint*.75*(1.0-b.f("belly")): b.sick=minf(100,b.sick+randf_range(18,40)); say(tr("The water tastes foul."),"warn")
func fill_all(o:WObj)->void:
	var t:=taint_in(o); for b in player.carried(): for i in b.items: if i.cat()=="water": var w:=draw_water(o,float(i.g("cap"))-i.water); if w>0: i.taint=(i.taint*i.water+t*w)/(i.water+w); i.water+=w
func fill_from(t:float)->void: for b in player.carried(): for i in b.items: if i.cat()=="water" and i.water<float(i.g("cap"))-.01: i.taint=maxf(i.taint,t); i.water=float(i.g("cap"))
func water_near()->Array:
	for y in range(-3,4): for x in range(-3,4): var i:=Grid.ci(clampi(int(player.x)+x,0,Grid.W-1),clampi(int(player.z)+y,0,Grid.W-1)); if g.terr[i]==30 and player.l==0 and g.fl[i]==0 and player.reaches(i%Grid.W+.5,int(i/Grid.W)+.5,0,3.0): return [99.0,.6]
	for y in range(-1,2): for x in range(-1,2): for o in g.objs_at(clampi(int(player.x)+x,0,Grid.W-1),clampi(int(player.z)+y,0,Grid.W-1),player.l): if (o.has("water") or o.has("well")) and player.can_touch(o) and water_in(o)>5: return [water_in(o),taint_in(o)]
	return []
func wash_clothes()->void: for s in player.eq: if player.eq[s]: player.eq[s].blood=0
func around(r:int)->Array:
	var out:=[]
	for y in range(-r,r+1): for x in range(-r,r+1): out.append_array(g.objs_at(clampi(int(player.x)+x,0,Grid.W-1),clampi(int(player.z)+y,0,Grid.W-1),player.l))
	return out.filter(func(o): return player.can_touch(o,r+.65))
func near_stove()->bool:
	for o in around(2):
		if not o.has("stove"): continue
		if o.has("fire"):
			if o.st.get("lit",false): return true
		elif sim.powered(o): return true
	return false
func near_bench()->bool: return around(2).any(func(o): return o.has("bench"))
func nets_on()->bool: return sim.all("gen").any(func(o): return o.st.get("on",false))
# ---- structure -------------------------------------------------------------------------------------------------------------
var manual_doors:={}
func pass_door(px:float,pz:float,l:int,move:Vector2)->void:
	if move.length_squared()<.1 or player.aim or player.busy() or build or sleeping: return
	var x:=int(px); var y:=int(pz)
	for d in 4:
		var dir:=Vector2(Grid.DX[d],Grid.DY[d])
		if move.normalized().dot(dir)<.62: continue
		var gap:=.5-Vector2(px-x-.5,pz-y-.5).dot(dir)
		if gap>.61: continue
		var key:=Grid.edge_key(x,y,l,d); var kind:=g.kind(key)
		if not kind in [Grid.DOOR,Grid.GATE,Grid.GARAGE] or not g.blocked(key): continue
		var width:=Grid.W if key&1 else 1
		var spans:=[0]
		if kind==Grid.GARAGE:
			for sign_ in [-1,1]:
				var j:=int(sign_)
				while g.kind(key+width*2*j)==kind:
					spans.append(j); j+=sign_
		for j in spans:
			var k:int=key+width*2*j; var r:=g.rec(k)
			if r.lock or r.plank or r.broken or real<float(manual_doors.get(k,-1.)): return
			var ax:int=x+Grid.DX[d]+(0 if key&1 else j); var ay:int=y+Grid.DY[d]+(j if key&1 else 0)
			if not Grid.inside(ax,ay) or not g.walkable(ax,ay,l) or g.solid[Grid.ci(ax,ay,l)]: return
			var end:=Vector2(ax+.5,ay+.5)
			for z in zeds.L:
				if z.l==l and (Vector2(z.x,z.z)-end).dot(dir)>=-.5 and end.distance_squared_to(Vector2(z.x,z.z))<10.: return
			for n in npcs.L:
				if n.l==l and end.distance_squared_to(Vector2(n.x,n.z))<1.45: return
			if online():
				for m in net.mates.values():
					if m.l==l and end.distance_squared_to(Vector2(m.x,m.z))<1.45: return
			if l==0:
				for car in cars.L:
					if end.distance_squared_to(Vector2(car.x,car.z))<6.25: return
		toggle_door(key)
		return
func toggle_door(k:int,by_npc:=false)->void:
	if not g.kind(k) in [Grid.DOOR,Grid.GARAGE,Grid.GATE]: return
	if not by_npc and not g.touches_edge(player.x,player.z,player.l,k): return
	if g.rec(k).broken: return
	if int(g.rec(k).plank)>0:
		if not by_npc: say(tr("Barricaded."),"warn")
		return
	var r:=g.rec(k); var c:=Grid.cell_of(k>>1); var q:=(k>>1)-(1 if k&1 else Grid.W)
	if r.lock and not r.open: sfx.at("lock",c.x,c.y,c.z,-6); say(tr("Locked."),"warn"); return
	if g.kind(k)==Grid.GARAGE: # roller doors open as one leaf
		for s in [-1,1]:
			var e:int=k+s*2*(Grid.W if k&1 else 1)
			while g.kind(e)==Grid.GARAGE and (e&1)==(k&1) and g.rec(e).open==r.open and int(g.rec(e).plank)==0: g.rec(e).open=not r.open; g.refresh_edge(e); e+=s*2*(Grid.W if k&1 else 1)
	r.open=not r.open; g.refresh_edge(k)
	if not r.open and not by_npc: manual_doors[k]=real+1.4
	if online(): net.poke()
	sfx.at("door_open" if r.open else "door_close",c.x,c.y,c.z,-5); noise(c.x,c.y,c.z,5.5 if not player.crouch else 2.5,"door")
func hurt_edge(k:int,d:float,x:float,z:float)->void:
	var kd:=g.kind(k); if kd==Grid.NONE or not g.blocked(k) or (kd==Grid.WALL and not g.edges.has(k)): return
	var r:=g.rec(k); var c:=Grid.cell_of(k>>1); r.hp-=d; sfx.at("glass" if kd==Grid.WINDOW and not r.broken and int(r.plank)==0 else ("metal_hit" if kd==Grid.GARAGE else "door_bang"),c.x,c.y,c.z,-3); noise(c.x,c.y,c.z,12,"banging")
	if view.doors.has(k): var dn:Node3D=view.doors[k]; var tw:=create_tween(); tw.tween_property(dn,"scale",Vector3(1,1,1.6),.04); tw.tween_property(dn,"scale",Vector3.ONE,.08)
	if r.hp>0: return
	if int(r.plank)>0: r.plank-=1; r.hp=45; sfx.at("wood_break",c.x,c.y,c.z,-2); g.refresh_edge(k); return
	if kd==Grid.WINDOW and not r.broken: r.broken=true; r.hp=1; r.curtain=0; noise(c.x,c.y,c.z,18,"glass"); g.refresh_edge(k); return
	if kd==Grid.WINDOW: return
	sfx.at("wood_break",c.x,c.y,c.z,0); noise(c.x,c.y,c.z,20,"breaking")
	if kd in [Grid.DOOR,Grid.GARAGE,Grid.GATE]: r.broken=true; r.open=true; g.refresh_edge(k)
	else: g.set_edge(k,Grid.NONE); rooms_changed(c.x,c.y,c.z)
func shot_wall(x:float,z:float,l:int,d:float)->void:
	for q in 4: var k:=Grid.edge_key(clampi(int(x),1,Grid.W-2),clampi(int(z),1,Grid.W-2),l,q); if g.kind(k) in [Grid.WINDOW,Grid.DOOR] and g.blocked(k): hurt_edge(k,d*.4,x,z); return
func landing(k:int)->Vector2i:
	var c:=Grid.cell_of(k>>1)
	var side_a:=Vector2i(c.x,c.y)
	var side_b:=side_a-(Vector2i.RIGHT if k&1 else Vector2i.DOWN)
	return side_b if Vector2i(int(player.x),int(player.z))==side_a else side_a
func clear_landing(k:int)->bool:
	var target:=landing(k)
	return Grid.inside(target.x,target.y) and not g.solid[Grid.ci(target.x,target.y,player.l)] and g.walkable(target.x,target.y,player.l)
func climb_ok(k:int)->bool:
	if not g.touches_edge(player.x,player.z,player.l,k): return false
	if not g.kind(k) in [Grid.WINDOW,Grid.FENCE,Grid.LOWFENCE]: return false
	if g.kind(k)==Grid.FENCE and player.level("fitness")+player.level("strength")<2: return false
	var r:=g.rec(k)
	return int(r.plank)==0 and (g.kind(k)!=Grid.WINDOW or r.broken or r.open or not r.lock)
func climb(k:int)->void:
	if not climb_ok(k): say(tr("Barricaded.") if int(g.rec(k).plank)>0 else tr("Locked."),"warn"); return
	var p:=player; var t:=landing(k)
	if not clear_landing(k): say(tr("Something is in the way."),"warn"); return
	var r:=g.rec(k)
	if g.kind(k)==Grid.WINDOW and not r.broken: r.open=true; g.refresh_edge(k)
	p.start(tr("Climbing"),1.5-p.level("fitness")*.06,_climbed.bind(k,t),{"at":Vector3(t.x+.5,0,t.y+.5),"clip":"climb","full":true,"snd":"cloth","noise":5}); p.body.stamina=maxf(0,p.body.stamina-7)
func _climbed(k:int,t:Vector2i)->void:
	var p:=player
	if not climb_ok(k) or landing(k)!=t or not clear_landing(k): return
	p.x=t.x+.5; p.z=t.y+.5; p.vx=0; p.vz=0; noise(p.x,p.z,p.l,6,"climb")
	if g.kind(k)==Grid.WINDOW and g.rec(k).broken and randf()<.25 and p.eq.get("hands")==null: p.body.wound(["l_hand","r_hand","l_leg"].pick_random(),9,.25); say(tr("You cut yourself on the glass."),"bad")
func custom_bld()->int:
	for b in g.blds.slice(1): if b.plan=="custom": return b.id
	g.blds.append({"id":g.blds.size(),"plan":"custom","name":"Your Shelter","x":-99,"y":-99,"w":0,"h":0,"rot":false,"wl":19,"wc":Color("8a7252"),"rc":Color("4a4038"),"roof":"none","levels":1,"rooms":[],"looted":1.0,"decay":0.0}); return g.blds[-1].id
func rooms_changed(_x:int,_y:int,_l:int)->void: g.indoor_dirty=true; vis.dirty=true
func windows_lit(o:WObj)->void:
	var r:=g.room[Grid.ci(o.x,o.y,o.l)]; if r<=0: return
	var on:=false; for i in g.rooms[r].cells: for q in g.at.get(i,[]): if q.has("light") and q.st.get("on",false) and sim.powered(q): on=true
	for i in g.rooms[r].cells: var c:=Grid.cell_of(i); for d in 4: var k:=Grid.edge_key(c.x,c.y,c.z,d); if g.kind(k)==Grid.WINDOW: g.rec(k).lit=on; g.touch(k>>1)
func relight()->void:
	for o in sim.all("light"): if not o.has("street"): windows_lit(o)
func lift(o:WObj)->void:
	g.remove_obj(o); build={"kind":"obj","target":o.def,"obj":o,"rot":o.r,"free":true,"name":o.title()}; ui.build_mode()
func place_item(i:Item)->void: build={"kind":"obj","target":str(i.g("place")),"item":i,"rot":0,"free":true,"name":i.d().name}; ui.build_mode()
func begin_build(id:String)->void: for r in DB.table("builds"): if r[0]==id: build={"kind":r[7],"target":r[8],"row":r,"rot":0,"free":false,"name":r[1]}; ui.build_mode(); return
static func parse_mats(s:String)->Array:
	var o:=[]
	if s=="-": return o
	for e in s.split(","): o.append([e.get_slice("*",0),int(e.get_slice("*",1))])
	return o
func can_build(r:PackedStringArray)->String:
	return workshop.plan(workshop.book["build/"+r[0]]).why
func builder()->bool: return preset=="builder"
## cell / edge under the cursor for the active blueprint; returns [ok, key or cell, position]
func aim_build(w:Vector3)->Array:
	var x:=clampi(int(w.x),2,Grid.W-3); var y:=clampi(int(w.z),2,Grid.W-3); var l:=player.l; var far:=Vector2(w.x-player.x,w.z-player.z).length()>5.0
	var endpoint:=Vector2(x+.5,y+.5)
	if build.kind not in ["edge","roof"] and not g.reach(player.x,player.z,endpoint.x,endpoint.y,l): far=true
	match str(build.kind):
		"edge":
			var fx:=w.x-x; var fz:=w.z-y; var k:int; var e:=[[fz,2],[1-fz,0],[fx,3],[1-fx,1]]; e.sort_custom(func(a,b): return a[0]<b[0]); k=Grid.edge_key(x,y,l,e[0][1]); return [not far and g.reach(player.x,player.z,x+.5,y+.5,l) and g.kind(k) in [Grid.NONE,Grid.ARCH],k,Vector3.ZERO]
		"floor": var i:=Grid.ci(x,y,l); return [not far and (l==0 or _supported(x,y,l)) and g.fl[i]==0 and (l>0 or g.terr[i]!=30 or _edge_water(x,y)),i,Vector3(x+.5,l*3.0+g.altitude(x+.5,y+.5),y+.5)]
		"roof": var i:=Grid.ci(x,y,l); return [not far and l<2 and g.roofed[i]==0 and _roof_ok(x,y,l),i,Vector3(x+.5,l*3.0+2.9+g.altitude(x+.5,y+.5),y+.5)]
	var o:=WObj.new(); o.def=build.target; o.x=x; o.y=y; o.l=l; o.r=build.rot; o.base_height=g.altitude(x+o.size().x*.5,y+o.size().y*.5); var ok:=not far; var pc:=Grid.ci(int(player.x),int(player.z),l)
	for c in o.cells():
		var cell:=Grid.cell_of(c)
		if cell.z!=l or not Grid.inside(cell.x,cell.y) or cell.x<x or cell.y<y: ok=false; continue
		if g.solid[c] or not g.walkable(cell.x,cell.y,l) or (c==pc and int(o.d().block)>0) or g.stair[c] or (o.has("farm") and (g.fl[c]>0 or g.terr[c%Grid.N]>3 or g.at.has(c))): ok=false
		if g.at.get(c,[]).any(func(existing): return existing.has("field")): ok=false
		if not g.reach(player.x,player.z,cell.x+.5,cell.y+.5,l): ok=false
	return [ok,o,o.pos()]
func _supported(x:int,y:int,l:int)->bool:
	for d in 4: if g.fl[Grid.ci(x+Grid.DX[d],y+Grid.DY[d],l)]>0: return true
	return false
func _edge_water(x:int,y:int)->bool:
	if mini(mini(x,y),mini(Grid.W-x,Grid.H-y))<=5: return false
	for d in 4: var i:=Grid.ci(x+Grid.DX[d],y+Grid.DY[d]); if g.terr[i]!=30 or g.fl[i]>0: return true
	return false
func _roof_ok(x:int,y:int,l:int)->bool: # needs a wall or another panel to rest on
	for d in 4: if g.kind(Grid.edge_key(x,y,l,d)) in [1,2,3,7] or g.roofed[Grid.ci(x+Grid.DX[d],y+Grid.DY[d],l)]: return true
	return false
func do_build(a:Array)->void:
	var b:Dictionary=build; var p:=player
	if b.free: # moving furniture or placing a carried item
		var o:WObj=a[1]
		if b.has("obj"): o=b.obj; o.x=a[1].x; o.y=a[1].y; o.l=a[1].l; o.r=a[1].r; o.centre=false
		else: o.id=g.next_obj; g.next_obj+=1; o.v=randi()&1023; p.remove(b.item)
		o.st.own=true; g.put(o); sfx.at("wood_hit",o.x,o.y,o.l,-6); noise(o.x,o.y,o.l,7,"furniture"); build=null; sim.track(o); ui.build_mode(); return
	var r:PackedStringArray=b.row; var why:=can_build(r)
	if why!="" and not god: say(why,"warn"); return
	var pos:Vector3=a[2] if a[2]!=Vector3.ZERO else Vector3(Grid.cell_of(a[1]>>1).x+.5,0,Grid.cell_of(a[1]>>1).y+.5); var sk:=r[4].get_slice(":",0)
	p.start(tr("Building %s")%tr(r[1]),float(r[3])*(1.25-p.level(sk)*.06)*(.3 if builder() else 1.0),func(): _built(r,a),{"at":pos,"clip":"fix" if b.kind!="edge" else "interact","full":b.kind!="edge","snd":"hammer" if "hammer" in r[5] else ("dig" if "shovel" in r[5] else "tools"),"every":.65,"noise":17,"work":.6,"xp":[sk,float(r[9])]})
func _built(r:PackedStringArray,a:Array)->void:
	var p:=player; var sk:=p.level(r[4].get_slice(":",0))
	if not god:
		var allocation:=workshop.plan(workshop.book["build/"+r[0]])
		if allocation.why!="": say(allocation.why,"warn"); return
		workshop.spend(allocation)
	if workshop.goal()=="build/"+r[0]: workshop.pin("")
	for t in r[5].split(","): if t!="-" and randf()<.4: p.wear(p.tool(t),1)
	p.stats.built+=1
	match r[7]:
		"edge":
			var kd:=int(r[8].get_slice(":",0)); var mt:=int(r[8].get_slice(":",1)); var hp:=float(r[10])*(.8+sk*.09); g.set_edge(a[1],kd,{"open":false,"lock":false,"hp":hp,"max":hp,"plank":0,"curtain":0,"broken":false,"mat":mt,"own":true}); var c:=Grid.cell_of(a[1]>>1); rooms_changed(c.x,c.y,c.z)
		"floor": g.fl[a[1]]=int(r[8])+1; g.ft[a[1]]=Color("8a6a48" if r[8]=="9" else "96948c").to_rgba32(); g.touch(a[1]); g.nav_dirty.append(a[1])
		"roof": var i:int=a[1]; g.roofed[i]=1; if g.bld[i%Grid.N]==0: g.bld[i%Grid.N]=custom_bld()
		_: var o:WObj=a[1]; o.id=g.next_obj; g.next_obj+=1; o.v=randi()&1023; o.st.own=true; o.st.moist=40.0 if o.has("farm") else 0.0; if o.has("fuel0"): o.st.fuel=float(o.g("fuel0"))
	if r[7]=="roof": g.fl[a[1]+Grid.N]=20; g.ft[a[1]+Grid.N]=Color("5c4a3a").to_rgba32(); g.touch(a[1]); g.nav_dirty.append(a[1]+Grid.N); rooms_changed(0,0,0); achieve("A roof of your own")
	if r[7]=="obj": g.put(a[1]); sim.track(a[1]); if a[1].has("board"): set_home(a[1])
	sfx.at("wood_hit",p.x,p.z,p.l,-4)
func set_home(o:WObj)->void:
	if home==null: achieve("Founded a settlement")
	home=o
	if g.bld[Grid.ci(o.x,o.y)]>0: safe_bld=g.bld[Grid.ci(o.x,o.y)]
func fell(t:Array)->void:
	if online(): net.all(["fell",view.gen_trees.find(t)])
	t[5]=0.0; var x:=int(t[1]); var y:=int(t[2]); g.solid[Grid.ci(x,y)]=0; g.nav_dirty.append(Grid.ci(x,y)); drop(Item.make("log",randi_range(2,3)),x,y,0); drop(Item.make("twigs",3),x,y,0); if randf()<.5: drop(Item.make("branch"),x,y,0)
	sfx.at("wood_break",x,y,0,2); noise(x,y,0,26,"tree"); player.wear(player.tool("chop"),4); var k:=Grid.ck(x>>4,y>>4); if view.chunks.has(k): view._unload(k)
func reveal_map()->void: player.known.map=true
# ---- crafting ----------------------------------------------------------------------------------------------------------------
func recipe_state(r:PackedStringArray)->String:
	return workshop.plan(r).why
func ing_name(e:String)->String:
	var k:=e.get_slice("*",0); var n:=e.get_slice("*",1); if k.begins_with("tag:"): return "%s ×%s"%[tr("any "+k.substr(4)),n]
	if k=="water": return "%s ×%s"%[tr("Clean Water"),n]
	return "%s ×%s"%[" / ".join(Array(k.split("/")).map(func(i): return tr(DB.items[i].name))),n]
func _match(i:Item,k:String)->bool:
	if k.begins_with("tag:"): return i.has(k.substr(4)) and i.stage()<2
	return i.id in k.split("/") and i.stage()<2
func craft_boxes()->Array:
	var o:=player.carried(); for b in near_boxes(int(player.x),int(player.z),player.l,2.6): if b.holder==null or (not b.holder.st.get("locked",false) and not (online() and b.holder.has("field")) and player.can_touch(b.holder,2.9)): o.append(b)
	var c:=Grid.ci(int(player.x),int(player.z),player.l); if ground.has(c): o.append(ground[c])
	return o
func have(k:String)->int:
	var n:=0; var w:=0.0
	for b in craft_boxes(): for i in b.items:
		if k=="water": w+=i.water if i.cat()=="water" and i.taint<.26 else 0.0
		elif _match(i,k): n+=i.n
	if k!="water": return n
	var o:=water_near(); return 99 if o.size()>0 and o[1]<.26 else int(w)
func use(k:String,n:int)->void:
	if k=="water":
		var o:=water_near()
		if o.size()>0 and o[1]<.26: return
		var w:=float(n)
		for b in craft_boxes(): for i in b.items: if i.cat()=="water" and i.taint<.26 and w>0: var t:=minf(w,i.water); i.water-=t; w-=t
		return
	for b in craft_boxes(): for i in b.items.duplicate():
		if n<=0 or not _match(i,k): continue
		var t:=mini(n,i.n); n-=t; _take_n(b,i,t)
func _take_n(b:ItemBox,i:Item,t:int)->void:
	if t<i.n: i.n-=t
	else: b.take(i)
func craft(r:PackedStringArray)->void:
	var why:=recipe_state(r)
	if why!="": say(why,"warn"); ui_dirty=true; return
	if r[0].begins_with("build/"):
		for k in ["craft","build","inv"]:
			if ui.wins.has(k): ui.shut(ui.wins[k])
		begin_build(r[0].substr(6)); return
	var sk:=r[4].get_slice(":",0); player.start(tr(r[1]),float(r[3])*(1.2-player.level(sk)*.06)/(1.+player.body.f("craftspeed")),func(): _crafted(r),{"check":func(): return recipe_state(r)=="","clip":"interact","snd":"boil_loop" if r[8]=="stove" else ("hammer" if "hammer" in r[5] else "tools"),"every":2.5 if r[8]=="stove" else .9,"noise":5 if r[8]!="bench" else 11,"xp":[sk,float(r[9])],"skip":10 if r[8]=="stove" else 0})
func _crafted(r:PackedStringArray)->void:
	var allocation:=workshop.plan(r)
	if allocation.why!="": say(tr("You ran out of materials."),"warn"); return
	workshop.spend(allocation)
	for t in r[5].split(","): if t!="-" and randf()<.3: player.wear(player.tool(t),1)
	for e in r[7].split(","):
		var id:=e.get_slice("*",0); var n:=int(e.get_slice("*",1)); if DB.items[id].has("stack"): player.give(Item.make(id,n))
		else: for q in n: player.give(Item.make(id))
	player.stats.crafted+=1
	if workshop.goal()==r[0]:
		say(tr("Completed · %s")%tr(r[1]),"good")
		workshop.pin("arrows" if r[0] in ["shortbow","longbow"] and player.count("arrow")+player.count("broadhead")==0 else "")
# ---- sleep, death ---------------------------------------------------------------------------------------------------------------
func rest_site()->WObj:
	var id:=int(player.known.get("rest_site",0))
	var site:WObj=g.objs.get(id)
	if not site or not site.has("sleep") or site.def=="sofa": return null
	return site
func set_rest(site:WObj)->void:
	if int(cfg.permadeath)==1 and not online(): return
	if site and (not player.can_touch(site) or not site.has("sleep") or site.def=="sofa"): return
	if site: player.known.rest_site=site.id
	else:
		player.known.erase("rest_site")
		if trails.current()=="rest": trails.pin("")
	trails.version+=1; ui_dirty=true
	say(tr("Respawn point set · %s")%tr(site.title()) if site else tr("Respawn point cleared"),"good")
	if client(): net.save_me()
func safe_spot(origin:Vector2,level:int,radius:int,joining:=false)->Vector2:
	nav.flush()
	var best:=Vector2.INF; var score:=INF
	for y0 in range(int(origin.y)-radius,int(origin.y)+radius+1):
		for x0 in range(int(origin.x)-radius,int(origin.x)+radius+1):
			if not Grid.inside(x0,y0): continue
			var i:=Grid.ci(x0,y0,level); var v:=Vector2(x0+.5,y0+.5)
			if not nav.star.has_point(i) or g.stair[i] or nav.star.get_point_connections(i).is_empty(): continue
			if not g.reach(origin.x,origin.y,v.x,v.y,level): continue
			var distance:=v.distance_to(origin)
			if joining and distance<.85: continue
			if zeds.L.any(func(z): return z.l==level and v.distance_squared_to(Vector2(z.x,z.z))<6.25): continue
			if npcs.L.any(func(n): return n.l==level and v.distance_squared_to(Vector2(n.x,n.z))<.64): continue
			if online() and net.mates.values().any(func(n): return n.l==level and v.distance_squared_to(Vector2(n.x,n.z))<.81): continue
			var weight:=absf(distance-1.5)
			if weight<score: score=weight; best=v
	return best
func sleep(o)->void:
	if threat>0: say(tr("Not with them this close."),"warn"); return
	if player.body.pain()>65: say(tr("You are in too much pain to sleep."),"warn"); return
	if o is WObj and o.def!="sofa" and player.can_touch(o): set_rest(o)
	sleeping=true; sleep_obj=o; player.body.asleep=true; player.cancel(); _st=0; if ui: ui.sleep_fade(true)
func _sleep_tick(dt:float)->void:
	_st+=dt*(75.0); var p:=player
	while _st>=1 and sleeping:
		_st-=1; tick_minute()
		if o_q(): p.body.fatigue-=.03
		if _rouse(): return
func _rouse()->bool: # reasons to wake up
	var p:=player; var h:=0
	for a in zeds.L:
		if a.l!=p.l: continue
		var distance:=absf(a.x-p.x)+absf(a.z-p.z)
		if distance<4.0 or (distance<15.0 and a.st in [Zeds.PURSUE,Zeds.ATTACK] and g.los(p.x,p.z,a.x,a.z,p.l)): h+=1
	if h>0: wake(tr("Something is close!"),"bad"); p.body.panic=60; return true
	if p.body.fatigue<=1.5 or (p.body.thirst>88 or p.body.hunger>92): wake(tr("You wake up."),""); return true
	if p.body.hp<=0: wake("",""); return true
	return false
func o_q()->bool: return sleep_obj!=null and float(sleep_obj.g("sleep",.5))>.8
func wake(t:String,k:String)->void:
	sleeping=false; player.body.asleep=false; if t!="": say(t,k)
	if ui: ui.sleep_fade(false)
	save_game("autosave")
func die()->void:
	over=true; player.dead=true; sleeping=false; player.hum.play("death"); player.hum.stop_act(); sim.note("player died: "+player.body.cause)
	if int(cfg.permadeath)==1 and not online(): _retire_world()
	if online() or (int(cfg.permadeath)==0 and player.known.has("rest_site")):
		_drop_all()
		if client(): net.send(1,["me",null])
	if player.body.infected and client(): net.send(1,["turn",player.x,player.z,player.l])
	elif player.body.infected: get_tree().create_timer(3.0).timeout.connect(func(): if player and over: var a:=zeds.spawn(player.x,player.z,player.l); a.st=Zeds.DOWN; a.t=.5; a.clip="knockback"; player.hum.visible=false)
	if ui: ui.death()
# ---- persistence ----------------------------------------------------------------------------------------------------------------
static func save_path(s:String)->String: return "user://saves/%s.fcs"%s
static func next_slot()->String:
	var index:=1
	while FileAccess.file_exists(save_path("save%d"%index)): index+=1
	return "save%d"%index
func belongs_here(s:String)->bool:
	var f:=save_path(s)
	if not FileAccess.file_exists(f): return false
	if s==legacy_file and FileAccess.get_modified_time(f)==legacy_stamp: return true
	var meta:=ConfigFile.new()
	return meta.load(f+".meta")==OK and meta.get_value("m","world","")==world_id
func _retire_world()->void:
	# Retain an archive outside the load list. Do not touch a different save,
	# including an earlier save that used the same slot number.
	for name in DirAccess.get_files_at("user://saves"):
		if not name.ends_with(".fcs") or not belongs_here(name.get_basename()): continue
		var from:="user://saves/"+name
		var dest:=from+"."+world_id+".fallen"
		if DirAccess.rename_absolute(from,dest)==OK and FileAccess.file_exists(from+".meta"):
			DirAccess.rename_absolute(from+".meta",dest+".meta")
const GK:=["fl","ft","terr","en","ew","solid","stair","room","bld","roofed","edges","rooms","blds","next_obj"]
## Online only: what the dead player carried stays behind, and they may start over as someone new.
func _drop_all()->void:
	var p:=player; var b:=ItemBox.new("corpse",200); b.name=p.pname
	for i in p.inv.items: b.add(i)
	for s in p.eq: if p.eq[s]: b.add(p.eq[s])
	for i in b.items: if i.box and i.cat()=="bag": i.box.holder=i
	zeds.corpses.append({"x":p.x,"z":p.z,"l":p.l,"yaw":p.yaw,"kind":randi()%11,"sd":randi()%900,"t":0.0,"box":b,"day":time,"blood":.7,"open":true}); p.inv=ItemBox.new("inv",50.0); p.eq={}
func respawn(ch:Dictionary)->void:
	if int(cfg.permadeath)==1 and not online(): return
	var o:=player; var site:=rest_site()
	var f:=Vector2.INF; var level:=0
	if site:
		var point:=site.pos()
		f=safe_spot(Vector2(point.x,point.z),site.l,2)
		if f.is_finite(): level=site.l
	if not f.is_finite():
		if o.known.has("rest_site"): say(tr("Bed unavailable. Using a fallback spawn."),"warn")
		var destination:=Vector2(home.x+.5,home.y+.5) if home else Vector2(o.x+randf_range(-30,30),o.z+randf_range(-30,30))
		f=arrival(destination,Vector2(o.x,o.z))
	fresh_player(); make_char(ch); player.x=f.x; player.z=f.y; player.l=level
	if site: player.known.rest_site=site.id
	player.stats.born=time; player.y=g.ground_y(f.x,f.y,level); over=false; player.dress()
	stage.target=Vector3(f.x,player.y,f.y); player.hum.visible=true; player.hum.play("stand"); trails.bind_player(); ui_dirty=true
	if client(): net.save_me()
func fresh_player()->void: # same body in the scene, new person
	var o:=player
	for arrow in o.flights:
		if is_instance_valid(arrow.n): arrow.n.queue_free()
	for lure in o.projectiles:
		if is_instance_valid(lure.model): lure.model.queue_free()
	o.hum.stop_act()
	for a in zeds.L:
		if a.tgt==o: a.tgt=null
	var n:=Player.new(self); n.hum=o.hum; n.flashlight=o.flashlight; n.lantern=o.lantern; player=n
func save_game(s:String,allow_replace:=false)->bool:
	if player==null or over: return false
	if client(): net.save_me(); return true
	if s=="autosave": s="auto_"+world_id
	elif s.begins_with("save") and FileAccess.file_exists(save_path(s)) and not allow_replace and not belongs_here(s):
		s=next_slot()
	if build and build.has("obj"): # never lose furniture that is being carried
		var bo:WObj=build.obj; var bc:=nav.near_free(int(player.x),int(player.z),player.l,3); var bv:=Grid.cell_of(bc); bo.x=bv.x; bo.y=bv.y; bo.l=bv.z; g.put(bo); build=null
	if DirAccess.make_dir_recursive_absolute("user://saves")!=OK: return false
	var payload:=pack()
	if not s.begins_with("auto_"): payload.slot=s
	var path:=save_path(s); var tmp:=path+".tmp"
	var f:=FileAccess.open_compressed(tmp,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if f==null: return false
	f.store_var(payload)
	var err:=f.get_error()
	f.close()
	if err!=OK: return false
	var check:=FileAccess.open_compressed(tmp,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if not check: return false
	var verify=check.get_var(); check.close()
	if not verify is Dictionary or verify.get("world_id","")!=world_id or not verify.has("player"): return false
	var m:=ConfigFile.new()
	for pair in [["name",player.pname],["day",int(sim.day())],["date",sim.date()],["preset",preset],["when",Time.get_datetime_string_from_system(false,true)],["kills",zeds.kills],["seed",int(cfg.seed)],["world",world_id],["atlas",cfg.world],["auto",s.begins_with("auto_")]]:
		m.set_value("m",pair[0],pair[1])
	if m.save(tmp+".meta")!=OK: return false
	if DirAccess.rename_absolute(tmp,path)!=OK: return false
	if DirAccess.rename_absolute(tmp+".meta",path+".meta")!=OK: return false
	if s.begins_with("save"): slot=s
	if s==legacy_file: legacy_file=""
	return true
func pack()->Dictionary:
	var gs:={}; for k in GK: gs[k]=g.get(k)
	gs.solid=g.solid.duplicate()
	for c in cars.L: for i in c.occ: gs.solid[i]=0
	var ob:=[]; for o in g.objs.values(): ob.append([o.id,o.def,o.x,o.y,o.l,o.r,o.v,o.centre,o.st,o.cont.save() if o.cont else null])
	var gd:={}; for k in ground: gd[k]=ground[k].save()
	var d:={"ver":3,"pending_regions":gen.pending,"lots":gen.lots if not gen.pending.is_empty() else {},"ridge":g.ridge,"districts":gen.districts,"bridges":gen.bridges,"outbreak":outbreak.save(),"roadside":trails.roadside,"world_id":world_id,"slot":slot,"start_bld":start_bld,"rng_state":rng.state,"cfg":cfg,"preset":preset,"time":time,"grid":gs,"objs":ob,"trees":view.gen_trees,"signs":gen.signs,"lines":gen.lines,"player":player.save(),"zeds":zeds.save(),"npcs":npcs.save(),"cars":cars.save(),"sim":sim.save(),"ground":gd,"marks":marks,"foraged":foraged,"home":home.id if home else 0,"safe":safe_bld,"heat":sound_heat,"stains":view_fx.data,"in_car":player.car.id if player.car else 0,"last_call":last_call,"guests":guests}
	return d
class SaveReader extends RefCounted:
	var progress:=0
	var result:={}
	func read_file(path:String)->void:
		var f:=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
		if not f: return
		progress=28
		var payload=f.get_var(); f.close()
		progress=80
		if payload is Dictionary and Grid.saved_size(payload)>0: result=payload
func load_game(s:String)->bool:
	var reader:=SaveReader.new()
	await _background(reader.read_file.bind(save_path(s)),reader,8,19,"Reading world")
	if reader.result.is_empty(): return false
	await unpack(reader.result,s); return true
func unpack(d:Dictionary,s:="",heartbeat:=Callable())->void:
	var id:=str(d.get("world_id",""))
	if id.length()==24 and id.is_valid_hex_number(false): world_id=id
	elif not s.is_empty(): legacy_file=s; legacy_stamp=FileAccess.get_modified_time(save_path(s))
	Grid.configure(Grid.saved_size(d))
	cfg=DEF.duplicate(); cfg.merge(d.cfg,true); preset=d.preset
	cfg.world=0 if Grid.W==Grid.CLASSIC else (5 if Grid.W>=1280 else clampi(int(cfg.world),1,4))
	if not d.cfg.has("rush"): cfg.rush=0.0
	if not d.cfg.has("grace"): cfg.grace=0
	time=d.time; rng.seed=int(cfg.seed); rng.state=d.get("rng_state",rng.state); var gr:=Grid.new(); for k in GK: gr.set(k,d.grid[k])
	loading_step.emit(20,"Restoring doors and windows"); await get_tree().process_frame
	for l in Grid.LV:
		for i in Grid.N:
			var q:=l*Grid.N+i
			if gr.en[q]: gr.refresh_edge(q*2)
			if gr.ew[q]: gr.refresh_edge(q*2+1)
		loading_step.emit(23+3*l,"Restoring doors and windows"); await get_tree().process_frame
	if cfg.get("alpine",false) and cfg.world in [4,5]:
		gr.make_ridge(WorldGen.Atlas.SHIFT if cfg.world==5 else Vector2i.ZERO)
		if d.get("ridge") is PackedFloat32Array and d.ridge.size()==gr.ridge.size(): gr.ridge=d.ridge
	loading_step.emit(30,"Restoring objects"); await get_tree().process_frame
	# Rebuild the complete object index before attaching any live scene listeners.
	for e in d.objs:
		var o:=WObj.new(); o.id=e[0]; o.def=e[1]; o.x=e[2]; o.y=e[3]; o.l=e[4]; o.r=e[5]; o.v=e[6]; o.centre=e[7]; o.st=e[8]; if e[9]: o.cont=ItemBox.load_from(e[9]); o.cont.holder=o
		gr.put(o)
	_frame(gr); gen=WorldGen.new(); gen.g=gr; gen.world=int(cfg.world); gen.seed_value=int(cfg.seed); gen.districts=d.get("districts",[]); gen.bridges=d.get("bridges",[]); gen.signs=d.signs; gen.lines=d.lines; gen.trees=d.trees
	view.paint=gen.lines; view.setup(gr,gen.trees,gen.signs); cars.load_from(d.cars)
	gen.pending=d.get("pending_regions",{}); gen.lots=d.get("lots",{}); gen.stream=not gen.pending.is_empty()
	if gen.world!=0:
		nav.begin_local()
		var origin:=Grid.ci(clampi(int(d.player.x),1,Grid.W-2),clampi(int(d.player.z),1,Grid.H-2))
		nav._span(origin,origin,2)
	else: await _background(nav.build,nav,38,90,"Walking routes",heartbeat)
	loading_step.emit(91,"Survivors and supplies"); await get_tree().process_frame
	sim.load_from(d.sim); player.load_from(d.player); zeds.load_from(d.zeds); npcs.load_from(d.npcs); outbreak.load_from(d.get("outbreak",{}))
	ground.clear(); gnodes.clear(); for k in d.ground: ground[k]=ItemBox.load_from(d.ground[k]); ground_changed(k)
	marks=d.marks; foraged=d.foraged; home=gr.objs.get(d.home); safe_bld=d.safe; start_bld=d.get("start_bld",safe_bld); sound_heat=d.heat; view_fx.restore(d.stains); last_call=d.last_call; slot=s if s!="autosave" and s!="" and not s.begins_with("auto_") else str(d.get("slot",""))
	if slot.is_empty() or slot.get_file()!=slot or (FileAccess.file_exists(save_path(slot)) and not belongs_here(slot)): slot=next_slot()
	guests=d.get("guests",{})
	var local_marks:Array=player.known.get("notes",[])
	for mark in marks.duplicate():
		if int(mark[3])==1: local_marks.append(mark); marks.erase(mark)
	player.known.notes=local_marks
	for c in cars.L: if c.id==d.in_car and d.in_car>0: player.car=c
	trails.roadside=d.get("roadside",{}); trails.setup(true); player.dress(); _begin()
