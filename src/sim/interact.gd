class_name Interact extends RefCounted
## Builds context actions for anything in the world from its data tags. An action is {t:text, f:Callable, on:bool, why:String}.
var G:Game
func _init(gm:Game)->void: G=gm
func a(t:String,f:Callable,on:=true,why:="")->Dictionary: return {"t":t,"f":f,"on":on,"why":why}
func at(o:WObj)->Vector3: return o.pos()
func near(o:WObj,f:Callable)->Callable:
	return func():
		var p:=G.player
		if p.can_touch(o): f.call(); return
		var best:=Vector2.INF
		var origin:=Vector2(p.x,p.z)
		for cell in o.cells():
			var c:=Grid.cell_of(cell); var q:=Vector2(c.x+.5,c.y+.5)
			if origin.distance_squared_to(q)<origin.distance_squared_to(best): best=q
		p.goto_do(best.x,best.y,o.l,1.72,func():
			if p.can_touch(o): f.call()
		)
func act(o:WObj,label:String,sec:float,f:Callable,op:={})->Callable:
	op.at=o.pos(); op.object=o; return near(o,func(): G.player.start(tr(label),sec,f,op))
const AID:=[["waterbottle",1],["beans",2],["battery",2]]
func request_text(tent:WObj)->String:
	var level:=int(tent.st.relief)
	if level>=3: return tr("Relay online · Supply routes shared")
	var need:Array=AID[level]
	return tr("Supply run · %s ×%d")%[tr(DB.items[need[0]].name),need[1]]
func _aid(tent:WObj,level:int)->void:
	if G.client() or not G.player.can_touch(tent) or tent.st.relief!=level or level>=3: return
	var p:=G.player; var need:Array=AID[level]; var left:int=need[1]
	var list:=[]
	for bag in p.carried():
		for it in bag.items:
			if it.id!=need[0] or it.stage()==2: continue
			if level==0 and (it.water<.5 or it.taint>.25): continue
			var qty:=mini(it.n,left); list.append([bag,it,qty]); left-=qty
			if left<=0: break
		if left<=0: break
	if left>0: G.say(tr("Bring clean bottled water or the listed supplies."),"warn"); return
	for row in list: row[0].take(row[1],row[2])
	tent.st.relief+=1
	for n in G.npcs.L:
		if n.quest.get("camp",-1)==tent.id: n.trust+=8; n.morale=minf(n.morale+15,100)
	p.gain("foraging",10.); G.trails.version+=1; G.ui_dirty=true
	if level==2:
		G.trails.discover_next(""); G.achieve("A voice in the woods"); p.give(Item.make("radio"))
	G.say(request_text(tent),"good")
	if G.online(): G.net._chk("o%d"%tent.id)
