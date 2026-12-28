class_name WorldSim extends RefCounted
## Slow systems, advanced one game minute at a time: calendar, weather, utilities, spoilage, crops, animals, fires, decay, events.
const YEAR:=48.0      # days; four seasons of twelve
const RANGE:=18.0     # how far a local power source reaches
const CROPS:={"tomato":[8.0,12.0,32.0,"tomato",4],"potato":[7.0,6.0,28.0,"potato",5],"carrot":[6.0,5.0,27.0,"carrot",5],"cabbage":[6.0,4.0,26.0,"cabbage",3],"corn":[9.0,13.0,35.0,"corn",4],"pumpkin":[10.0,11.0,33.0,"pumpkin",2],"wheat":[8.0,5.0,31.0,"wheat",5]}
const PROJECT:={"power":["County Substation",{"transformer":2,"fusebox":3,"wire":16,"electronics":8},"electrical",5],"water":["County Waterworks",{"pumpseal":4,"pipes":8,"scrapmetal":12},"mechanics",4],"radio":["Valley Radio 91.4",{"electronics":8,"wire":10,"fusebox":1},"electrical",3],"fuel":["Fuel Depot",{"pipes":6,"pumpseal":3,"scrapmetal":10},"mechanics",5]}
var G:Game
var rng:=RandomNumberGenerator.new()
var type:="clear"; var left:=300.0; var cloud:=.2; var rain:=0.0; var fog:=0.0; var wind:=.2; var snow:=0.0; var wet:=0.0; var storm:=false; var tnoise:=0.0
var gc:=.2; var gr:=0.0; var gf:=0.0; var gw:=.2
var temp:=15.0
var power_day:=9.0; var water_day:=13.0; var out_till:=-1.0
var restored:={}          # power / water / radio / fuel -> true
var progress:={}          # project -> delivered parts
var special:={}           # tag -> {id:WObj}, objects the sim must visit
var nets:=[]              # {o:[...], live, load, supply, bank, cap}
var over:=0.0
var acc:=0.0; var hr:=0; var tension:=10.0; var cool:=5.0
var log:=[]
var alarms:=[]            # {x,z,l,t,snd,r}
var forecast:=""
var heli:=[]
var was_on:=true
func _init(gm:Game)->void:
	G=gm; rng.seed=hash([int(G.cfg.seed),"seasons"]); G.g.obj_added.connect(track); G.g.obj_removed.connect(_untrack)
func _untrack(o:WObj)->void:
	for k in special: special[k].erase(o.id)
func close()->void:
	if not is_instance_valid(G): return
	if G.g.obj_added.is_connected(track): G.g.obj_added.disconnect(track)
	if G.g.obj_removed.is_connected(_untrack): G.g.obj_removed.disconnect(_untrack)
	special.clear(); alarms.clear(); nets.clear()
func roll()->void:
	var c=G.cfg; power_day=rng.randf_range(5,15)*float(c.power); water_day=rng.randf_range(8,20)*float(c.water)
	if G.outbreak.scheduled:
		if power_day>0: power_day=maxf(power_day,G.outbreak.preparation+1.0)
		if water_day>0: water_day=maxf(water_day,G.outbreak.preparation+2.0)
	for o in G.g.objs.values(): track(o)
func track(o:WObj)->void:
	for t in ["machine","depot","farm","collect","fire","gen","bank","solar","wind","coop","trap","smoker","light","tv","board","cold","station","radiobase","tank","filter","sleep","pump","gym","bullseye"]:
		if o.has(t): if not special.has(t): special[t]={}; special[t][o.id]=o
		if o.has(t): special[t][o.id]=o
