extends RefCounted
## Physical, optional leads. A case and its condition belong to the shared world.
## Only the annotations and selected destination belong to a particular survivor.
var G:Game
var table:={}
var cases:={}
var stations:={}
var camps:={}
var by_building:={}
var next:={}
var display_time:=0.0
var last_cell:=-1
var last_radio:=-1
var keyed_car=null
var version:=0
const SERVICE:={"wire":"power","water":"water","radio":"radio","fuel":"fuel"}
const CAREER:={"doctor":"medic","farmer":"garden","mechanic":"fuel","electrician":"wire","carpenter":"roof","ranger":"camp","chef":"pantry","firefighter":"guard","police":"guard","tailor":"roof","burglar":"tools"}
const TITLES:={"free":"Unsealed","bell":"Wired alarm","strap":"Tied shut","pry":"Jammed lid"}
const KIT:={"bell":"screwdriver","strap":"knife","pry":"crowbar"}
const SKILL:={"bell":"electrical","strap":"tailoring","pry":"mechanics"}
const ACTIONS:={"free":"Open cache","bell":"Disable alarm","strap":"Cut the cord","pry":"Pry the catch"}
const FORCE:={"bell":"Trip alarm and open","strap":"Untie by hand","pry":"Break open · loud"}
const DETAILS:={"free":"No lock. Search quietly.","bell":"A screwdriver or Electrical 2 silences the alarm. Forcing it attracts the dead.","strap":"A knife cuts the cord. Untying takes several seconds.","pry":"A crowbar or Mechanics 2 releases the catch. Breaking it makes noise."}
const Route=preload("res://src/sim/route.gd")
var road:Route
func _init(game:Game)->void:
	road=Route.new(game)
	G=game
	for row in DB.table("trails"): table[row[0]]=row

func setup(legacy:=false)->void:
	cases.clear(); camps.clear(); stations.clear(); by_building.clear(); next.clear()
	for o in G.g.objs.values():
		if o.st.has("camp"): camps["camp/"+str(o.st.camp)]=o
		if o.has("station"):
			var site:=str(o.g("station")); var here:=Vector2(G.player.x,G.player.z)
			var prior:WObj=stations.get(site)
			if not prior or here.distance_squared_to(Vector2(o.x,o.y))<here.distance_squared_to(Vector2(prior.x,prior.y)): stations[site]=o
		if o.has("field") and o.st.has("trail"): cases[o.st.trail]=o
	if cases.is_empty(): _scatter(legacy)
	if cases.has("porch"):
		var linked:int=cases.porch.st.get("car_id",-1)
		for car in G.cars.L:
			if car.id==linked: keyed_car=car; break
	for key in cases:
		var o:WObj=cases[key]; by_building[G.g.bld[Grid.ci(o.x,o.y)]]=key
		var destinations:Array=cases.keys().filter(func(k): return k!=key)
		destinations.sort_custom(func(a,b): return (cases[a] as WObj).pos().distance_squared_to(o.pos())<(cases[b] as WObj).pos().distance_squared_to(o.pos()))
		next[key]=destinations
	bind_player()
func bind_player()->void:
	var p:=G.player
	if not p.known.has("notes"): p.known.notes=[]
	if not p.known.has("trails"):
		p.known.trails=[]
		for key in ["porch","medic","tools",CAREER.get(p.occ,"pantry")]:
			reveal(key,false)
		p.known.pin="porch" if cases.has("porch") else ""
	last_cell=-1; last_radio=-1; version+=1
func _story()->Array:
	var id:=int(G.cfg.get("spawn_site",0))
	return WorldGen.Atlas.SITES[id] if id>0 else []