func obj(o:WObj)->Array:
	if o.has("field"): return G.trails.options(o)
	if o.has("machine"): return [a(tr("Manage production"),near(o,WorldSim.Industry.panel.bind(G,o)))]
	var L:=[]; var p:=G.player; var d:=o.d(); var s:=o.st
	if o.st.has("camp"):
		var level:=int(o.st.relief)
		L.append(a(tr("Residents %d · Defences %d/8")%[o.st.get("residents",0),o.st.get("fortified",0)],Callable(),false))
		L.append(a(tr("Leave planks and nails in the tent for construction."),Callable(),false))
		L.append(a(request_text(o),act(o,"Deliver supplies",2,_aid.bind(o,level),{"clip":"interact","snd":"cloth"}),level<3 and not G.client()))
	if o.has("bullseye"):
		L.append(a(tr("Range record"),near(o,func(): G.say(tr("Hits %d   ·   Longest %.1f m   ·   Practice from 3 m away")%[int(p.known.get("hits",0)),float(p.known.get("best_range",0.))],"good"))))
	if o.has("cont"):
		if s.get("locked",false): L.append(a(tr("Pry open"),act(o,"Prying",8,func(): s.locked=false; G.open_box(o),{"snd":"metal_hit","noise":15,"xp":["mechanics",8]}),p.tool("crowbar")!=null,tr("Needs a crowbar")))
		else: L.append(a(tr("Open %s")%tr(o.title()),near(o,func(): G.open_box(o))))
	if o.has("light") and not o.has("street") or o.has("tv"): L.append(a(tr("Turn off") if s.get("on",false) else tr("Turn on"),near(o,func(): s.on=not s.get("on",false); G.sfx.at("switch",o.x,o.y,o.l,-8); G.windows_lit(o)),G.sim.powered(o) or s.get("on",false),tr("No power")))
	if o.has("water") or o.has("well"):
		var w:=G.water_in(o); var tn:=G.taint_in(o)
		L.append(a(tr("Drink")+(tr(" (tainted)") if tn>.25 else ""),act(o,"Drinking",2,func(): G.drink(G.draw_water(o,.6),tn),{"clip":"consume","snd":"drink","noise":2}),w>.05,tr("No water")))
		L.append(a(tr("Fill containers"),act(o,"Filling",4,func(): G.fill_all(o),{"snd":"water_loop","noise":4,"every":4.0}),w>.05 and p.find(func(i): return i.cat()=="water" and i.water<float(i.g("cap"))-.05)!=null,tr("No water or no empty container")))
		L.append(a(tr("Wash"),act(o,"Washing",5,func(): G.draw_water(o,2.0); p.body.dirt=maxf(0,p.body.dirt-(75 if p.tool("soap") else 45)); p.body.wet=minf(100,p.body.wet+12); p.wear(p.tool("soap"),1); G.wash_clothes(),{"snd":"splash","noise":4}),w>1.0,tr("Not enough water")))
		if o.has("collect"): L.append(a(tr("Empty"),act(o,"Emptying",2,func(): s.water=0.0),w>.05))
	if o.has("stove"):
		if o.has("fire"):
			L.append(a(tr("Add fuel"),act(o,"Adding fuel",2,func(): _fuel(o)),_burnable()!=null,tr("Nothing to burn")))
			if s.get("lit",false): L.append(a(tr("Put out"),act(o,"Smothering",2,func(): s.lit=false)))
			else: L.append(a(tr("Light it"),act(o,"Lighting",3,_light.bind(o),{"snd":"cloth"}),float(s.get("fuel",0))>0 and p.tool("fire")!=null,tr("Needs fuel and a lighter or matches")))
		L.append(a(tr("Cook..."),near(o,func(): G.ui.open("craft","Cooking"))))
	if o.has("bench"): L.append(a(tr("Craft here..."),near(o,func(): G.ui.open("craft",""))))
	if o.has("sleep"):
		var can_bind:bool=o.def!="sofa" and (G.online() or int(G.cfg.permadeath)==0)
		L.append(a(tr("Sleep and set respawn" if can_bind else "Sleep"),near(o,func(): G.sleep(o)),p.body.fatigue>18 or p.body.hp<75,tr("Not tired")))
		if can_bind:
			var chosen:bool=G.rest_site()==o
			L.append(a(tr("Clear respawn point" if chosen else "Set respawn point"),near(o,func(): G.set_rest(null if chosen else o))))
	if o.has("sit") or o.has("sleep"): L.append(a(tr("Rest"),near(o,func(): p.resting=o)))
	if o.has("gen"): _gen(o,L)
	if o.has("bank"):
		L.append(a(tr("Charge: %.1f / %.0f kWh")%[float(s.get("kwh",0)),G.sim.bank_capacity(o)],Callable(),false))
		L.append(a(tr("Replace battery · %d%%")%roundi(float(s.get("health_cell",1.))*100.),act(o,"Repairing",4,func():
			var cell:=p.find(func(i): return i.id=="carbattery")
			if cell and s.get("health_cell",1.)<.98:
				p.remove(cell); s.health_cell=1.; G.sim._nets(0.)
		,{"clip":"fix","snd":"tools"}),s.get("health_cell",1.)<.98 and p.count("carbattery")>0,tr("Needs a car battery")))
	if o.has("farm"): _plot(o,L)
	if o.has("trap"):
		if s.has("catch"): L.append(a(tr("Collect catch"),act(o,"Collecting",3,func(): s.erase("catch"); p.give(Item.make("game")); p.gain("foraging",14))))
		else: L.append(a(tr("Set and waiting. Traps work best near trees."),Callable(),false))
	if o.has("coop"):
		var box:=G.box_of(o)
		var eggs:=box.count("eggs")
		L.append(a(tr("Feed hens · %d rations")%int(ceilf(float(s.get("ration",0)))),act(o,"Feeding",2,_feed.bind(o)),_feed_item()!=null,tr("Needs feed, wheat or corn")))
		L.append(a(tr("Gather eggs ×%d")%eggs,act(o,"Collecting",2,_eggs.bind(o)),eggs>0,tr("Fed hens lay in the morning.")))
		L.append(a(tr("Hens: %d, health %d%%")%[int(s.get("hens",0)),int(s.get("health",80))],Callable(),false))
		if p.count("hen")>0: L.append(a(tr("Put hen inside"),act(o,"Settling hen",2,func(): p.remove(p.find(func(i): return i.id=="hen")); s.hens=int(s.get("hens",0))+1,{"xp":["animal",6]}),int(s.get("hens",0))<8))
		if int(s.get("hens",0))>0: L.append(a(tr("Take a hen"),act(o,"Catching hen",4,func(): s.hens-=1; p.give(Item.make("hen")),{"xp":["animal",4]})))
	if o.has("smoker"): L.append(a(tr("Raw meat hung here dries in about nine hours."),Callable(),false))
	if o.has("gym"): L.append(a(tr("Lift weights"),act(o,"Training",14,func(): p.gain("strength",16); p.body.stamina=maxf(0,p.body.stamina-45); p.body.fatigue+=4,{"clip":"push","work":1.0}),p.body.stamina>45,tr("Too tired")))
	if o.has("fun"): L.append(a(tr("Play"),act(o,"Playing",10,func(): p.body.bored=maxf(0,p.body.bored-40); p.body.morale=minf(100,p.body.morale+6),{"noise":18,"snd":"page"})))
	if o.has("pump"):
		var ok:=G.sim.powered(o) and float(s.get("gas",60.0))>0; L.append(a(tr("Fill gas cans (%.0f L left)")%float(s.get("gas",60.0)),act(o,"Pumping",6,func(): _pump(o),{"snd":"water_loop","every":4.0,"noise":9}),ok and p.find(func(i): return i.has("gas") and i.gas<9.9)!=null,tr("Needs power, fuel and a gas can")))
	if o.has("radiobase"):
		L.append(a(tr("Turn off") if s.get("on",false) else tr("Turn on"),near(o,func(): s.on=not s.get("on",false)),G.sim.powered(o),tr("No power")))
		L.append(a(tr("Call for survivors"),act(o,"Broadcasting",10,func(): _broadcast(),{"clip":"talk","noise":6,"xp":["electrical",8]}),G.sim.powered(o) and G.home!=null and G.time-G.last_call>1440,tr("Needs power, a settlement, and a day between calls")))
	if o.has("board"): L.append(a(tr("Manage settlement"),near(o,func(): G.set_home(o); G.ui.open("settle"))))
	if o.has("station"): _station(o,L)
	if not o.has("landmark") and not o.has("street") and not o.has("station") and not o.has("farm") and not o.has("thin") and not o.has("pole") and not o.st.has("camp"):
		var stuff:bool=o.cont!=null and o.cont.items.size()>0
		if not stuff: L.append(a(tr("Pick up and move"),act(o,"Lifting",3,func(): G.lift(o),{"snd":"wood_hit","noise":6,"work":.7}),G.build==null))
		if o.has("mat"): L.append(a(tr("Dismantle"),act(o,"Dismantling",6,func(): _dismantle(o),{"snd":"hammer","noise":13,"clip":"fix","full":true,"xp":["mechanics" if o.has("power") else "carpentry",6]}),p.tool("hammer")!=null or p.tool("screwdriver")!=null or p.tool("crowbar")!=null,tr("Needs a hammer, screwdriver or crowbar")))
	elif o.has("farm"): L.append(a(tr("Remove plot"),act(o,"Digging",3,func(): G.g.remove_obj(o))))
	return L
func _feed_item()->Item:
	return G.player.find(func(i): return i.id in ["animalfeed","wheat","corn"] and i.stage()<2)
func _feed(o:WObj)->void:
	var item:=_feed_item()
	if not item: return
	o.st.ration=float(o.st.get("ration",0))+(4. if item.id=="animalfeed" else 1.)
	G.player.remove(item,1); G.player.gain("animal",3); G.ui_dirty=true
func _eggs(o:WObj)->void:
	var box:=G.box_of(o)
	for item in box.items.duplicate():
		if item.id=="eggs": G.player.give(box.take(item)); G.player.gain("animal",1)
func _burnable()->Item: return G.player.find(func(i): return i.has("fuel"))
func _fuel(o:WObj)->void:
	var i:=_burnable()
	if i: o.st.fuel=float(o.st.get("fuel",0))+float(i.g("fuel")); G.player.remove(i,1)
func _pump(o:WObj)->void:
	for b in G.player.carried(): for i in b.items: if i.has("gas"): var t:=minf(10.0-i.gas,float(o.st.get("gas",60.0))); i.gas+=t; o.st.gas=float(o.st.get("gas",60.0))-t
func _broadcast()->void:
	G.last_call=G.time; G.sim.note("broadcast"); G.say(tr("You read out your location and wait. Someone may come."),"good")
	for q in (2 if G.sim.restored.has("radio") else 1): var an:=randf()*TAU; var c:=G.free_near(clampf(G.home.x+cos(an)*48,8,Grid.W-10),clampf(G.home.y+sin(an)*48,8,Grid.H-10)); if c!=Vector2.ZERO: var n:=G.npcs.spawn(c.x,c.y,false); if n: n.trust=35; G.npcs.go(n,G.home.x,G.home.y,0,"arrive")
	G.noise(G.home.x,G.home.y,0,20,"broadcast")
func _dismantle(o:WObj)->void:
	var sk:=G.player.level("mechanics" if o.has("power") else "carpentry")
	for m in str(o.g("mat")).split(","):
		var id:=m.get_slice("*",0); var n:=0
		for q in int(m.get_slice("*",1)): if randf()<.45+sk*.06: n+=1
		if n>0: G.drop(Item.make(id,n),o.x,o.y,o.l)
	if o.cont: for i in o.cont.items: G.drop(i,o.x,o.y,o.l)
	if randf()<.6: G.drop(Item.make("nails",randi_range(2,6)),o.x,o.y,o.l)
	G.g.remove_obj(o)
