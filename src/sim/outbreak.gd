extends RefCounted
## One clock for the whole county, never tied to the joining player's age.
## The budget records cumulative arrivals. Clearing a district is not undone
## by comparing its remaining population with a daily quota.
var G:Game
var preparation:=3
var admitted:=0
var last_hour:=-1
var elapsed:=0.
var progress:=0.
var walkers:=1.
var senses:=1.
var toughness:=1.
var wounds:=1.
var damage:=1.
var rush_fraction:=1.
var density:=1.
var layer:=-1
var entry_rng:=RandomNumberGenerator.new()
var sources:=[]
var total_budget:=0
var scheduled:=true
const STAGES:=["Gathering time","First sightings","The roads are filling","Roaming hordes","High pressure"]
const HEADLINES:=["Stock water, tools and a place to sleep.","Scattered walkers are arriving. Keep a way out.","Faster dead have been sighted. Close the door behind you.","Moving groups follow loud machinery. Keep an alternate route.","Take supplies by car and keep a fallback shelter."]
func _init(game:Game)->void:
	G=game
	preparation=clampi(int(G.cfg.get("grace",1)),0,10)
	scheduled=preparation>0 or G.cfg.get("fresh_outbreak",false) or int(G.cfg.get("age_days",0))>0
	entry_rng.seed=hash([int(G.cfg.seed),"arrivals"])
	total_budget=roundi(430.*float(G.cfg.zpop)*float(G.cfg.get("population_scale",1.)))
	_recalculate()
func _recalculate()->void:
	elapsed=G.time/1440.-float(preparation)
	if not scheduled:
		layer=3; progress=1.; walkers=1.; senses=1.; damage=1.; toughness=1.; density=1.; rush_fraction=1.
		return
	progress=clampf(log(1.+maxf(0.,elapsed)/60.)/log(1.+365./60.),0.,1.32)
	if elapsed<0:
		layer=0; density=0.
	else:
		density=lerpf(.009 if G.cfg.world==5 else .032,1.,progress)
		layer=1 if elapsed<14. else (2 if elapsed<45. else (3 if elapsed<180. else 4))
	walkers=lerpf(.48,1.13,progress)
	senses=lerpf(.60,1.14,progress)
	toughness=lerpf(.26,1.14,progress)
	damage=lerpf(.46,1.36,progress)
	wounds=lerpf(.35,1.12,progress)
	rush_fraction=clampf((progress-.107)/.893,0.,1.)
func safe()->bool: return scheduled and G.time<preparation*1440.
func caption()->String:
	if not scheduled: return tr("Day %d")%(1+int(G.time/1440.)) if G.cfg.get("age_days",0)>0 else tr("Immediate outbreak")
	if safe(): return tr("Gathering · %d h left")%ceili((preparation*1440.-G.time)/60.)
	return tr(STAGES[layer])
func resident_limit(px:float,pz:float)->int:
	var max_live:=int(G.cfg.zmax)
	if not scheduled: return max_live
	if safe() or total_budget==0: return 0
	var region:=G.gen.region_id(px,pz)
	var local:float=[1.,1.,.89,1.16,.77][G.gen.local_world(px,pz)]
	if region>=0:
		var kind:String=G.gen.regions()[region][4]
		local*=float({"wild":.68,"town":1.12,"industry":1.20,"farm":.76,"care":1.07}.get(kind,1.))
	var target:float=4.+72.*progress
	return mini(max_live,maxi(1,roundi(target*local*pow(float(G.cfg.zpop),.68))))
func headroom(px:float,pz:float)->int:
	var count:=0
	for a in G.zeds.L:
		if maxf(absf(a.x-px),absf(a.z-pz))<68.: count+=1
	return maxi(0,mini(int(G.cfg.zmax)-G.zeds.L.size(),resident_limit(px,pz)-count))
func active_runners()->float: return float(G.cfg.rush)*rush_fraction
func allow_big()->bool: return not scheduled or elapsed>=45.
func allow_outages()->bool: return not scheduled or elapsed>=1.
func weight()->float: return lerpf(.34,1.12,progress) if scheduled else 1.
func roll()->void:
	_recalculate(); setup_news()
	last_hour=floori(G.time/60.)
	if scheduled and preparation==0:
		last_hour=-1; update()
		if G.cfg.get("age_days",0)>0: G.zeds.stream([Vector2(G.player.x,G.player.z)],true)
	if not scheduled:
		admitted=total_budget
		G.zeds.seed_population(total_budget,Vector2(G.player.x,G.player.z))
		G.zeds.stream([Vector2(G.player.x,G.player.z)],true)