func _trailhead(origin:Vector2,rng:RandomNumberGenerator)->bool:
	var g:=G.g
	for r in [5,4,3,2,1]:
		for step in 16:
			var pt:Vector2=(origin+Vector2.from_angle(step*PI/8)*r).floor()+Vector2(.5,.5)
			var tile:=Grid.ci(int(pt.x),int(pt.y))
			if g.bld[tile]>0 or g.at.has(tile) or g.terr[tile]>3 or not G.nav.star.has_point(tile): continue
			if not G.nav.clear(origin.x,origin.y,pt.x,pt.y,0): continue
			var o:=g.add_obj("fc_pack",int(pt.x),int(pt.y),0,0,true)
			o.st={"own":true,"trail":"porch","risk":"free","locked":true}
			cases.porch=o
			var box:=G.box_of(o)
			var supplies:=["matches","tarp","rope","waterbottle","bandage"] if G.cfg.spawn_site==5 else ["fishingrod","bait*5","matches","waterbottle","bandage"]
			for spec in supplies: _put(box,spec,rng)
			return true
	return false
func _scatter(legacy:bool)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([int(G.cfg.seed),"lockers_1"])
	var story:=_story()
	var used:={}; used[G.safe_bld]=true
	var g:=G.g
	var origin:=Vector2(G.player.x,G.player.z)
	var risks:=["strap","pry","bell","free","pry","bell","strap","bell","pry","strap","free"]
	for i in range(risks.size()-1,0,-1):
		var j:=rng.randi_range(0,i); var t:String=risks[i]; risks[i]=risks[j]; risks[j]=t
	for key in table:
		var row:PackedStringArray=table[key]
		if key=="porch" and int(G.cfg.get("spawn_site",0))>=5 and _trailhead(origin,rng): continue
		var possible:=[]; var alternatives:=[]; var plans:=row[3].split(",")
		for b in g.blds.slice(1):
			if used.has(b.id) or b.plan in ["custom","shed"] or b.rooms.is_empty(): continue
			var distance:=origin.distance_to(Vector2(b.x+b.w*.5,b.y+b.h*.5))
			if distance<5: continue
			var score:=distance+rng.randf_range(.0,9.0) if key=="porch" else rng.randf_range(0,100)
			if story and key in [story[2],story[3]]: score=distance+rng.randf_range(0,36)
			if key=="porch" or b.plan in plans: possible.append([score,b])
			else: alternatives.append([score,b])
		possible.sort_custom(func(a,b): return a[0]<b[0])
		alternatives.sort_custom(func(a,b): return a[0]<b[0])
		if key=="porch": possible=_first_route(possible,rng,legacy)
		for candidate in possible+alternatives:
			var b:Dictionary=candidate[1]; var tile:int=candidate[2] if candidate.size()>2 else _tile(b,key,rng)
			if tile<0: continue
			used[b.id]=true
			var p:=Grid.cell_of(tile)
			var o:=g.add_obj(row[4],p.x,p.y,p.z,rng.randi_range(0,3),true)
			var risk:String="free" if key=="porch" else risks.pop_back()
			if story and key in [story[2],story[3]]: risk=story[4] if key==story[2] else story[5]
			o.st={"own":true,"trail":key,"risk":risk,"locked":true}
			cases[key]=o
			var box:=G.box_of(o)
			if key=="porch": _link_car(o,legacy)
			for spec in row[5].split(",",false): _put(box,spec,rng)
			if story and key=="porch" and G.cfg.spawn_site<=4:
				_put(box,{"camp":"matches","medic":"disinfectant","garden":"wateringcan","tools":"ducttape"}[story[2]],rng)
			for pool in row[6].split(";",false):
				var options:=pool.split(",")
				if rng.randf()<=clampf(float(G.cfg.loot)*.90,.28,1.): _put(box,options[rng.randi()%options.size()],rng)
			if not legacy:
				_dress_site(b,risk,rng)
				if key=="porch" and candidate.size()>3:
					for k in candidate[3]:
						g.rec(k).lock=false; g.refresh_edge(k)
			break