func _gen(o:WObj,L:Array)->void:
	var p:=G.player; var s:=o.st; var know:=p.recipes.has("generator") or p.level("electrical")>=3
	L.append(a(tr("Fuel %.1f L, condition %d%%")%[float(s.get("fuel",0)),int(float(s.get("cond",1))*100)],Callable(),false))
	if s.get("on",false): L.append(a(tr("Shut down"),act(o,"Shutting down",1,func(): s.on=false; G.sim._nets(0))))
	else: L.append(a(tr("Start"),act(o,"Pulling the cord",3,func(): s.on=true; G.sim._nets(0),{"snd":"engine_loop","noise":20,"xp":["electrical",3]}),know and float(s.get("fuel",0))>0 and float(s.get("cond",1))>.06,tr("Needs fuel, and a manual or Electrical 3")))
	L.append(a(tr("Refuel"),act(o,"Refuelling",3,func(): _pour(s),{"snd":"water_loop","every":3.0}),p.find(func(i): return i.has("gas") and i.gas>0)!=null,tr("Needs a gas can with fuel")))
	L.append(a(tr("Repair"),act(o,"Repairing",7,func(): p.remove(p.find(func(i): return i.id in ["scrapmetal","electronics"]),1); s.cond=minf(1,float(s.get("cond",1))+.12+p.level("electrical")*.03),{"clip":"fix","full":true,"snd":"tools","noise":8,"xp":["electrical",12]}),p.count("scrapmetal")+p.count("electronics")>0 and p.tool("wrench")!=null and float(s.get("cond",1))<.95 and not s.get("on",false),tr("Needs a wrench and scrap, and the engine stopped")))
func _pour(s:Dictionary)->void:
	var i:=G.player.find(func(q): return q.has("gas") and q.gas>0)
	if i: var t:=minf(i.gas,20.0-float(s.get("fuel",0))); s.fuel=float(s.get("fuel",0))+t; i.gas-=t
func _plot(o:WObj,L:Array)->void:
	var p:=G.player; var s:=o.st
	L.append(a(tr("Soil moisture %d%%")%int(float(s.get("moist",40))),Callable(),false))
	if s.has("crop"):
		var hp:=float(s.get("health",100)); L.append(a(tr("%s: growth %d%%, health %d%%")%[tr(str(s.crop).capitalize()),int(float(s.stage)/4.0*100),int(hp)],Callable(),false))
		if hp<=0: L.append(a(tr("Clear dead plant"),act(o,"Clearing",3,func(): s.erase("crop"); G.view.refresh_obj(o))))
		elif float(s.stage)>=4: L.append(a(tr("Harvest"),act(o,"Harvesting",4,func(): _harvest(o),{"clip":"harvest","full":true,"xp":["farming",16]})))
		L.append(a(tr("Fertilise"),act(o,"Fertilising",3,func(): s.fert=1.0; p.remove(p.find(func(i): return i.id=="fertilizer"),1)),p.count("fertilizer")>0 and float(s.get("fert",0))<1,tr("Needs fertilizer")))
	else:
		for k in WorldSim.CROPS: if p.count("seed_"+k)>0: var c:Array=WorldSim.CROPS[k]; L.append(a(tr("Plant %s")%tr(k.capitalize())+("" if G.sim.base_temp()>c[1] else tr(" (too cold this season)")),act(o,"Planting",4,_sow.bind(o,k),{"clip":"plant","full":true,"xp":["farming",6]})))
	L.append(a(tr("Water"),act(o,"Watering",3,func(): _irrigate(o),{"clip":"watering","full":true,"snd":"splash","noise":3,"xp":["farming",2]}),p.find(func(i): return i.cat()=="water" and i.water>.4)!=null and float(s.get("moist",40))<90,tr("Needs water in a container")))
func _sow(o:WObj,k:String)->void:
	var p:=G.player; p.remove(p.find(func(i): return i.id=="seed_"+k),1); o.st.crop=k; o.st.stage=0.0; o.st.health=100.0; o.st.ripe=0; G.view.refresh_obj(o)
func _irrigate(o:WObj)->void:
	var i:=G.player.find(func(q): return q.tag("watering") and q.water>.4)
	if i==null: i=G.player.find(func(q): return q.cat()=="water" and q.water>.4)
	if i: var t:=minf(i.water,1.5); i.water-=t; o.st.moist=minf(100,float(o.st.get("moist",40))+t*30); G.view.refresh_obj(o)
func _harvest(o:WObj)->void:
	var p:=G.player; var c:Array=WorldSim.CROPS[o.st.crop]; var n:=1+int(c[4]*(float(o.st.health)*.007+.3)*(1.0+p.level("farming")*.08)*(1.25 if o.st.get("fert",0)>0 else 1.0))
	for q in n: G.drop(Item.make(c[3]),o.x,o.y,o.l)
	G.drop(Item.make("seed_"+o.st.crop,randi_range(1,3)),o.x,o.y,o.l); p.stats.harvest+=n; G.achieve("First harvest"); o.st.erase("crop"); o.st.fert=0.0; G.view.refresh_obj(o)
func _station(o:WObj,L:Array)->void:
	var k:=str(o.g("station")); var P:Array=WorldSim.PROJECT[k]; var p:=G.player
	if G.sim.restored.has(k): L.append(a(tr("%s: restored and running")%tr(P[0]),Callable(),false)); return
	L.append(a(tr(P[0]),Callable(),false)); var have:Dictionary=G.sim.progress.get(k,{}); var can:=false
	for i in P[1]: var h:=int(have.get(i,0)); L.append(a("   %s %d / %d"%[tr(DB.items[i].name),h,P[1][i]],Callable(),false)); if h<P[1][i] and p.count(i)>0: can=true
	L.append(a(tr("Install parts"),act(o,"Installing",8,func(): _install(k),{"clip":"fix","full":true,"snd":"tools","noise":12,"xp":[P[2],20]}),can,tr("Carry the listed parts here")))
	var extra:=k=="water" and not (G.sim.grid_on() or G.sim.powered(o)) or k=="radio" and not G.sim.powered(o)
	L.append(a(tr("Bring back online"),act(o,"Restarting",20,func(): _restore(k),{"clip":"fix","full":true,"snd":"tools","noise":24,"xp":[P[2],120]}),G.sim.restore_ready(k) and p.level(P[2])>=P[3] and not extra,tr("Needs all parts, %s %d%s")%[tr(P[2].capitalize()),P[3],tr(" and electrical power") if k in ["water","radio"] else ""]))
func _install(k:String)->void:
	if not G.sim.progress.has(k): G.sim.progress[k]={}
	var h:Dictionary=G.sim.progress[k]; var W:Dictionary=WorldSim.PROJECT[k][1]
	for i in W:
		while int(h.get(i,0))<int(W[i]) and G.player.count(i)>0: G.player.remove(G.player.find(func(q): return q.id==i),1); h[i]=int(h.get(i,0))+1
func _restore(k:String)->void:
	G.sim.restored[k]=true; G.sim.note("restored "+k); G.achieve({"power":"The county lights up","water":"The taps run again","radio":"A voice on the air","fuel":"Fuel for the county"}[k]); G.player.body.morale=100
	G.say(tr({"power":"The transformers hum. All over town, windows light up.","water":"Pressure climbs. The mains are live again.","radio":"Valley Radio 91.4 is back on the air. People will hear you.","fuel":"The depot valves open. Pumps across the county can be refilled."}[k]),"good"); G.noise(G.player.x,G.player.z,0,60,"machinery")
	if k=="fuel": for o in G.sim.all("pump"): o.st.gas=400.0