func all(t:String)->Array: return special.get(t,{}).values()
func day()->float: return G.time/1440.0
func hour()->float: return fmod(G.time/60.0+8.0,24.0)
func yday()->float: return fmod(float(G.cfg.season)*12.0+day()-float(G.cfg.get("age_days",0))+3.0,YEAR)
func season()->int: return int(yday()/12.0)
func season_name()->String: return ["Spring","Summer","Autumn","Winter"][season()]
func date()->String: var y:=yday(); return tr("%s, day %d")%[tr(season_name()),int(fmod(y,12.0))+1]
func base_temp()->float: return 11.0-G.g.altitude(G.player.x,G.player.z)*.46+float([0.,0.,-1.4,1.6,-5.8][G.gen.local_world(G.player.x,G.player.z)])+15.0*sin((yday()/YEAR-.05)*TAU)
func sun()->float: return clampf(1.0-G.night,0,1)*(1.0-cloud*.65)
func grid_on()->bool: return (day()<power_day or restored.has("power")) and G.time>out_till
func water_on()->bool: return (day()<water_day or restored.has("water")) and (day()<power_day+4.0 or restored.has("power") or grid_on())
func net_of(o:WObj)->Variant:
	for n in nets: for s in n.o: if s.l==o.l or true: if absf(s.x-o.x)<=RANGE and absf(s.y-o.y)<=RANGE: return n
	return null
func powered(o:WObj)->bool:
	if grid_on(): return true
	var n=net_of(o); return n!=null and n.live
func indoor_temp(x:int,y:int,l:int)->float:
	var t:=lerpf(temp,17.0,.38)
	if grid_on(): t=lerpf(temp,20.0,.72)
	return t+heat_at(x+.5,y+.5,l)
func heat_at(x:float,z:float,l:int)->float:
	var h:=0.0
	for o in all("fire"): if o.st.get("lit",false) and float(o.st.get("fuel",0))>0 and o.l==l: var d:=Vector2(o.x+.5-x,o.y+.5-z).length(); if d<9: h=maxf(h,float(o.g("heat",8))*(1.0-d/11.0))
	return h
func note(t:String)->void: log.append([G.time,t]); if log.size()>120: log.pop_front()
# ---- clockwork ------------------------------------------------------------------------------------------------
func wetting()->float:
	# Cold powder sheds from clothing more easily than wet snow or rain.
	return gr if temp>=1. else gr*lerpf(.10,.60,smoothstep(-6.,1.,temp))
const Industry=preload("res://src/sim/industry.gd")
func minute()->void:
	Industry.minute(G)
	left-=1
	if left<=0: _weather()
	gc=lerpf(gc,cloud,.02); gr=lerpf(gr,rain,.05); gf=lerpf(gf,fog,.03); gw=lerpf(gw,wind,.03)
	temp=base_temp()+sin((hour()-9.0)/24.0*TAU)*5.0+tnoise-gr*2.5-gc*1.2
	var is_snow:=temp<1.0
	if rain>.0 and type in ["rain","snow","storm"]:
		if is_snow and type!="snow":
			type="snow"; forecast="Snowfall across the county."; storm=false
		elif not is_snow and type=="snow":
			type="rain"; forecast="Rain for the next several hours."
	if gr>.05 and is_snow: snow=minf(1.0,snow+gr*.0035)
	elif gr>.05: wet=minf(1.0,wet+gr*.03); snow=maxf(0,snow-.004)
	else: wet=maxf(0,wet-.004*(1.0+maxf(0,temp)*.04))
	if temp>1.5: snow=maxf(0,snow-(temp-1.0)*.00035)
	if storm and gr>.4 and rng.randf()<.09: G.thunder(rng.randf())
	for q in range(alarms.size()-1,-1,-1):
		var a:Dictionary=alarms[q]; a.t-=1; G.noise(a.x,a.z,a.l,a.r,"alarm")
		if a.t<=0: alarms.remove_at(q); if a.has("car"): a.car.alarm=false
	if int(G.time)%10==0: G.zeds.migrate(); _nets(10.0/60.0)
	if int(G.time)%60==0: hourly()
	for o in all("fire"):
		if o.st.get("lit",false):
			o.st.fuel=maxf(0,float(o.st.get("fuel",0))-1.0*(1.0 if G.g.roofed[Grid.ci(o.x,o.y,o.l)] else 1.0+gr*3.0))
			if o.st.fuel<=0: o.st.lit=false
	for o in all("collect"): if not is_snow and gr>.03 and not G.g.roofed[Grid.ci(o.x,o.y,o.l)]: o.st.water=minf(float(o.g("collect")),float(o.st.get("water",0))+gr*.16*(2.0 if float(o.g("collect"))>200 else 1.0)); o.st.taint=.12
	for q in range(heli.size()-1,-1,-1): var h=heli[q]; h.x+=h.dx*9; h.z+=h.dz*9; G.noise(h.x,h.z,0,46,"helicopter"); if h.x<-20 or h.x>Grid.W+20 or h.z<-20 or h.z>Grid.H+20: heli.remove_at(q)