func _first_route(candidates:Array,rng:RandomNumberGenerator,legacy:bool)->Array:
	# Score lanes and doors, not a circle around the player. On a fresh map
	# the starter house may leave one entrance unlocked. Never modify old doors.
	var g:=G.g; var nav:=G.nav; var p:=G.player
	var start:=nav.near_free(int(p.x),int(p.z),p.l)
	var valid:=[]
	if start<0: return candidates
	for candidate in candidates:
		var b:Dictionary=candidate[1]
		var tile:=_tile(b,"porch",rng)
		if tile<0: continue
		var path:=nav.star.get_id_path(start,tile)
		if path.is_empty(): continue
		var doors:=[]; var blocked:=false
		for idx in range(1,path.size()):
			var a:=Grid.cell_of(path[idx-1]); var dest:=Grid.cell_of(path[idx])
			var d:=1 if a.x<dest.x else (3 if a.x>dest.x else (0 if a.y<dest.y else 2))
			var key:=Grid.edge_key(a.x,a.y,a.z,d)
			if not g.blocked(key): continue
			if g.kind(key) not in [Grid.DOOR,Grid.GATE,Grid.GARAGE] or int(g.rec(key).plank)>0:
				blocked=true; break
			if not g.rec(key).lock: continue
			var adjacent:bool=g.bld[path[idx]%Grid.N]==b.id or g.bld[path[idx-1]%Grid.N]==b.id
			if legacy or not adjacent: blocked=true; break
			doors.append(key)
		if blocked: continue
		var weight:=path.size()+doors.size()*2.0+rng.randf_range(0,6)
		valid.append([weight,b,tile,doors])
		if valid.size()>=6: break
	if valid.is_empty(): return candidates
	valid.sort_custom(func(a,b): return a[0]<b[0])
	return valid

func _link_car(o:WObj,legacy:bool)->void:
	var best=null; var score:=INF; var origin:=Vector2(o.x+.5,o.y+.5)
	for c in G.cars.L:
		if c.type in ["bus","tractor","firetruck","ambulance"] or c.drv>=0: continue
		var a:=Vector2(c.x,c.z)
		var parallel:=Vector2(sin(c.yaw),cos(c.yaw))
		var lead:Vector2=a+parallel*(c.half().z+.8)
		var end:Vector2=lead+parallel*3.5
		var can_go:=G.nav.clear(lead.x,lead.y,end.x,end.y,0)
		if not can_go or not G.cars.can_pull_out(c): continue
		if legacy and (c.parts.engine<.1 or c.batt<.08 or c.fuel<.01): continue
		var candidate:=a.distance_to(origin)+absf(c.parts.engine-.64)*8.
		if candidate<score: best=c; score=candidate
	if not best: return
	if not legacy:
		best.key=false; best.locked=true
		best.batt=maxf(.46,best.batt); best.fuel=clampf(best.fuel,3.,8.)
		for part in best.parts: best.parts[part]=maxf(best.parts[part],.60)
	o.st.car_id=best.id
	var key:=Item.make("ignitionkey"); key.text=str(best.id)
	G.box_of(o).add(key)
func learn_car(item:Item)->void:
	if item.id!="ignitionkey" or keyed_car==null or item.text!=str(keyed_car.id): return
	var p:=G.player
	p.known.parked=Vector2(keyed_car.x,keyed_car.z)
	p.known.plate=keyed_car.id
	pin("vehicle")
	G.say(tr("The key fits %s. Its parking spot is on your map.")%tr(keyed_car.d().name),"good")
func _tile(b:Dictionary,key:String,rng:RandomNumberGenerator)->int:
	var best:=-1; var top:=-INF
	for rn in b.rooms:
		var r:Dictionary=G.g.rooms[rn]
		if r.t in ["stair","cell","armory","pharmstore","closet"] or (key!="roof" and r.l>0): continue
		for tile in r.cells:
			if not G.nav.star.has_point(tile) or G.g.stair[tile]>0 or G.g.at.has(tile) or G.ground.has(tile): continue
			var p:=Grid.cell_of(tile); var score:=rng.randf()*2; var access:=0
			for d in 4:
				var k:=Grid.edge_key(p.x,p.y,p.z,d)
				if G.g.kind(k) in [Grid.DOOR,Grid.ARCH,Grid.GARAGE]: score-=5
				if G.g.kind(k)==Grid.WINDOW: score+=1.8
				if G.g.kind(k)==Grid.WALL: score+=.7
				if G.g.can_step(p.x,p.y,p.z,d): access+=1
			if access==0: continue
			if r.t in ["bathroom","restroom","hall"]: score-=2.0
			if r.t in ["living","kitchen","garage","autobay","warehouse","toolstore"]: score+=1.5
			if key=="roof" and r.l>0: score+=8.0
			if score>top: best=tile; top=score
	return best