# ---- edges ------------------------------------------------------------------------------------------------------
func edge(k:int)->Array:
	var L:=[]; var g:=G.g; var kd:=g.kind(k); var p:=G.player; var c:=Grid.cell_of(k>>1); var w:=k&1; var mx:=c.x+(.0 if w else .5); var mz:=c.y+(.5 if w else .0)
	if not kd in [Grid.DOOR,Grid.WINDOW,Grid.GARAGE,Grid.GATE,Grid.LOWFENCE,Grid.FENCE] and not (kd==Grid.WALL and g.edges.has(k)): return L
	var r:=g.rec(k); var go:=func(f:Callable)->Callable: return func(): p.goto_do(mx,mz,c.z,1.15,f,k)
	var job:=func(t:String,s:float,f:Callable,o:={})->Callable: o.at=Vector3(mx,0,mz); o.edge=k; return go.call(func(): p.start(tr(t),s,f,o))
	var inside:=g.roofed[Grid.ci(int(p.x),int(p.z),p.l)]==1
	if kd in [Grid.DOOR,Grid.GARAGE,Grid.GATE] and not r.broken:
		if int(r.plank)==0:
			if r.lock and not inside: 
				L.append(a(tr("Locked"),Callable(),false)); L.append(a(tr("Pry open"),job.call("Prying",7,func(): _pry(k),{"snd":"metal_hit","noise":16,"xp":["mechanics",6]}),p.tool("crowbar")!=null,tr("Needs a crowbar")))
				L.append(a(tr("Pick the lock"),job.call("Picking",9-p.level("stealth"),_pick.bind(k),{"snd":"lock","noise":2.5,"xp":["stealth",6]}),p.tool("screwdriver")!=null,tr("Needs a screwdriver")))
			else:
				L.append(a(tr("Close") if r.open else tr("Open"),go.call(func(): G.toggle_door(k))))
				if inside or kd!=Grid.DOOR: L.append(a(tr("Unlock") if r.lock else tr("Lock"),go.call(func(): r.lock=not r.lock; G.sfx.at("lock",mx,mz,c.z,-8)),not r.open))
	if kd==Grid.WINDOW:
		var landing_ok:=not g.touches_edge(p.x,p.z,p.l,k) or G.clear_landing(k)
		L.append(a(tr("Climb through"),go.call(func(): G.climb(k)),landing_ok and int(r.plank)==0 and (r.broken or r.open or not r.lock),tr("Blocked") if landing_ok else tr("No safe landing")))
		if not r.broken and not r.lock and int(r.plank)==0:
			L.append(a(tr("Close window") if r.open else tr("Open window"),go.call(func():
				if r.broken or r.lock or int(r.plank)>0: return
				r.open=not r.open; g.refresh_edge(k); G.sfx.at("door_open" if r.open else "door_close",mx,mz,c.z,-14)
				G.noise(mx,mz,c.z,2.8,"window")
			)))
		if not r.broken: L.append(a(tr("Smash window"),go.call(_smash_win.bind(k))))
		L.append(a(tr("Remove curtain") if int(r.curtain)>0 else tr("Hang curtain"),job.call("Curtains",2,func(): _curtain(r); g.refresh_edge(k)),int(r.curtain)>0 or p.count("rag")>=2 or p.count("towel")>0,tr("Needs two rags or a towel")))
		if int(r.curtain)>0: L.append(a(tr("Open curtain") if int(r.curtain)==2 else tr("Draw curtain"),go.call(func(): r.curtain=1 if int(r.curtain)==2 else 2; g.refresh_edge(k))))
	if kd in [Grid.LOWFENCE,Grid.FENCE]: L.append(a(tr("Climb over"),go.call(func(): G.climb(k)),kd==Grid.LOWFENCE or p.level("fitness")+p.level("strength")>=2,tr("Too weak to climb this")))
	if kd in [Grid.DOOR,Grid.WINDOW,Grid.GARAGE]:
		L.append(a(tr("Barricade (%d/4)")%int(r.plank),job.call("Hammering",5,func(): _board(k),{"clip":"interact","snd":"hammer","noise":18,"every":.6,"xp":["carpentry",7]}),int(r.plank)<4 and not r.open and p.tool("hammer")!=null and p.count("plank")>0 and p.count("nails")>=2,tr("Needs a hammer, a plank and 2 nails")))
		if int(r.plank)>0: L.append(a(tr("Remove plank"),job.call("Prying",3,func(): r.plank-=1; p.give(Item.make("plank")); g.refresh_edge(k),{"snd":"wood_hit","noise":10}),p.tool("hammer")!=null or p.tool("crowbar")!=null,tr("Needs a hammer or crowbar")))
	if r.hp<r.max-1 and not r.broken: L.append(a(tr("Repair (%d%%)")%int(r.hp/r.max*100),job.call("Repairing",5,func(): p.remove(p.find(func(i): return i.id=="plank"),1); r.hp=minf(r.max,r.hp+120+p.level("carpentry")*25),{"snd":"hammer","noise":15,"every":.7,"xp":["carpentry",7]}),p.count("plank")>0 and p.tool("hammer")!=null,tr("Needs a hammer and a plank")))
	if r.get("own",false): L.append(a(tr("Demolish"),job.call("Demolishing",6,func(): g.set_edge(k,Grid.NONE); G.drop(Item.make("plank",randi_range(1,2)),c.x,c.y,c.z); G.rooms_changed(c.x,c.y,c.z),{"snd":"wood_break","noise":20}),p.tool("hammer")!=null or p.tool("crowbar")!=null))
	return L
func _light(o:WObj)->void:
	if float(o.st.get("fuel",0))>0: o.st.lit=true; G.player.wear(G.player.tool("fire"),1)
func _smash_win(k:int)->void:
	var p:=G.player; G.hurt_edge(k,99,p.x,p.z); p.hum.act("punch")
	if p.eq.get("primary")==null and randf()<.4: p.body.wound("r_hand",14,.4)
func _pry(k:int)->void:
	var r:=G.g.rec(k); r.hp-=20
	if randf()<.5+G.player.level("strength")*.05: r.lock=false; G.toggle_door(k); G.sfx.at("wood_break",G.player.x,G.player.z,G.player.l,-4)
	else: G.say(tr("It creaks but holds."),"warn")
func _pick(k:int)->void:
	if randf()<.35+G.player.level("stealth")*.1+G.player.level("mechanics")*.05: G.g.rec(k).lock=false; G.toggle_door(k)
	else: G.say(tr("The lock holds."),"warn")
func _curtain(r:Dictionary)->void:
	var p:=G.player
	if int(r.curtain)>0: r.curtain=0; p.give(Item.make("rag",2)); return
	r.curtain=1
	if p.count("rag")>=2: p.remove(p.find(func(i): return i.id=="rag"),2)
	else: p.remove(p.find(func(i): return i.id=="towel"))
func _board(k:int)->void:
	if int(G.g.rec(k).plank)>=4 or G.g.rec(k).open or G.player.count("nails")<2 or G.player.count("plank")==0: return
	var r:=G.g.rec(k); var p:=G.player; p.remove(p.find(func(i): return i.id=="plank"),1); p.remove(p.find(func(i): return i.id=="nails"),2); r.plank+=1; r.hp+=70+p.level("carpentry")*22; r.max=maxf(r.max,r.hp); G.g.refresh_edge(k)