func _weather()->void:
	var s:=float(G.cfg.weather); var w:=base_temp()<4.0; tnoise=rng.randf_range(-3,3); storm=false; var p:=rng.randf(); left=rng.randf_range(200,820)
	if type in ["clear","fog"] and p<.42*s: type="cloudy"; cloud=rng.randf_range(.5,.85); rain=0; fog=0; wind=rng.randf_range(.2,.6)
	elif type=="cloudy" and p<.55*s:
		type="snow" if w else ("storm" if rng.randf()<.30*s else "rain"); cloud=.95; rain=clampf(rng.randf_range(.25,.7)*s,0,1); fog=rng.randf()*.2; wind=rng.randf_range(.3,.8); left=rng.randf_range(120,460)
		if type=="storm": storm=true; rain=1.0; wind=1.0; tnoise-=2; if G.outbreak.allow_outages() and rng.randf()<.35*s and grid_on(): outage(rng.randf_range(60,420),"storm")
	elif s>0 and p>1.-clampf((.28 if G.gen.local_world(G.player.x,G.player.z)==2 else .14)*s,0.,.45): type="fog"; fog=rng.randf_range(.45,1.0); cloud=.6; rain=0; wind=.05; left=rng.randf_range(120,330)
	else: type="clear"; cloud=rng.randf()*.25; rain=0; fog=0; wind=rng.randf_range(.1,.5)
	forecast={"clear":"Clear skies expected.","cloudy":"Cloud building, rain possible.","rain":"Rain for the next several hours.","storm":"Severe storm. Stay indoors.","snow":"Snowfall across the county.","fog":"Dense fog. Avoid travel."}[type]; note("weather "+type)
func outage(m:float,why:String)->void: out_till=G.time+m; note("outage "+why); G.radio("Crews report a power interruption across the county.")
# Adapted from LiveWire LW_Physics.lua (MIT, see CREDITS).
func bank_capacity(o:WObj)->float:
	var health:=clampf(o.st.get("health_cell",1.),0.,1.)
	return float(o.g("bank"))*(.4+.6*health) if health>0 else .0