func _put(box:ItemBox,spec:String,rng:RandomNumberGenerator)->void:
	var id:=spec.get_slice("*",0); var n:=int(spec.get_slice("*",1)) if "*" in spec else 1
	if not DB.items.has(id): push_error("Unknown field supply "+id); return
	var stack:bool=DB.items[id].has("stack")
	for q in (1 if stack else n):
		var item:=Item.make(id,n if stack else 1)
		if item.cat()=="water": item.water=float(item.g("cap"))
		if item.has("gas"): item.gas=rng.randf_range(3.5,7.0)
		if item.has("dur"): item.cond=rng.randf_range(.77,1.)
		if box.fits(item): box.add(item)
func _dress_site(b:Dictionary,risk:String,rng:RandomNumberGenerator)->void:
	# Attach clues to actual doors/windows without sealing off the only entrance.
	var changed:=0; var unlocked:=false
	for rn in b.rooms:
		var room:Dictionary=G.g.rooms[rn]
		if room.l!=0: continue
		for cell in room.cells:
			var c:=Grid.cell_of(cell)
			for d in 4:
				if G.g.room[cell+Grid.DX[d]+Grid.DY[d]*Grid.W]!=0: continue
				var k:=Grid.edge_key(c.x,c.y,0,d)
				if G.g.kind(k)==Grid.DOOR and not unlocked:
					var door:=G.g.rec(k); door.lock=false
					if risk=="free" and rng.randf()<.57: door.open=true
					G.g.refresh_edge(k); unlocked=true
				if G.g.kind(k)!=Grid.WINDOW or changed>=2: continue
				var window:=G.g.rec(k)
				match risk:
					"pry": window.plank=2; window.hp+=90
					"bell": window.curtain=2
					"strap": window.curtain=1
					_: continue
				G.g.refresh_edge(k); changed+=1

func reveal(key:String,announce:=true)->bool:
	var p:=G.player
	if not cases.has(key) or key in p.known.trails: return false
	p.known.trails.append(key); version+=1
	if announce: G.say(tr("Map updated · %s")%title(key),"radio")
	return true
func title(key:String)->String:
	if camps.has(key): return tr("Survivor camp %d")%camps[key].st.camp
	if key.begins_with("fm/"):
		var i:=int(key.substr(3))
		return G.outbreak.location(i) if i>=0 and i<=G.outbreak.last_report else ""
	if key=="supply": return G.player.known.get("supply_name",tr("Search area"))
	if key.begins_with("zone/"): return G.gen.region_name(int(key.get_slice("/",1)))
	if key.begins_with("@"): return tr(WorldSim.PROJECT[key.substr(1)][0])
	if key=="vehicle" and keyed_car!=null: return tr(keyed_car.d().name)+" #"+str(keyed_car.id)
	if key=="home": return tr("Your Shelter")
	if key=="start": return tr("Starting point")
	if key=="rest": return tr("Respawn point")
	if key=="waypoint": return tr("Waypoint")
	var story:=_story()
	if story and key=="porch": return tr(story[0])+tr(" · Lost letter")
	return tr(table[key][1]) if table.has(key) else ""