# ---- items ------------------------------------------------------------------------------------------------------
func item(i:Item)->Array:
	var L:=[]; var p:=G.player; var c:=i.cat(); var held:=p.eq.values().has(i)
	if i.id=="ignitionkey": L.append(a(tr("Mark parking spot"),func(): G.trails.learn_car(i); G.ui.open("map")))
	if c=="food":
		if i.has("can") and p.tool("canopener")==null and p.tool("knife")==null: L.append(a(tr("Eat"),Callable(),false,tr("Needs a can opener or knife")))
		else: L.append(a(tr("Drink") if i.has("drink") else tr("Eat"),func(): _eat(i)))
	if c=="water":
		L.append(a(tr("Drink"),func(): p.start(tr("Drinking"),1.6,func(): var t:=minf(i.water,minf(.6,p.body.thirst/90.0+.1)); i.water-=t; G.drink(t,i.taint),{"item":i,"clip":"consume","snd":"drink","noise":2,"keep":true}),i.water>.02,tr("Empty")))
		if i.water>0: L.append(a(tr("Boil water"),func(): p.start(tr("Boiling"),7,func(): i.taint=0.0; G.say(tr("The water is safe to drink."),"good"),{"snd":"boil_loop","noise":3,"every":6.0}),i.taint>0 and G.near_stove(),tr("Needs a working stove or a fire nearby"))); L.append(a(tr("Pour out"),func(): i.water=0.0; i.taint=0.0; G.ui_dirty=true))
		var o:=G.water_near(); if o.size()>0: L.append(a(tr("Fill from water"),func(): p.start(tr("Filling"),3,func(): i.taint=maxf(i.taint,o[1]); i.water=float(i.g("cap")),{"snd":"splash","noise":4})))
	if c=="med": _med(i,L)
	if i.has("slot"): L.append(a(tr("Take off") if held else tr("Wear"),func(): p.unequip(i.g("slot")) if held else p.equip(i)))
	if c in ["melee","gun"] or (c=="tool" and i.has("dur")): L.append(a(tr("Put away") if held else tr("Equip"),func(): p.unequip("primary") if held else p.equip(i,"primary")))
	if c=="gun" and not i.has("bow"): L.append(a(tr("Reload (%d/%d)")%[i.ammo,int(i.g("mag"))],func(): p.equip(i,"primary") if not held else null; p.reload(),p.count(i.g("ammo"))>0,tr("No ammunition"))); 
	if c=="light":
		L.append(a(tr("Put away") if held else tr("Hold"),func(): p.unequip("light") if held else p.equip(i,"light"))); L.append(a(tr("Turn off") if i.on else tr("Turn on"),func(): i.on=not i.on; G.sfx.ui("switch"); p._lights(),i.charge>0,tr("Battery empty")))
		L.append(a(tr("Replace batteries (%d%%)")%int(i.charge*100),func(): p.remove(p.find(func(q): return q.id=="battery"),1); i.charge=1.0; G.ui_dirty=true,p.count("battery")>0 and i.charge<.95,tr("No batteries")))
	if i.has("skill"): var s:=str(i.g("skill")); var ok:=p.level(s)>=int(i.g("lo")) and p.level(s)<int(i.g("hi")); L.append(a(tr("Read"),func(): _read(i),ok and G.lit(),tr("Nothing more to learn, too advanced, or too dark")))
	if i.has("read"): L.append(a(tr("Read"),func(): p.start(tr("Reading"),9,func(): p.body.bored=maxf(0,p.body.bored-float(i.g("mood"))*2.4); p.body.stress=maxf(0,p.body.stress-float(i.g("mood"))*.6); p.remove(i),{"item":i,"clip":"idle","snd":"page","noise":1,"every":3.0,"skip":40}),G.lit(),tr("Too dark")))
	if i.has("recipe"): L.append(a(tr("Study"),func(): p.start(tr("Studying"),8,func(): p.recipes[i.g("recipe")]=true; G.say(tr("You now understand how to run generators."),"good"),{"snd":"page","every":3.0,"noise":1}),not p.recipes.has(i.g("recipe")),tr("Already known")))
	if i.has("map"): L.append(a(tr("Study map"),func(): G.reveal_map(); G.ui.open("map")))
	if i.has("note"): L.append(a(tr("Read"),func(): G.ui.note(i)))
	if i.has("smoke"): L.append(a(tr("Smoke"),func(): p.start(tr("Smoking"),4,func(): p.body.smoke=0; p.body.stress=maxf(0,p.body.stress-16); _dose(i),{"noise":1}),p.tool("fire")!=null,tr("Needs a lighter")))
	if i.has("place"): L.append(a(tr("Place"),func(): G.place_item(i)))
	if i.has("gas") and i.gas>0: L.append(a(tr("Pour out"),func(): i.gas=0.0))
	if i.id=="hen": L.append(a(tr("Butcher"),func(): p.start(tr("Butchering"),5,func(): p.remove(i); p.give(Item.make("chicken")),{"xp":["animal",5]}),p.tool("knife")!=null,tr("Needs a knife")))
	if i.has("bow") and i.cond<.95:
		L.append(a(tr("Restring bow"),func(): p.start(tr("Restring bow"),4,func():
			var string:=p.find(func(row): return row.id=="bowstring")
			if string and p.owns(i): p.remove(string,1); i.cond=minf(1.,i.cond+.46); G.ui_dirty=true
		,{"item":i,"clip":"interact","snd":"cloth","noise":2}),p.count("bowstring")>0,tr("Needs a bowstring")))
	elif c in ["cloth","bag","melee","tool","gun"] and i.cond<.95:
		var t:="needle" if c in ["cloth","bag"] else "screwdriver"; var m:="rag" if c in ["cloth","bag"] else ("ducttape" if c!="gun" else "scrapmetal"); var sk:="tailoring" if t=="needle" else "mechanics"
		L.append(a(tr("Repair (%d%%)")%int(i.cond*100),func(): p.start(tr("Repairing"),6,func(): p.remove(p.find(func(q): return q.id==m),1); i.cond=minf(1,i.cond+.15+p.level(sk)*.04),{"xp":[sk,9],"clip":"interact","snd":"tools" if sk=="mechanics" else "cloth","noise":3}),p.count(m)>0 and (p.tool(t)!=null or m=="ducttape"),tr("Needs %s and %s")%[tr(DB.items[t].name),tr(DB.items[m].name)]))
	if G.ui and not G.workshop.uses.get(i.id,[]).is_empty() and i.stage()<2: L.append(a(tr("Uses"),G.ui.bench.reverse.bind(i.id)))
	if i.box: L.append(a(tr("Open"),func(): G.ui.open_box(i.box,i.title())))
	L.append(a(tr("Drop"),func(): p.remove(i); G.drop(i,int(p.x),int(p.z),p.l)))
	if i.n>1: L.append(a(tr("Split stack"),_split.bind(i)))
	return L
func _split(i:Item)->void:
	var b:=G.box_with(i)
	if b: b.items.append(b.take(i,i.n/2)); G.ui_dirty=true