func save()->Dictionary:
	return {"n":admitted,"hour":last_hour,"state":entry_rng.state}
func load_from(data:Dictionary)->void:
	_recalculate(); setup_news()
	admitted=data.get("n",roundi(total_budget*density))
	last_hour=data.get("hour",floori(G.time/60.))
	entry_rng.state=data.get("state",entry_rng.state)
func update()->void:
	var hour:=floori(G.time/60.)
	if last_hour==hour: return
	var old:=layer; last_hour=hour
	_recalculate(); refresh_reports(true)
	if not scheduled: return
	if G.ui and (old!=layer or (safe() and hour>0 and int(preparation*24-hour) in [24,6,1])):
		G.say(caption()+"   ·   "+tr(HEADLINES[layer]),"radio")
	if G.client() or safe() or total_budget<=0: return
	var expected:=roundi(total_budget*density)
	var arrivals:=maxi(0,expected-admitted)
	if arrivals>0:
		_introduce(arrivals)
		admitted+=arrivals
func _introduce(number:int)->void:
	var points:=G.net.points() if G.online() else [Vector2(G.player.x,G.player.z)]
	var z:=G.zeds
	# Keep fresh arrivals off screen and away from the starter building. Add
	# a few at the outer streaming ring, most at streets and places of interest.
	var local:=0
	if elapsed<.01: local=mini(number,3)
	elif last_hour%4==0: local=mini(number,1+floori(progress*2.))
	for q in local:
		if z.L.size()>=int(G.cfg.zmax): break
		var centre:Vector2=points[entry_rng.randi()%points.size()]
		if not affected(centre.x,centre.y) or headroom(centre.x,centre.y)<=0: continue
		for attempt in 24:
			var angle:=entry_rng.randf_range(0,TAU)
			var dest:=centre+Vector2.from_angle(angle)*entry_rng.randf_range(37,54)
			var x:=int(dest.x); var y:=int(dest.y)
			if not Grid.inside(x,y) or not affected(x,y) or points.any(func(pt): return pt.distance_to(dest)<34.): continue
			var tile:=Grid.ci(x,y)
			if G.g.bld[tile] or G.g.solid[tile] or not G.g.walkable(x,y,0): continue
			z.spawn(x+.5,y+.5,0); number-=1; break
	while number>0:
		var b:Dictionary=G.g.blds[1+entry_rng.randi()%(G.g.blds.size()-1)]
		if active>0 and active<origins.size() and not affected(b.x,b.y):
			b=G.g.blds[origins[entry_rng.randi()%active]]
		var count:=mini(number,entry_rng.randi_range(2,5))
		var pos:=Vector2(b.x+b.w*.5,b.y+b.h*.5)
		if b.plan=="custom" or b.id==G.safe_bld:
			pos+=Vector2(15,0)
		z.pop[z.region(pos.x,pos.y)]+=count
		number-=count