func target(key:String)->Vector2:
	if camps.has(key): return Vector2(camps[key].x+.5,camps[key].y+1.5)
	if key.begins_with("fm/"):
		var i:=int(key.substr(3))
		return G.outbreak.address(i) if i>=0 and i<=G.outbreak.last_report else Vector2.INF
	if key=="supply": return G.player.known.get("supply",Vector2.INF)
	if key.begins_with("zone/"):
		var index:=int(key.get_slice("/",1))
		return G.gen.district_point(index) if index>=0 and index<G.gen.regions().size() else Vector2.INF
	if key=="vehicle": return G.player.known.get("parked",Vector2.INF)
	if key=="rest":
		var bed:=G.rest_site()
		if not bed: return Vector2.INF
		return Vector2(bed.pos().x,bed.pos().z)
	if key=="waypoint":
		return G.player.known.get("waypoint",Vector2.INF)
	if key=="start":
		if G.player.known.has("wild_start"): return G.player.known.wild_start
		if G.start_bld<=0 or G.start_bld>=G.g.blds.size(): return Vector2.INF
		var b:Dictionary=G.g.blds[G.start_bld]
		return Vector2(b.x+b.w*.5,b.y+b.h*.5)
	var o:WObj=G.home if key=="home" else (stations.get(key.substr(1)) if key.begins_with("@") else cases.get(key))
	if o==null or not G.g.objs.has(o.id): return Vector2.INF
	var pos:=o.pos(); return Vector2(pos.x,pos.z)
func location(o:WObj)->String:
	var index:=G.g.bld[Grid.ci(o.x,o.y)]
	var title_:String=tr(G.g.blds[index].name) if index>0 else tr(o.title())
	if index<=0: return title_+" · "+tr("Outdoors")
	return "%s · %dF"%[title_,o.l+1]
func manual_target()->bool:
	var key:=current()
	return key!="" and (key=="waypoint" or G.player.known.get("manual_goal","")==key)
func pin(key:String,manual:=false)->void:
	if not manual and key!="" and manual_target() and not completed(current()): return
	G.player.known.manual_goal=key if manual else ""
	G.player.known.pin=key; version+=1
	G.sfx.ui("page")
func current()->String: return str(G.player.known.get("pin",""))
func completed(key:String)->bool:
	if key.begins_with("@"): return G.sim.restored.has(key.substr(1))
	return cases.has(key) and not cases[key].st.locked
func discover_next(key:String)->String:
	for k in next.get(key,cases.keys()):
		if not completed(k) and reveal(k): return k
	return ""
func hint(key:String)->String:
	if not table.has(key): return ""
	var o:WObj=cases.get(key)
	var story:=_story()
	var scene:=tr(table[key][2])
	if story:
		var step:=(["porch",story[2],story[3]] as Array).find(key)
		if step>=0: scene=tr(story[6+step]) if not completed(key) else tr(story[7+step])
	return scene+"  "+(tr(DETAILS[o.st.risk]) if o and o.st.locked else tr("Already opened."))
func can_bypass(risk:String,p:Player)->bool:
	return risk=="free" or p.tool(KIT[risk])!=null or (risk!="strap" and p.level(SKILL[risk])>=2)
func options(o:WObj)->Array:
	var p:=G.player; var t:=G.inter; var L:=[]
	if not o.st.locked:
		L.append(t.a(tr("Search %s")%tr(o.title()),t.near(o,func(): G.open_box(o))))
		return L
	var risk:String=o.st.risk
	var safe:=can_bypass(risk,p)
	if safe: L.append(t.a(tr(ACTIONS[risk]),t.near(o,begin.bind(o,true))))
	if risk!="free":
		L.append(t.a(tr(FORCE[risk]),t.near(o,begin.bind(o,false))))
		if not safe: L.append(t.a(tr(ACTIONS[risk]),Callable(),false,tr(DETAILS[risk])))
	return L
func begin(o:WObj,careful:bool)->void:
	if not G.player.can_touch(o): return
	if not o.st.locked: G.open_box(o); return
	var risk:String=o.st.risk
	if careful and not can_bypass(risk,G.player): return
	var seconds:=.72 if risk=="free" else (2.1 if careful else (5.0 if risk=="strap" else 1.5))
	var label:=tr(ACTIONS[risk] if careful else FORCE[risk])
	G.player.start(label,seconds,_finished.bind(o,careful),{"at":o.pos(),"clip":"interact","snd":"rummage","noise":1.8 if careful else 5.0})