func _eat(i:Item)->void:
	var p:=G.player; p.start(tr("Drinking") if i.has("drink") else tr("Eating"),2.6,func(): _ate(i),{"item":i,"clip":"consume","snd":"drink" if i.has("drink") else "eat","noise":2.5,"every":.6})
func _ate(i:Item)->void:
	if not G.player.owns(i): return
	var p:=G.player; var b:=p.body; var st:=i.stage(); var f:=minf(1.0,maxf(.25,b.hunger/maxf(1.0,float(i.g("h",0))))) if float(i.g("h",0))>14 and i.n==1 and b.hunger<float(i.g("h",0))*.6 else 1.0
	b.hunger=maxf(0,b.hunger-float(i.g("h",0))*(.6 if st==1 else 1.0)); b.thirst=clampf(b.thirst-float(i.g("t",0)),0,100); b.cal+=float(i.g("c",0)); b.vit=minf(100,b.vit+float(i.g("v",0))); b.protein=minf(100,b.protein+float(i.g("p",0))*.5); b.bored=maxf(0,b.bored-3)
	b.morale=clampf(b.morale+float(i.g("mood",0))*.35-(6 if st==1 else (18 if st==2 else 0)),0,100); b.fatigue=maxf(0,b.fatigue-float(i.g("wake",0))); b.calm+=float(i.g("calm",0)); b.panic=maxf(0,b.panic-float(i.g("calm",0)))
	var risk:=float(i.g("dang",0))*(1.0 if i.has("dang") else 0.0)+(.55 if st==2 else (.05 if st==1 else 0.0)); if i.frozen: b.temp-=.3
	if randf()<risk*(1.0-b.f("belly")): b.sick=minf(100,b.sick+randf_range(22,48)); G.say(tr("That did not taste right."),"warn")
	if i.has("raw") and not i.has("dang"): b.morale=maxf(0,b.morale-6)
	p.stats.meals+=1; p.remove(i)
	if i.has("can"): p.give(Item.make("scrapmetal" if randf()<.4 else "tin"))
func _read(i:Item)->void:
	var p:=G.player; var s:=str(i.g("skill"))
	p.start(tr("Reading %s")%tr(i.d().name),12,func(): p.boost[s]=2.2+float(i.g("hi"))*.12; p.gain(s,Player.need(p.level(s))*.22); G.say(tr("You will learn %s faster now.")%tr(s.capitalize()),"good"),{"item":i,"snd":"page","noise":1,"every":3.0,"skip":90})
func _med(i:Item,L:Array)->void:
	var p:=G.player; var b:=p.body
	if i.has("bandage") or i.has("splint") or i.has("suture") or i.has("disinf"): L.append(a(tr("Treat wounds..."),func(): G.ui.open("health")))
	if i.has("pain"): L.append(a(tr("Take"),func(): b.painkill=1.0; _dose(i)))
	if i.has("antib"): L.append(a(tr("Take"),func(): b.antib=1.0; _dose(i)))
	if i.has("vit"): L.append(a(tr("Take"),func(): b.vit=100; _dose(i)))
	if i.has("calm"): L.append(a(tr("Take"),func(): b.calm=100; b.panic=0; b.stress=maxf(0,b.stress-20); _dose(i)))
func _dose(i:Item)->void:
	i.uses-=1; G.sfx.ui("switch"); G.ui_dirty=true
	if i.uses<=0: G.player.remove(i)
## wound care, shared by self-treatment and treating others: kind = bandage/disinf/suture/splint/off
func treat(part:String,kind:String)->void:
	var p:=G.player; var fa:=p.level("firstaid"); var tm:=4.0-fa*.3; var i:Item=null
	if kind=="off" and p.body.parts[part].dress<=0: return
	if kind=="off": p.body.parts[part].dress=0.0; p.give(Item.make("rag")); G.ui_dirty=true; return
	i=p.find(func(q): return q.has(kind))
	if i==null: return
	var o:={"bandage":["Bandaging",tm,8],"disinf":["Disinfecting",2.5,6],"suture":["Suturing",tm+4,22],"splint":["Splinting",tm+2,16]}[kind] as Array
	p.start(tr(o[0]),o[1],_treated.bind(part,kind,i),{"item":i,"snd":"cloth","noise":2,"xp":["firstaid",o[2]]})
func _treated(part:String,kind:String,i:Item)->void:
	if not G.player.owns(i): return
	var p:=G.player; var w:Dictionary=p.body.parts[part]; var fa:=p.level("firstaid")
	match kind:
		"bandage":
			w.dress=float(i.g("bandage"))*(.75+fa*.05); w.clean=maxf(w.clean,.5+float(i.g("bandage"))*.45)
			if i.has("poultice"): w.germ=maxf(0,w.germ-20)
			p.remove(i,1)
		"disinf": w.clean=1.0; w.germ=maxf(0,w.germ-28); p.body.stress+=4; _dose(i)
		"suture":
			w.stitched=true; w.bleed*=.15; w.cut=maxf(1,w.cut-fa*2.5); p.body.stress+=10; _dose(i)
			if fa<2 and randf()<.4: w.cut+=8; G.say(tr("Your hands shake. That made it worse before better."),"warn")
		"splint": w.splint=true; p.remove(i)
# ---- cars -------------------------------------------------------------------------------------------------------
func car(c)->Array:
	var L:=[]; var p:=G.player; var nm:=tr(c.d().name); var r:float=c.half().z+1.0; var go:=func(f:Callable)->Callable: return func(): p.goto_do(c.x,c.z,0,r,f)
	if G.online() and c.drv>=0 and c.drv!=G.net.slot: # a friend is driving
		return [a(tr("Ride along: %s")%nm,func(): p.car=c; p.rider=true; p.crouch=false; G.sfx.at("door_close",c.x,c.z,0,-4),absf(c.v)<3.0,tr("It is moving too fast"))]
	if c.locked and G.cars.has_key(c):
		L.append(a(tr("Unlock and enter %s")%nm,go.call(func():
			if not G.cars.has_key(c): return
			c.locked=false; p.car=c; p.crouch=false
			G.sfx.at("lock",c.x,c.z,0,-6); G.achieve("A way out")
		)))
	elif c.locked:
		L.append(a(tr("%s (locked)")%nm,Callable(),false)); L.append(a(tr("Smash window"),go.call(_smash_car.bind(c))))
	else:
		L.append(a(tr("Get in: %s")%nm,go.call(func(): p.car=c; p.crouch=false; G.sfx.at("door_close",c.x,c.z,0,-4)))); L.append(a(tr("Open trunk"),go.call(func(): G.ui.open_box(G.cars.box(c),tr("Trunk")))))
	L.append(a(tr("Inspect / Hotwire") if G.cars.needs_key(c) else tr("Inspect and repair"),go.call(func(): G.ui.open("car",c))))
	L.append(a(tr("Refuel (%.0f / %.0f L)")%[c.fuel,float(c.d().tank)],go.call(func(): p.start(tr("Refuelling"),4,_refuel.bind(c),{"snd":"water_loop","every":4.0,"noise":4})),p.find(func(q): return q.has("gas") and q.gas>0)!=null,tr("Needs a gas can with fuel")))
	L.append(a(tr("Siphon fuel"),go.call(func(): p.start(tr("Siphoning"),5,_siphon.bind(c),{"noise":3,"xp":["mechanics",4]})),c.fuel>.2 and p.find(func(q): return q.has("gas") and q.gas<9.9)!=null,tr("Needs an empty gas can and fuel in the tank")))
	if c.d().has("bed"): L.append(a(tr("Sleep inside"),go.call(func(): G.sleep(null)),not c.locked and p.body.fatigue>18))
	var near=null
	for o in G.cars.L: if o!=c and Vector2(o.x-c.x,o.z-c.z).length()<9 and o.towed==null and o.tow==null: near=o
	if c.tow: L.append(a(tr("Unhitch tow"),go.call(func(): c.tow.towed=null; G.cars.park(c.tow); c.tow=null)))
	elif near!=null and c.d().has("tow"): L.append(a(tr("Tow %s")%tr(near.d().name),go.call(func(): p.start(tr("Hitching"),6,func(): c.tow=near; near.towed=c,{"snd":"metal_hit","noise":10,"xp":["mechanics",8]})),p.count("rope")>0,tr("Needs rope")))
	return L