# Incident chronology uses the world clock, never the local join time.
# Each dispatch has an actual street address and a time of publication.
const REPORTS:=[
	["Lost property","A bicycle has been left outside overnight. The owner can collect it at the front desk."],
	["Minor incident","A customer fainted this morning. The ambulance left and the street reopened."],
	["Looking for a driver","The driver never made the return trip. His sister asks anyone who saw the van to call the station."],
	["Late shift","Two more patients came in confused and feverish. The night nurse is staying on until morning."],
	["Calls piling up","Dispatch has taken several calls about people wandering into traffic. The reports now come from two neighborhoods."],
	["Visitor restrictions","The clinic is keeping its doors shut. A nurse says several patients have bitten staff."],
	["Service suspended","The last bus turned back. Shops are pulling their shutters down. Keep a way home."],
	["Stay inside","Emergency services are asking residents to lock doors and stay away from anyone acting violently."],
	["First confirmed attacks","Police confirm attacks on this block. Several people who were declared dead have been seen walking."],
	["New area affected","The emergency has reached another district. Avoid crowds and do not count on an immediate response."],
	["Emergency network","Every district has reported attacks. This frequency will stay on the air as long as we have power."]
]
var dispatches:=[]
var districts:=[]
var origins:=[]
var active:=0
var last_report:=-1
func setup_news()->void:
	dispatches.clear(); districts.clear(); origins.clear()
	if not scheduled or total_budget==0: return
	var rng:=RandomNumberGenerator.new(); rng.seed=hash([G.cfg.seed,"fm91"])
	var nodes:=[]
	if G.gen.world:
		for i in G.gen.regions().size(): nodes.append([i,G.gen.district_point(i)])
	else:
		for i in 6: nodes.append([i,Vector2(60.+100.*(i%3),70.+142.*(i/3))])
	var clinics:=G.g.blds.slice(1).filter(func(b): return b.plan=="clinic")
	var clinic:int=clinics[rng.randi()%clinics.size()].id if not clinics.is_empty() else 1
	var hospital:Dictionary=G.g.blds[clinic]
	var center:=Vector2(hospital.x+hospital.w*.5,hospital.y+hospital.h*.5)
	nodes.sort_custom(func(a,b): return a[1].distance_squared_to(center)<b[1].distance_squared_to(center))
	for node in nodes:
		var closest:=INF; var best:=1
		for b in G.g.blds.slice(1):
			if b.plan=="custom": continue
			var dist:float=node[1].distance_to(Vector2(b.x+b.w*.5,b.y+b.h*.5))
			if dist<closest: best=b.id; closest=dist
		districts.append(node[0]); origins.append(clinic if origins.is_empty() else best)
	for i in 8:
		var hour:=roundi([.0,.15,.29,.43,.57,.71,.85,.96][i]*preparation*24.)
		dispatches.append([hour,i,0 if i<4 or i==5 else 1])
	for i in origins.size():
		dispatches.append([preparation*24+roundi(i*120./(origins.size()-1)),8 if i==0 else (10 if i==origins.size()-1 else 9),i])
	refresh_reports(false)
func refresh_reports(announce:bool)->void:
	if dispatches.is_empty(): return
	var last:=last_report
	last_report=-1
	for q in dispatches.size():
		if dispatches[q][0]*60.>G.time: break
		last_report=q
	active=maxi(0,last_report-7)
	if announce and last!=last_report and last_report>=0:
		G.trails.version+=1
		G.say("FM 91.4   ·   "+headline(last_report)+("" if dispatches[last_report][1]==9 else "   /   "+location(last_report)),"radio" if last_report<6 else "warn")
const LOCAL:={
	"town":["Shops closing","Shopkeepers are sending customers home. Someone has painted a warning on the shutters."],
	"farm":["Delivery overdue","A milk truck has been left running by the fields. Nobody has heard from the driver."],
	"industry":["Shift abandoned","An evacuation alarm is sounding. Tools lie on the floor and the night shift is leaving on foot."],
	"care":["Intake suspended","The waiting room is full. Staff are moving patients away from the windows."],
	"wild":["Camp silent","The ranger called twice. A few minutes ago the only reply was a voice asking for help."],
	"water":["Shore patrol","An empty boat drifted in. The patrol asks anglers to stay off the shore."]
}
func local_story(i:int)->Array:
	var id:int=districts[dispatches[i][2]]
	var kind:String=G.gen.regions()[id][4] if G.gen.world else LOCAL.keys()[id]
	return LOCAL.get(kind,REPORTS[9])
func headline(i:int)->String:
	if dispatches[i][1]==9: return location(i)+" · "+tr(local_story(i)[0])
	return tr(REPORTS[dispatches[i][1]][0])
func report(i:int)->String:
	if dispatches[i][1]==9: return tr(local_story(i)[1])
	return tr(REPORTS[dispatches[i][1]][1])
func address(i:int)->Vector2:
	var b:Dictionary=G.g.blds[origins[dispatches[i][2]]]
	return Vector2(b.x+b.w*.5,b.y+b.h*.5)
func location(i:int)->String:
	var row:int=dispatches[i][2]
	if i in [3,5]: return tr(G.g.blds[origins[row]].name)
	return G.gen.region_name(districts[row]) if G.gen.world else tr(G.g.blds[origins[row]].name)
func stamp(i:int)->String:
	var h:int=dispatches[i][0]
	return tr("Day %d")%(1+(h+8)/24)+"   %02d:00"%((h+8)%24)
func affected(x:float,y:float)->bool:
	if not scheduled or origins.is_empty(): return true
	if active==0: return false
	if active>=origins.size(): return true
	if G.gen.world: return districts.find(G.gen.region_id(x,y))<active
	var region:=clampi(roundi((x-60.)/100.),0,2)+(3 if y>=141. else 0)
	return districts.find(region)<active