func _finished(o:WObj,careful:bool)->void:
	if not G.player.can_touch(o): return
	if G.client():
		G.net.send(1,["unseal",o.id,careful]); return
	unseal(o,careful); receive(o)
func unseal(o:WObj,careful:bool)->void:
	if not o.st.locked: return
	o.st.locked=false; o.st.opened_at=G.time
	var risk:String=o.st.risk
	if not careful and risk=="bell":
		G.sim.alarms.append({"x":o.x,"z":o.y,"l":o.l,"t":12,"r":48.0,"snd":"house_alarm_loop"})
		G.noise(o.x,o.y,o.l,48.0,"alarm")
		G.distant("A building alarm echoes from the %s.",o.x,o.y)
	elif not careful and risk=="pry":
		G.sfx.at("wood_break",o.x,o.y,o.l,0); G.noise(o.x,o.y,o.l,24.0,"forced latch")
	else: G.noise(o.x,o.y,o.l,2.0,"latch")
	G.sim.note("Opened "+str(o.st.trail))
	if G.online(): G.net._chk("o%d"%o.id)
func receive(o:WObj)->void:
	var p:=G.player
	if not p.can_touch(o) or o.st.locked: return
	var key:String=o.st.trail
	reveal(key,false)
	var flag:="found/"+key
	if not p.known.has(flag):
		p.known[flag]=true; p.stats["finds"]=int(p.stats.get("finds",0))+1
		p.gain(table[key][7],18.0)
		if p.stats.finds==1: G.achieve("Found the first cache")
		if p.stats.finds==6: G.achieve("Keeping the county alive")
		var next_key:=""
		var story:=_story()
		if story and key in ["porch",story[2],story[3]]:
			var chain:=["porch",story[2],story[3]]
			for lead in chain:
				if not completed(lead):
					next_key=lead; reveal(lead,false); break
			G.say(tr(story[9 if next_key=="" else 6+chain.find(next_key)]),"radio")
		if next_key=="": next_key=discover_next(key)
		if current()==key:
			var service_key:=key
			if story and key in ["porch",story[2],story[3]] and completed("porch") and completed(story[2]) and completed(story[3]): service_key=story[3]
			if SERVICE.has(service_key) and stations.has(SERVICE[service_key]) and not G.sim.restored.has(SERVICE[service_key]): pin("@"+SERVICE[service_key])
			elif next_key!="": pin(next_key)
			else: advance()
		version+=1
	G.ui.open_box(G.box_of(o),title(key),o)
func advance()->void:
	for k in G.player.known.trails:
		if not completed(k): pin(k); return
	pin("")
func tick()->void:
	if G.player==null or G.over or G.sleeping: return
	var p:=G.player
	if not p.known.has("trails"): bind_player()
	if keyed_car and p.known.has("parked") and (p.car==keyed_car or Vector2(p.x-keyed_car.x,p.z-keyed_car.z).length()<5.5):
		p.known.parked=Vector2(keyed_car.x,keyed_car.z)
		if p.car==keyed_car and current()=="vehicle": advance()
	var cell:=Grid.ci(int(p.x),int(p.z),p.l)
	if cell!=last_cell:
		last_cell=cell
		var bid:=G.g.bld[cell%Grid.N]
		if bid>0 and not p.explored.has(bid):
			p.explored[bid]=true
			if p.explored.size() in [10,25,50]: G.achieve("Explorer: %d buildings"%p.explored.size())
			if p.explored.size()%4==0: discover_next("")
			version+=1
		if by_building.has(bid): reveal(by_building[bid])
		if current()=="waypoint" and target("waypoint").distance_to(Vector2(p.x,p.z))<1.6: pin("")
	if display_time>G.real: return
	display_time=G.real+.8
	var cycle:=floori(G.time/180.0)
	if cycle!=last_radio and G.hears_radio() and cycle!=int(p.known.get("radio_cycle",-1)):
		last_radio=cycle; p.known.radio_cycle=cycle; discover_next("")