func _refuel(c)->void:
	var i:=G.player.find(func(q): return q.has("gas") and q.gas>0)
	if i: var t:=minf(i.gas,float(c.d().tank)-c.fuel); c.fuel+=t; i.gas-=t
func _siphon(c)->void:
	for b in G.player.carried(): for i in b.items: if i.has("gas"): var t:=minf(10-i.gas,c.fuel); i.gas+=t; c.fuel-=t
func _smash_car(c)->void:
	c.locked=false; c.body-=.06; G.sfx.at("glass",c.x,c.z,0,0); G.noise(c.x,c.z,0,20,"glass")
	if randf()<.35 and c.batt>.2: c.alarm=true; G.sim.alarms.append({"x":c.x,"z":c.z,"l":0,"t":14,"r":55.0,"snd":"alarm_loop","car":c})
func _fit(c,part:String,i:Item)->void:
	var p:=G.player; p.remove(i); c.parts[part]=clampf(.55+p.level("mechanics")*.05+randf()*.1,0,1)
	if part=="battery": c.batt=c.parts.battery
func _patch(c,part:String)->void:
	var p:=G.player; p.remove(p.find(func(q): return q.id=="scrapmetal"),1); var top:=.35+p.level("mechanics")*.065; c.parts[part]=maxf(c.parts[part],minf(top,c.parts[part]+.10+p.level("mechanics")*.02))
func car_fix(c,part:String)->void:
	var p:=G.player; var i:=p.find(func(q): return str(q.g("part",""))==part)
	if i: p.start(tr("Fitting part"),12-p.level("mechanics")*.7,_fit.bind(c,part,i),{"clip":"fix","full":true,"snd":"tools","noise":10,"xp":["mechanics",28]})
	elif p.count("scrapmetal")>0 and part!="battery": p.start(tr("Patching"),9,_patch.bind(c,part),{"clip":"fix","full":true,"snd":"tools","noise":10,"xp":["mechanics",10]})
# ---- people -----------------------------------------------------------------------------------------------------
func npc(n)->Array:
	if G.client(): return [a(n.name,Callable(),false),a(tr("Only the host can deal with survivors"),Callable(),false)]
	var L:=[]; var p:=G.player; var go:=func(f:Callable)->Callable: return func(): p.goto_do(n.x,n.z,n.l,2.2,f)
	L.append(a("%s — %s, %s"%[n.name,tr(G.people.o[n.occ][1]),tr("trust %d")%int(n.trust)],Callable(),false))
	L.append(a(tr("Vigilance %d%%")%roundi(G.npcs.vigilance(n)*100),Callable(),false))
	L.append(a(tr("Talk"),go.call(func(): _talk(n))))
	if not n.quest.get("traded_tip",false) and G.player.known.trails.size()<G.trails.cases.size():
		var trust:bool=n.trust>=12 or n.member
		var can_trade:bool=trust or _ration()!=null
		L.append(a(tr("Ask about supplies") if trust else tr("Trade one ration for a lead"),go.call(func(): _learn(n)),can_trade,tr("Bring sealed food or earn trust.")))
	L.append(a(tr("Trade or give..."),go.call(func():
		if not p.reaches(n.x,n.z,n.l,2.2): return
		n.wait=9.; G.ui.open("trade",n)
	)))
	if n.hp<75: L.append(a(tr("Treat wounds"),go.call(func(): p.start(tr("Bandaging"),5,func(): p.remove(p.find(func(q): return q.has("bandage")),1); n.hp=minf(100,n.hp+30+p.level("firstaid")*5); n.hurt=false; n.trust+=16; G.npcs.say(n,"Thank you. I won't forget this."),{"xp":["firstaid",14],"snd":"cloth"})),p.find(func(q): return q.has("bandage"))!=null,tr("Needs a bandage")))
	if not n.member: L.append(a(tr("Invite to settlement"),go.call(func(): _invite(n)),G.home!=null,tr("Build a Settlement Board first")))
	else:
		for j in Npcs.JOBS: if j!=n.job: L.append(a(tr("Job: %s")%tr(j.capitalize()),func(): n.job=j; n.path=PackedVector3Array(); n.task=""; G.npcs.say(n,"On it.")))
	return L
func _ration()->Item:
	return G.player.find(func(i): return i.cat()=="food" and i.stage()==0 and (i.has("can") or i.id in ["crackers","cereal","chocolate","peanutbutter"]))
func _learn(n)->void:
	var p:=G.player
	if not n.alive() or n.quest.get("traded_tip",false) or not p.reaches(n.x,n.z,n.l,2.2): return
	var needs_food:bool=n.trust<12 and not n.member
	var ration:=_ration()
	if needs_food and ration==null: return
	var suggested:String=G.trails.CAREER.get(n.occ,"")
	if not G.trails.reveal(suggested,false): suggested=G.trails.discover_next("")
	if suggested.is_empty(): G.say(tr("No new leads."),"warn"); return
	if needs_food:
		n.inv.add(p.remove(ration,1)); n.trust=minf(100,n.trust+8)
	n.quest.traded_tip=true; n.wait=3; G.ui_dirty=true
	G.trails.pin(suggested)
	G.bubble(n,tr("Try %s. I marked the spot.")%G.trails.location(G.trails.cases[suggested]))
	G.say(tr("Map updated · %s")%G.trails.title(suggested),"radio")
func _talk(n)->void:
	var fm:=G.outbreak
	if fm.last_report>=1 and n.quest.get("heard",-1)!=fm.last_report and not n.member:
		n.quest.heard=fm.last_report
		G.bubble(n,fm.location(fm.last_report)+" · "+fm.headline(fm.last_report))
		n.trust+=1; return
	var t:=["If you hear something heavy at night, it's never the wind.","The hardware store still had seed packets when I passed.","Noise carries. I learned that the hard way.","The substation is behind the plant on the south-east side. Somebody could fix it."]
	if n.infected and n.inf>10: t=["I'm fine. Just hot. It's just hot, isn't it?"]
	elif n.hunger>60: t=["I haven't eaten since yesterday."]
	elif n.thirst>60: t=["Do you have any water? Anything."]
	elif n.member and n.morale<35: t=["I don't know how long I can stay here."]
	elif n.mem.size()>0 and randf()<.5: var b:Dictionary=G.g.blds[n.mem.pick_random()]; G.bubble(n,tr("I went through %s. Not much left there.")%tr(b.name)); G.marks.append([b.x+b.w*.5,b.y+b.h*.5,"Searched",3]); n.trust+=1; return
	G.bubble(n,tr(t.pick_random()))
	if G.time-n.quest.get("t",-999)>240: n.quest.t=G.time; n.trust=minf(100,n.trust+4); G.player.body.stress=maxf(0,G.player.body.stress-4); G.player.body.bored=maxf(0,G.player.body.bored-15)