func _nets(h:float)->void:
	var src:=[]
	for t in ["gen","bank","solar","wind"]: for o in all(t): if not o in src: src.append(o)
	var old:=nets; nets=[]
	for o in src:
		var hit=null
		for n in nets: if hit==null: for s in n.o: if absf(s.x-o.x)<=RANGE and absf(s.y-o.y)<=RANGE: hit=n; break
		if hit: hit.o.append(o)
		else: nets.append({"o":[o],"live":false,"load":0.0,"supply":0.0,"bank":0.0,"cap":0.0})
	for n in nets:
		for t in ["cold","light","tv","radiobase","station","machine"]: for o in all(t):
			if o.has("street") or not o.has("power"): continue
			var near:=false
			for s in n.o: if absf(s.x-o.x)<=RANGE and absf(s.y-o.y)<=RANGE: near=true; break
			if near and (o.has("cold") or o.st.get("on",false)): n.load+=float(o.g("power"))
		var gens:=[]
		for s in n.o:
			if s.has("solar"): n.supply+=float(s.g("solar"))*sun()*(1.0-snow*.8)
			if s.has("wind"): n.supply+=float(s.g("wind"))*clampf(gw*1.5,0,1.2)
			if s.has("bank"):
				s.st.health_cell=maxf(.1,float(s.st.get("health_cell",1.))-h*.00012*float(G.cfg.decay))
				n.cap+=bank_capacity(s); n.bank+=minf(bank_capacity(s),float(s.st.get("kwh",0.)))
			if s.has("gen") and s.st.get("on",false):
				if float(s.st.get("fuel",0))<=0 or float(s.st.get("cond",1.0))<=0.05: s.st.on=false; continue
				gens.append(s)
		var need:=maxf(0,n.load-n.supply); var gcap:=gens.size()*3.0; var gsup:=minf(gcap,need+(1.5 if n.bank<n.cap else 0.0)); n.supply+=gsup
		for s in gens:
			s.st.fuel=maxf(0,float(s.st.fuel)-h*(.22+.5*gsup/maxf(1,gcap)*3.0*.33)); s.st.cond=maxf(0,float(s.st.get("cond",1.0))-h*.0022*float(G.cfg.decay))
			if rng.randf()<(1.0-s.st.cond)*.012: s.st.on=false; note("generator stalled")
		n.bank=clampf(n.bank+(n.supply-n.load)*h,0,n.cap); n.live=n.supply>=n.load-.001 and n.supply>0 or n.bank>.01
		for s in n.o: if s.has("bank"): s.st.kwh=n.bank*bank_capacity(s)/maxf(.01,n.cap)
	for o in all("gen"): if o.st.get("on",false): G.noise(o.x+.5,o.y+.5,o.l,21 if G.g.roofed[Grid.ci(o.x,o.y,o.l)] else 26,"generator")
func age_box(b:ItemBox,h:float,t:float,pw:bool)->void:
	var f:=clampf((t+4.0)/24.0,.06,2.0)
	if b.cold>0 and pw: f=.22 if b.cold==1 else 0.0
	for i in b.items:
		if i.box: age_box(i.box,h,t,false)
		if i.cat()!="food" or float(i.g("d",9999))>900: continue
		if b.cold==2 and pw: i.frozen=true
		elif i.frozen and (t>1.0 and not (b.cold==1 and pw)): if rng.randf()<h*.3: i.frozen=false
		if not i.frozen: i.age+=h/24.0*f*float(G.cfg.needs)
func hourly()->void:
	hr+=1; var g=G.g; over=clampf(day()*.013*float(G.cfg.decay)*(1.0 if season()<3 else .8),0,1)
	for o in g.objs.values():
		if o.cont==null: continue
		age_box(o.cont,1.0,indoor_temp(o.x,o.y,o.l) if g.roofed[Grid.ci(o.x,o.y,o.l)] else temp,o.cont.cold>0 and powered(o))
	for c in G.cars.L: if c.trunk: age_box(c.trunk,1.0,temp,false)
	for b in G.player.carried(): age_box(b,1.0,lerpf(temp,20,.4),false)
	for c in G.ground.values(): age_box(c,1.0,temp,false)
	for n in G.npcs.L: age_box(n.inv,1.0,15,false)
	_farm(); _animals(); _decay(); _director()
	if int(hour()) in [6,12,18,22] and forecast!="": G.radio(forecast)
	if grid_on()!=was_on: was_on=grid_on(); G.relight(); G.say(G.tr("The power is back.") if was_on else G.tr("Everything electric goes quiet at once. The power is out."),"good" if was_on else "warn")