## Roadside stories are off the marked routes. Their loose items are ordinary
## ground stacks and their notes point at one of this seed's real supply cases.
const ROADS:=[
	["medic","Abandoned triage","We ran out of room in the ambulance. The red case went with the second team.","firstaidkit,bandage*2,towel"],
	["wire","Utility crew","Power is intermittent. Two good coils are still in their service chest.","toolbox,wire*2,gloves"],
	["garden","Last delivery","If the truck never comes, save some seed for spring. We moved the rest indoors.","plasticbag,seed_carrot*3,apple"],
	["camp","Gone fishing","Meet us where the road turns to dirt. The rods are stowed in a blue roll.","bucket,bait*3,twigs*4"],
	["pantry","Unfinished picnic","We missed the last bus. I packed the tins in a box, just like you asked.","peaches,waterbottle,chips"],
	["fuel","Dry tank","The fuel gauge lied. We left the can and spare seals with the unloading crew.","wrench,scrapmetal*2,ducttape"],
	["roof","Evacuation pile","Three of us made it out. My tools and dry clothes are still in the green pack.","duffel,rag*2,boots"],
	["radio","Broken receiver","The signal went quiet before sunset. If you find the kit, try 91.4 again.","battery*2,electronics*2,flashlight"]
]
var roadside:={}
func scatter_roads()->void:
	var rng:=RandomNumberGenerator.new(); rng.seed=hash([int(G.cfg.seed),"layby"])
	var choices:=G.cars.L.duplicate()
	for j in range(choices.size()-1,0,-1):
		var v:=rng.randi_range(0,j); var tmp=choices[v]; choices[v]=choices[j]; choices[j]=tmp
	var used:=[]
	for id in ROADS.size():
		for car in choices:
			if car==keyed_car or car.type=="firetruck": continue
			var origin:=Vector2(car.x,car.z)
			if used.any(func(p): return p.distance_to(origin)<22.): continue
			if origin.distance_to(Vector2(G.player.x,G.player.z))<12.: continue
			var on_ground:=G.cars.door_spot(car)
			if not on_ground.is_finite(): continue
			var x:=int(on_ground.x); var y:=int(on_ground.y); var cell:=Grid.ci(x,y)
			if G.g.bld[cell]>0 or G.ground.has(cell) or G.g.at.has(cell) or not G.nav.star.has_point(cell): continue
			var loot:=ItemBox.new("ground",500); loot.name="Ground"
			G.ground[cell]=loot
			var note:=Item.make("note"); note.text="road:"+str(id); loot.add(note)
			var row:Array=ROADS[id]
			for spec in row[3].split(",",false): _put(loot,spec,rng)
			G.ground_changed(cell); roadside[cell]=id; used.append(origin)
			if id in [0,1,5]:
				var direction:=Vector2(sin(car.yaw),cos(car.yaw))
				for dist in [2.,3.5]:
					var pt:Vector2=on_ground+direction*dist
					if not Grid.inside(int(pt.x),int(pt.y)): continue
					var index:=Grid.ci(int(pt.x),int(pt.y))
					if not G.g.at.has(index) and not G.g.solid[index] and G.g.bld[index]==0 and G.g.terr[index] in [4,5,8]:
						G.g.add_obj("cone",int(pt.x),int(pt.y),0,0,true)
			if id==0 or id==6: G.view_fx.stain(on_ground.x+.35,.0,on_ground.y+.2,.32)
			break
func pile_label(cell:int)->String:
	return tr(ROADS[roadside[cell]][1]) if roadside.has(cell) else tr("Ground")
func read_letter(text:String)->String:
	if not text.begins_with("road:"): return ""
	var index:=int(text.get_slice(":",1))
	if index<0 or index>=ROADS.size(): return ""
	var row:Array=ROADS[index]
	if not cases.has(row[0]): return tr(row[2])
	var unlocked:=reveal(row[0])
	if unlocked: pin(row[0])
	return tr(row[2])+"\n\n"+tr("Penciled address")+"\n"+location(cases[row[0]])+"   ·   "+tr("Map")