func _invite(n)->void:
	var food:=0
	for o in G.storage(): for i in G.box_of(o).items: if i.cat()=="food" and i.stage()<2: food+=1
	var beds:=0
	for o in G.sim.all("sleep"): if Vector2(o.x-G.home.x,o.y-G.home.y).length()<26: beds+=1
	var v:float=n.trust+minf(food,20)*1.2+(beds-G.npcs.members().size())*7-n.greed*10+(20 if n.hurt else 0)
	if v>34: n.member=true; n.job="scavenge"; n.home=Vector3i(-1,-1,0); G.npcs.say(n,"Alright. I'll pull my weight."); G.achieve("Not alone"); G.sim.note(n.name+" joined")
	elif beds<=G.npcs.members().size(): G.npcs.say(n,"You don't even have a bed to spare.")
	elif food<5: G.npcs.say(n,"You're short on food yourself.")
	else: G.npcs.say(n,"I don't know you well enough yet.")
func corpse(c)->Array: return [a(tr("Search body"),func(): G.player.goto_do(c.x,c.z,c.l,1.4,func(): G.open_corpse(c))),a(tr("Bury"),func(): G.player.goto_do(c.x,c.z,c.l,1.4,func(): G.player.start(tr("Burying"),10,func(): G.zeds.corpses.erase(c); G.player.body.stress=maxf(0,G.player.body.stress-3),{"clip":"fix","full":true,"snd":"dig","noise":7,"work":.8})),G.player.tool("shovel")!=null and c.l==0,tr("Needs a shovel"))]
func ground(x:int,y:int)->Array:
	var L:=[]; var p:=G.player; var t:=G.g.terr[Grid.ci(x,y)]; var go:=func(r:float,f:Callable)->Callable: return func(): p.goto_do(x+.5,y+.5,0,r,f)
	if t==30 and G.g.fl[Grid.ci(x,y)]==0:
		L.append(a(tr("Fish"),go.call(3.2,func(): _fish()),p.tool("rod")!=null and G.sim.snow<.7,tr("Needs a fishing rod and open water"))); L.append(a(tr("Drink (tainted)"),go.call(3.0,func(): p.start(tr("Drinking"),2,func(): G.drink(.6,.6),{"clip":"consume","snd":"drink"})))); L.append(a(tr("Fill containers"),go.call(3.0,func(): p.start(tr("Filling"),4,func(): G.fill_from(.6),{"snd":"splash"})),p.find(func(i): return i.cat()=="water")!=null,tr("No container")))
		L.append(a(tr("Wash"),go.call(3.0,func(): p.start(tr("Washing"),5,func(): p.body.dirt=maxf(0,p.body.dirt-55); p.body.wet=minf(100,p.body.wet+25); G.wash_clothes(),{"snd":"splash"}))))
	elif t<=3 and G.g.bld[Grid.ci(x,y)]==0:
		var remains:bool=float(G.foraged.get(Vector2i(x>>2,y>>2),0.))<.95
		L.append(a(tr("Gather deadwood"),go.call(1.6,func(): _gather(x,y,true)),remains,tr("This patch is picked clean.")))
		L.append(a(tr("Pick up stones"),go.call(1.6,func(): _gather(x,y,false)),remains,tr("This patch is picked clean.")))
		L.append(a(tr("Forage here"),go.call(1.6,func(): _forage(x,y)),remains,tr("This patch is picked clean.")))
	for tr2 in G.view.tree_by.get(Grid.ck(x>>4,y>>4),[]): if tr2[5]>0 and tr2[0]!=3 and Vector2(tr2[1]-x-.5,tr2[2]-y-.5).length()<1.1: L.append(a(tr("Chop down tree"),go.call(1.8,func(): p.start(tr("Chopping"),12-p.level("strength"),func(): G.fell(tr2),{"clip":"chop","full":true,"snd":"chop","noise":24,"every":.95,"work":1.0,"xp":["strength",12]})),p.tool("chop")!=null,tr("Needs an axe"))); break
	return L
func _gather(x:int,y:int,wood:bool)->void:
	var p:=G.player; var k:=Vector2i(x>>2,y>>2)
	p.start(tr("Gather deadwood" if wood else "Pick up stones"),3.2,func():
		var used:float=G.foraged.get(k,0.)
		if used>=.95 or not p.reaches(x+.5,y+.5,0,1.75): return
		G.foraged[k]=used+.5
		if wood:
			p.give(Item.make("branch")); p.give(Item.make("twigs",1+int(G.rng.randf()<.4)))
			G.say(tr("Sturdy branch and twigs · make a spear, bow or arrows"),"good")
		else:
			p.give(Item.make("pebble",2))
			if G.rng.randf()<.28: p.give(Item.make("stone"))
			G.say(tr("Two pebbles · make a knife or throw a distraction"),"good")
		p.gain("foraging",3)
	,{"clip":"harvest","full":true,"noise":2,"snd":"step_grass"})
func _fish()->void:
	var p:=G.player; var b:=p.find(func(i): return i.id=="bait"); p.start(tr("Fishing"),14-p.level("fishing")*.7,_fished.bind(b),{"clip":"idle","skip":40,"snd":"splash","every":6.0,"noise":2})
func _fished(b:Item)->void:
	var p:=G.player; var h:=G.sim.hour()
	if b: p.remove(b,1)
	if randf()<.28+(.14 if G.gen.local_world(p.x,p.z)==2 else .0)+p.level("fishing")*.065+(.22 if b else 0.0)+(.1 if h<9 or h>18 else 0.0)-(.2 if G.sim.season()==3 else 0.0): p.give(Item.make("fishraw")); p.gain("fishing",16); G.say(tr("You land a fish."),"good"); G.achieve("Off the river")
	else: p.gain("fishing",5); G.say(tr("Nothing bites."),"")
	p.wear(p.tool("rod"),1); p.body.bored=maxf(0,p.body.bored-12)
func _forage(x:int,y:int)->void:
	var p:=G.player; p.start(tr("Foraging"),7-p.level("foraging")*.35,_foraged.bind(x,y),{"clip":"harvest","full":true,"snd":"step_grass","noise":4,"skip":12})
func _foraged(x:int,y:int)->void:
	var p:=G.player
	var f:float=G.gen.forest(x,y); var k:=Vector2i(x>>2,y>>2); var used:float=G.foraged.get(k,0.0); G.foraged[k]=used+.34; var got:=0
	for e in [["twigs",.55,0],["branch",.35,0],["stone",.4,0],["berries",.26 if G.sim.season() in [1,2] else .02,0],["mushroom",.22 if G.sim.season()!=3 else 0.0,1],["herbs",.2 if G.sim.season()!=3 else .03,1],["rope",.02,2],["log",.05,0]]:
		if randf()<e[1]*(.45+f*.7+p.level("foraging")*.08)*(1.0-used) and p.level("foraging")>=e[2]: p.give(Item.make(e[0],randi_range(1,3))); got+=1
	p.gain("foraging",4+got*4); G.say(tr("Found %d useful things.")%got if got else tr("This patch is picked clean."),"")