func light_grow(o:WObj)->float: return 1.0 if not G.g.roofed[Grid.ci(o.x,o.y,o.l)] else .35
func _farm()->void:
	for o in all("farm"):
		var s:Dictionary=o.st
		if not s.has("moist"): s.moist=40.0
		if gr>.05 and temp>0 and light_grow(o)>.9: s.moist=minf(100,s.moist+gr*14)
		s.moist=maxf(0,s.moist-(.55+maxf(0,temp)*.045))
		if not s.has("crop") or float(s.get("health",100))<=0: continue
		var c:Array=CROPS[s.crop]; var ok:=clampf(1.0-maxf(c[1]-temp,temp-c[2])*.10,0,1); var mo:=clampf(s.moist/38.0,0,1)*(1.0 if s.moist<92 else .7); var old:=int(s.stage)
		if s.stage<4.0: s.stage+=1.0/24.0*(4.0/c[0])*ok*mo*light_grow(o)*(1.0+float(s.get("fert",0))*.3)
		else: s.ripe=float(s.get("ripe",0))+1; if s.ripe>140: s.health-=1.2
		if s.moist<8: s.health-=1.4
		if temp<c[1]-9 and light_grow(o)>.9: s.health-=2.6
		if snow>.4 and light_grow(o)>.9: s.health-=1.5
		if storm and gr>.8 and rng.randf()<.1: s.health-=8
		if rng.randf()<.0016 and s.health>0 and s.stage>1: s.health-=22; note("blight")
		if s.moist>30 and s.health>0: s.health=minf(100,s.health+.5)
		if int(s.stage)!=old or s.health<=0: G.view.refresh_obj(o)
	for o in all("trap"):
		if not o.st.has("catch") and rng.randf()<.035*(1.6 if G.night>.5 else .7)*(1.5 if G.gen.forest(o.x,o.y)>.2 else .25)*(1.0+G.player.level("foraging")*.12): o.st.catch=1; o.st.age=0
func _animals()->void:
	for o in all("coop"):
		var n:=int(o.st.get("hens",0))
		if n<=0: continue
		var fed:=false; var feed=null
		if float(o.st.get("ration",0.))>0.:
			fed=true; o.st.ration=maxf(0.,float(o.st.ration)-float(n)/24.)
		for t in G.near_boxes(o.x,o.y,o.l,9.0): for i in t.items: if i.id in ["animalfeed","wheat","corn"]: feed=[t,i]
		if not fed and feed and rng.randf()<n/24.0*1.2: feed[0].take(feed[1],1)
		fed=fed or feed!=null or (season()!=3 and snow<.1 and rng.randf()<.6)
		o.st.health=clampf(float(o.st.get("health",80))+(1.2 if fed else -1.7)-(1.0 if temp<-6 else 0.0),0,100)
		if o.st.health<=0: o.st.hens=n-1; o.st.health=30; note("hen died")
		var h:=hour()
		if h>=6 and h<13 and fed and rng.randf()<n*.05*(1.0+G.player.level("animal")*.04): var b=G.box_of(o); if b.count("eggs")+b.items.size()<14: b.add(Item.make("eggs"))
		if n>=2 and n<8 and fed and o.st.health>70 and rng.randf()<.008: o.st.hens=n+1; note("chick hatched")
	for o in all("smoker"): if o.cont: for i in o.cont.items: if i.cat()=="food" and (i.has("meat") or i.id=="fishraw"): i.uses+=1; if i.uses>8: i.id="jerky"; i.uses=0; i.age=0; i.n=2
func _decay()->void:
	var k:=float(G.cfg.decay)
	if not G.outbreak.safe() and rng.randf()<.10*k: # weather and time break things
		var ks=G.g.edges.keys(); var e:int=ks[rng.randi()%ks.size()]
		if G.g.kind(e)==Grid.WINDOW and not G.g.edges[e].broken and gw>.3: G.g.edges[e].broken=true; G.g.refresh_edge(e); note("window failed")
	for b in G.g.blds.slice(1): b.decay=minf(1,b.decay+.0004*k)
	if not G.outbreak.safe() and rng.randf()<.10: # other scavengers thin out buildings the player has not opened yet
		var b:Dictionary=G.g.blds[1+rng.randi()%(G.g.blds.size()-1)]; if b.id!=G.safe_bld: b.looted=minf(.85,b.looted+rng.randf_range(.15,.5))
# ---- event director ---------------------------------------------------------------------------------------------
func _director()->void:
	cool-=1; tension=lerpf(tension,clampf(G.threat*3.0+G.player.body.panic*.5,0,100),.25)
	if cool>0 or rng.randf()>.36*G.outbreak.weight(): return
	var d:=day(); var W:={"car_alarm":3.0,"gunfire":2.5 if d<20 else 1.0,"horde":(1.2+G.outbreak.progress*1.8)*float(G.cfg.migrate),"cache":1.4,"siren":1.5 if storm else 0.0,"outage":1.6 if grid_on() and d>1 else 0.0,"house_alarm":2.0 if grid_on() else 0.0,"heli":1.0 if d>1 and d<30 else .2,"distress":1.7,"survivor":1.0 if G.npcs.L.size()<G.npcs.population_goal()+(6 if restored.has("radio") else 0) else 0.0,"shelter":1.0,"mast":.7 if G.nets_on() else 0.0}
	if G.outbreak.safe():
		W={"cache":2.5,"shelter":1.0,"survivor":1.0 if G.npcs.L.size()<int(G.cfg.npcs) else 0.0}
	elif G.outbreak.scheduled:
		if not G.outbreak.allow_big(): W.horde=0.; W.heli=0.
		if not G.outbreak.allow_outages(): W.outage=0.
		for key in ["car_alarm","house_alarm","siren","gunfire","horde","heli"]: W[key]*=G.outbreak.weight()
	if tension>55 and not G.outbreak.safe():
		for k in ["horde","heli","car_alarm","house_alarm"]: W[k]*=.3
	var t:=0.0; for k in W: t+=W[k]
	var x:=rng.randf()*t
	for k in W:
		x-=W[k]
		if x<=0: run_event(k); break
	cool=rng.randf_range(3,9)
func _rand_bld(far:=30.0)->Dictionary:
	for q in 30: var b:Dictionary=G.g.blds[1+rng.randi()%(G.g.blds.size()-1)]; if b.plan not in ["shed","custom"] and b.id!=G.safe_bld and Vector2(b.x-G.player.x,b.y-G.player.z).length()>far: return b
	return G.g.blds[1]
func run_event(k:String)->void:
	note("event "+k); var p=G.player
	match k:
		"car_alarm":
			var c=null
			for q in G.cars.L: if q!=p.car and q.parts.battery>.15 and not q.alarm: var d:=Vector2(q.x-p.x,q.z-p.z).length(); if d>14 and d<95 and (c==null or rng.randf()<.3): c=q
			if c: c.alarm=true; alarms.append({"x":c.x,"z":c.z,"l":0,"t":rng.randi_range(14,30),"r":58.0,"snd":"alarm_loop","car":c}); G.distant("A car alarm is going off to the %s.",c.x,c.z)
		"house_alarm":
			var b:=_rand_bld(20); var bx:float=b.x+b.w*.5; var bz:float=b.y+b.h*.5; alarms.append({"x":bx,"z":bz,"l":0,"t":rng.randi_range(18,45),"r":64.0,"snd":"house_alarm_loop"}); G.distant("A building alarm echoes from the %s.",bx,bz)
		"gunfire":
			var b:=_rand_bld(45); for q in rng.randi_range(2,6): G.noise(b.x,b.y,0,62,"gunfire")
			G.distant("Gunshots to the %s.",b.x,b.y); G.sfx.far("rifle",b.x,b.y); b.looted=minf(.85,b.looted+.3)
			if rng.randf()<.5: var c=G.free_near(b.x+b.w*.5,b.y+b.h+2.0); if c!=Vector2.ZERO: G.drop_body(c.x,c.y)
		"siren": G.sfx.far("siren",G.player.x+60,G.player.z); G.noise(Grid.W*.5,Grid.H*.5,0,120,"siren"); G.say(tr("The storm siren is wailing over town."),"warn")
		"horde":
			var n:=int(rng.randf_range(14,34)*(1.+G.outbreak.progress*.85)*float(G.cfg.zpop)*G.outbreak.weight()); var tow:=Vector2(p.x,p.z)+Vector2(rng.randf_range(-45,45),rng.randf_range(-45,45)); var h=G.zeds.horde(n,tow); G.radio("Movement reported: a large group is crossing the county toward the town centre."); G.distant("A low, distant moaning drifts in from the %s.",h.x,h.z)
		"heli":
			var a:=rng.randf()*TAU; var d:=Vector2(cos(a),sin(a)); var s:=Vector2(p.x,p.z)-d*150+Vector2(-d.y,d.x)*rng.randf_range(-25,25); heli.append({"x":s.x,"z":s.y,"dx":d.x,"dz":d.y}); G.say(tr("A helicopter is passing over. Everything will follow it."),"warn")
		"outage": outage(rng.randf_range(90,600),"equipment")
		"mast":
			for n in nets: for s in n.o: if s.has("gen"): s.st.cond=maxf(0.02,float(s.st.get("cond",1.0))-.25)
			G.say(tr("Your generator coughs and runs rough. It needs maintenance."),"warn")
		"cache","distress","shelter":
			var b:=_rand_bld(35); var o=null
			for r in b.rooms: for i in G.g.rooms[r].cells: for q in G.g.at.get(i,[]): if q.has("cont") and not q.has("field") and not q.st.get("locked",false) and (o==null or rng.randf()<.2): o=q
			if o==null: return
			var bx=G.box_of(o); var set:Array={"cache":["beans","beans","waterbottle","ammo9","bandage","battery","antibiotics"],"distress":["firstaidkit","antibiotics","soup","soup","radio","note"],"shelter":["bedroll_i","lantern","tuna","canteen","novel","note","hatchet"]}[k]
			for i in set:
				var it:=Item.make(i,6)
				if i=="note": it.text=Story.note(rng)
				if it.cat()=="water": it.water=float(it.g("cap"))
				bx.items.append(it)
			for w in range(b.x,b.x+b.w): var e:=Grid.ek(w,b.y+b.h,0,0); if G.g.kind(e)==Grid.WINDOW: G.g.rec(e).plank=2; G.g.refresh_edge(e)
			G.marks.append([b.x+b.w*.5,b.y+b.h*.5,{"cache":"Supply cache","distress":"Distress call","shelter":"Abandoned shelter"}[k],0]); G.radio({"cache":"...left what we couldn't carry at %s. Take it, it's yours...","distress":"...anyone, please, we're at %s, we have a wounded man...","shelter":"...moving on from %s in the morning. The door will be open..."}[k],b.name)
			if k=="distress": G.npcs.spawn(b.x+b.w*.5,b.y+b.h*.5,true)
		"survivor": var a:=rng.randf()*TAU; var c=G.free_near(clampf(p.x+cos(a)*70,8,Grid.W-10),clampf(p.z+sin(a)*70,8,Grid.H-10)); if c!=Vector2.ZERO: G.npcs.spawn(c.x,c.y,false)
func restore_ready(k:String)->bool:
	for i in PROJECT[k][1]: if int(progress.get(k,{}).get(i,0))<int(PROJECT[k][1][i]): return false
	return true
const KEYS:=["type","left","cloud","rain","fog","wind","snow","wet","storm","tnoise","gc","gr","gf","gw","temp","power_day","water_day","out_till","restored","progress","over","hr","tension","cool","log","forecast","heli"]
func save()->Dictionary:
	var s:={}
	for k in KEYS: s[k]=get(k)
	s.rng_state=rng.state
	s.alerts=[]
	for e in alarms:
		var entry:Dictionary=e.duplicate()
		if entry.has("car"):
			entry.car_id=entry.car.id; entry.erase("car")
		s.alerts.append(entry)
	return s
func load_from(s:Dictionary)->void:
	for k in KEYS:
		if s.has(k): set(k,s[k])
	rng.state=s.get("rng_state",rng.state)
	alarms.clear()
	for data in s.get("alerts",[]):
		var entry:Dictionary=data.duplicate()
		if entry.has("car_id"):
			for c in G.cars.L:
				if c.id==entry.car_id: entry.car=c; c.alarm=true; break
			entry.erase("car_id")
		alarms.append(entry)
