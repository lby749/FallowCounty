class_name Player extends RefCounted
## The controlled survivor: movement, stealth, combat, wounds, skills, timed actions and carried things.
const SKILLS:=["carpentry","mechanics","electrical","cooking","farming","animal","fishing","foraging","firstaid","tailoring","fitness","strength","stealth","melee","firearms"]
const SLOTS:=["head","top","hands","legs","feet","back","primary","light"]
var G:Game
var x:=0.0; var z:=0.0; var y:=0.0; var l:=0; var yaw:=0.0
var vx:=0.0; var vz:=0.0
var retreat_exhausted:=false
var jump_time:=0.
var lift:=0.
var jump_cooldown:=0.
var vault_edge:=-1
var takeoff:=Vector2.ZERO
var touchdown:=Vector2.ZERO
const FLIGHT:=.54
func jump()->void:
	if dead or car!=null or busy() or jump_cooldown>0 or G.paused or G.sleeping or G.build or swing_t>=0 or shove>.45: return
	if body.stamina<8: G.say(tr("Too tired to jump."),"warn"); return
	if G.g.stair[Grid.ci(int(x),int(z),l)]!=0: return
	var dir:=Vector2(sin(yaw),cos(yaw))
	var d:= (1 if dir.x>0 else 3) if absf(dir.x)>absf(dir.y) else (0 if dir.y>0 else 2)
	var edge:=Grid.edge_key(int(x),int(z),l,d)
	vault_edge=-1
	if G.g.kind(edge)==Grid.LOWFENCE:
		if not G.climb_ok(edge) or not G.clear_landing(edge):
			G.say(tr("Something is in the way."),"warn"); return
		vault_edge=edge; takeoff=Vector2(x,z)
		touchdown=Vector2(G.landing(edge))+Vector2(.5,.5)
	auto=null; resting=null; crouch=false; jump_time=FLIGHT; jump_cooldown=FLIGHT+.16
	body.stamina-=7.; hum.act("hop",1.,true); G.sfx.at("cloth",x,z,l,-14.)
func _jump_tick(dt:float)->void:
	jump_cooldown=maxf(0.,jump_cooldown-dt)
	if jump_time<=0.: return
	jump_time=maxf(0.,jump_time-dt)
	var phase:=1.-jump_time/FLIGHT
	lift=4.*phase*(1.-phase)*(.68 if vault_edge>=0 else .44)
	if vault_edge>=0:
		var tile:=Grid.ci(int(touchdown.x),int(touchdown.y),l)
		if G.g.solid[tile] or not G.g.walkable(int(touchdown.x),int(touchdown.y),l) or G.g.kind(vault_edge)!=Grid.LOWFENCE:
			touchdown=takeoff
		var pos:=takeoff.lerp(touchdown,smoothstep(.06,.93,phase))
		x=pos.x; z=pos.y; vx=0.; vz=0.
	if jump_time<=0.:
		vault_edge=-1; step=0.
		G.sfx.at("step_"+surface(),x,z,l,-11.); G.noise(x,z,l,5.,"landing")
var body:=Body.new()
var inv:=ItemBox.new("inv",50.0)
var eq:={}
var hot:=["","","","",""]
var xp:={}; var lv:={}; var boost:={}      # skill -> xp multiplier from books
var occ:="unemployed"; var pname:="Alex Moran"; var traits:=[]
var hum:Humanoid
var quiet_walk:=false; var crouch:=false; var aim:=false; var car=null; var rider:=false
var act=null            # current timed action
var queue:=[]
var cd:=0.0; var swing_t:=-1.0; var step:=0.0; var moving:=0.0; var exert:=0.0
var known:={}; var recipes:={}; var explored:={}
var stats:={"born":0.0,"dist":0.0,"built":0,"crafted":0,"meals":0,"harvest":0,"shots":0,"driven":0.0}
var ach:={}
var aim_at:=Vector3.ZERO
var impact_after:=.26
var strike_weapon:Item
var draw_strength:=0.
var flights:=[]
var bow_item:Item
var dead:=false
var resting=null
var shove:=0.0
var lum:=0.0
var auto=null           # path being followed for "walk to and do"
var flashlight:SpotLight3D
var lantern:OmniLight3D
func _init(gm:Game)->void:
	G=gm
	for k in SKILLS: xp[k]=0.0; lv[k]=0
func alive()->bool: return not dead
func level(k:String)->int: return lv.get(k,0)
static func need(n:int)->float: return 45.0*pow(1.48,n)
func gain(k:String,v:float)->void:
	if lv[k]>=10: return
	xp[k]+=v*float(G.cfg.xp)*(1.0+body.f("learn"))*float(boost.get(k,1.0))
	while lv[k]<10 and xp[k]>=need(lv[k]):
		xp[k]-=need(lv[k]); lv[k]+=1; G.say(tr("%s is now level %d")%[tr(k.capitalize()),lv[k]],"good"); G.sfx.ui("page"); body.morale=minf(100,body.morale+5)
func cap()->float: return 11.0+level("strength")*1.7+body.f("carry")
func load_weight()->float:
	var w:=inv.weight()
	for s in eq:
		var i:Item=eq[s]
		if i==null: continue
		if s=="back": w+=i.d().kg*.5+i.box.weight()*(1.0-float(i.g("red")))
		elif s in ["primary","light"]: w+=i.weight()*.6
		else: w+=i.weight()*.3
	return w
func carried()->Array: # every box on the person, nested bags included
	var o:=[inv]
	if eq.get("back"): o.append(eq.back.box)
	for i in inv.items: if i.box: o.append(i.box)
	return o
func count(id:String)->int:
	var c:=0
	for b in carried(): c+=b.count(id)
	return c
func find(f:Callable)->Item:
	for s in ["primary","light"]: if eq.get(s) and f.call(eq[s]): return eq[s]
	for b in carried(): for i in b.items: if f.call(i): return i
	return null
func tool(t:String)->Item: return find(func(i:Item): return i.tag(t) and i.cond>0.0)
func remove(i:Item,n:=-1)->Item:
	for s in eq: if eq[s]==i: eq[s]=null; dress(); return i
	for b in carried(): if i in b.items: return b.take(i,n)
	return null
func give(i:Item)->void:
	if eq.get("back") and i.box==null and eq.back.box.fits(i) and inv.weight()>cap()*.55: eq.back.box.add(i)
	else: inv.add(i)
	G.ui_dirty=true
func dress()->void: hum.dress(eq); _lights(); G.ui_dirty=true
func equip(i:Item,slot:="")->void:
	if slot=="": slot=str(i.g("slot","")) if i.has("slot") else ("light" if i.cat()=="light" else "primary")
	if not slot in SLOTS: return
	remove(i); var o=eq.get(slot); eq[slot]=i
	if o: inv.add(o)
	dress()
func unequip(slot:String)->void:
	if eq.get(slot): var i:Item=eq[slot]; eq[slot]=null; inv.add(i); dress()
func insulation()->float:
	var s:=0.0
	for k in ["head","top","legs","feet","hands"]: if eq.get(k): s+=float(eq[k].g("ins",0.0))*(.5+.5*eq[k].cond)
	return s
func rainproof()->float:
	var s:=0.0
	for e in [["head",.25],["top",.45],["legs",.2],["feet",.1]]: if eq.get(e[0]): s+=float(eq[e[0]].g("rain",0.0))*e[1]
	return s
func wear(i:Item,v:float)->void:
	if i==null: return
	i.cond-=v/float(i.g("dur",100.0))
	if i.cond<=0.0:
		i.cond=0; G.say(tr("%s broke.")%tr(i.d().name),"bad"); G.sfx.at("wood_break",x,z,l,-6)
		if i.cat() in ["melee","tool"]: remove(i); dress()
func _lights()->void:
	if flashlight==null: return
	var i:Item=eq.get("light"); var on:bool=i!=null and i.on and i.charge>0 and i.has("lum")
	flashlight.visible=on and not i.has("area"); lantern.visible=on and i.has("area")
# ---- timed actions ------------------------------------------------------------------------------------------
## opts: snd, noise, clip, loop, full, xp:[skill,amount], keep (can walk), at:Vector3
func start(label:String,sec:float,done:Callable,opts:={})->void:
	queue.append({"label":label,"t":0.0,"len":maxf(.05,sec/ body.arm_factor()*(1.0+maxf(0,body.fatigue-70)*.012)),"done":done,"o":opts,"s":0.0})
func cancel()->void:
	queue.clear(); auto=null
	if act: act=null; hum.stop_act()
	resting=null
func busy()->bool: return act!=null or not queue.is_empty()
func reaches(tx:float,tz:float,tl:int,radius:float,edge:=-1)->bool:
	if tl!=l or Vector2(tx-x,tz-z).length_squared()>pow(radius+.001,2): return false
	if edge>=0: return G.g.touches_edge(x,z,l,edge)
	return G.g.reach(x,z,tx,tz,l)

func can_touch(o:WObj,radius:=1.72)->bool:
	if o==null or o.l!=l or not G.g.objs.has(o.id): return false
	for c in o.cells():
		var v:=Grid.cell_of(c)
		if reaches(v.x+.5,v.y+.5,o.l,radius): return true
	return false

func goto_do(tx:float,tz:float,tl:int,reach:float,f:Callable,edge:=-1)->void:
	cancel()
	if reaches(tx,tz,tl,reach,edge): f.call(); return
	if not Grid.inside(int(tx),int(tz)) or tl<0 or tl>=Grid.LV: _blocked(); return
	# Furniture occupies its target cell. Choose an accessible approach on the
	# correct side of its wall instead of the first free tile in a square.
	var choices:=[]
	var cells:=ceili(reach)
	for iy in range(int(tz)-cells,int(tz)+cells+1):
		for ix in range(int(tx)-cells,int(tx)+cells+1):
			if not Grid.inside(ix,iy) or not G.nav.star.has_point(Grid.ci(ix,iy,tl)): continue
			var q:=Vector2(ix+.5,iy+.5)
			if q.distance_squared_to(Vector2(tx,tz))>pow(reach+.001,2): continue
			if edge>=0:
				if not G.g.touches_edge(q.x,q.y,tl,edge): continue
			elif not G.g.reach(q.x,q.y,tx,tz,tl): continue
			choices.append(q)
	var here:=Vector2(x,z)
	choices.sort_custom(func(a,b): return here.distance_squared_to(a)<here.distance_squared_to(b))
	for v in choices:
		var path:=G.nav.path(x,z,l,v.x,v.y,tl,true)
		if path.is_empty(): continue
		auto={"p":path,"i":0,"f":f,"t":0.0,"x":tx,"z":tz,"l":tl,"r":reach,"edge":edge,"stuck":0.0,"pos":here}
		return
	_blocked()

func _blocked()->void:
	auto=null
	G.say(tr("No clear path. Try another side."),"warn")

func owns(item:Item)->bool:
	if item==null: return false
	if item in eq.values(): return true
	for box in carried():
		if item in box.items: return true
	return false

func _still_possible(opts:Dictionary)->bool:
	if opts.has("item") and not owns(opts.item): return false
	if opts.has("object") and not can_touch(opts.object): return false
	if opts.has("edge") and not G.g.touches_edge(x,z,l,opts.edge): return false
	if opts.has("check") and not opts.check.call(): return false
	return true
func _run_action(dt:float)->void:
	if act==null:
		if queue.is_empty(): return
		act=queue.pop_front(); var o:Dictionary=act.o
		if not _still_possible(o):
			act=null; G.ui_dirty=true; G.say(tr("The action is no longer available."),"warn"); return
		if o.has("at"): yaw=atan2(o.at.x-x,o.at.z-z)
		hum.act(o.get("clip","interact"),o.get("rate",1.0),o.get("full",false),true)
	act.t+=dt; act.s-=dt; var o:Dictionary=act.o
	if o.has("snd") and act.s<=0: act.s=o.get("every",1.1); G.sfx.at(o.snd,x,z,l,-6); G.noise(x,z,l,o.get("noise",4.0),act.label)
	exert=maxf(exert,float(o.get("work",.15)))
	if act.t>=act.len:
		var a=act; act=null; hum.stop_act()
		if not _still_possible(o):
			G.ui_dirty=true; G.say(tr("The action is no longer available."),"warn"); return
		a.done.call()
		if o.has("xp"): gain(o.xp[0],o.xp[1])
		if o.has("skip") and G.threat<1 and not G.online(): for q in int(o.skip): G.tick_minute() # long tasks cost real game time
		G.ui_dirty=true
# ---- frame --------------------------------------------------------------------------------------------------
# Gait thresholds also control stamina, sound and stealth. Even a brisk walk stays quiet.
const WALK_SPEED:=3.65
const RUN_SPEED:=4.62
const SPRINT_SPEED:=5.55
const STROLL:=4.12
const JOG:=5.22
func tick(dt:float,ctl:Dictionary)->void:
	if toss_cd>0 or not projectiles.is_empty(): _toss_tick(dt)
	if not flights.is_empty(): _arrow_tick(dt)
	if dead or car!=null: draw_strength=0.; jump_time=0.; lift=0.; vault_edge=-1
	if dead: hum.tick(dt); return
	var previous_shove:=shove
	cd-=dt; shove-=dt
	if previous_shove>.57 and shove<=.57 and car==null and not act and hum.over=="push": _push_contact()
	exert=maxf(0,exert-dt*.5)
	if car!=null:
		x=car.x; z=car.z; l=0; y=G.g.altitude(x,z); yaw=car.yaw; hum.visible=false; body.stamina=minf(100,body.stamina+dt*6)
		if act or queue.size()>0: _run_action(dt)
		return
	hum.visible=true
	var vaulting:=vault_edge>=0
	_jump_tick(dt)
	var mv:Vector2=Vector2.ZERO if vaulting else ctl.move; var sp:=0.0; var tired:=body.stamina<8 or body.fatigue>92
	if mv!=Vector2.ZERO:
		if auto: auto=null
		if act or queue.size()>0: cancel()
		resting=null
	elif auto:
		auto.t+=dt; var p:PackedVector3Array=auto.p; while auto.i<p.size()-1 and Vector2(p[auto.i].x-x,p[auto.i].z-z).length()<.22: auto.i+=1
		if reaches(auto.x,auto.z,auto.l,auto.r,auto.edge):
			var f:Callable=auto.f; auto=null; f.call()
		elif auto.i>=p.size() or auto.t>90.0 or auto.stuck>1.0:
			_blocked()
		else:
			if Vector2(x,z).distance_squared_to(auto.pos)>.0225: auto.pos=Vector2(x,z); auto.stuck=0.0
			else: auto.stuck+=dt
			mv=Vector2(p[auto.i].x-x,p[auto.i].z-z).normalized()
	aim=ctl.aim and act==null
	var active:Item=eq.get("primary")
	if not aim or not active or not active.has("bow") or cd>0 or busy() or shove>0 or active.cond<=0: draw_strength=0.
	else:
		if active!=bow_item: draw_strength=0.; bow_item=active
		draw_strength=minf(1.,draw_strength+dt*(1.+body.f("bow"))*(1.+level("firearms")*.025)*body.arm_factor()/float(active.g("draw")))
	if act or queue.size()>0: _run_action(dt); mv=Vector2.ZERO
	var enc:=load_weight()/cap(); var slow:=clampf(1.0-maxf(0,enc-1.0)*.7,.25,1.0)*body.leg_factor()*(1.0-body.pain()*.0025)*(1.0-maxf(0,body.sick-40)*.004)
	var run:bool=ctl.run and not aim and not tired and enc<1.6; var spr:bool=run and ctl.sprint and not aim and body.stamina>18 and enc<1.15 and auto==null
	# Once exhausted, wait for a fresh run command instead of repeatedly turning at the stamina threshold.
	if not ctl.get("back",false) or not ctl.run: retreat_exhausted=false
	elif tired or enc>=1.6: retreat_exhausted=true
	if retreat_exhausted: run=false; spr=false
	var rear_input:bool=ctl.get("back",false) and auto==null and mv!=Vector2.ZERO
	var backward:bool=rear_input and not run
	var turn_power:=1.
	var guiding:bool=ctl.get("guided",false) and mv!=Vector2.ZERO and auto==null and not aim and not act
	if guiding:
		if shove>.45 or swing_t>=0:
			if not rear_input: mv=Vector2.ZERO
		else:
			var desired:Vector2=ctl.forward if backward else mv.normalized()
			var heading:=atan2(desired.x,desired.y)
			# Ease into the last few degrees and brake through reversals.
			var gap:=angle_difference(yaw,heading)
			var cap_angle:float=(5.15 if run else 6.2)*dt
			yaw+=clampf(gap*(1.-exp(-dt*12.)),-cap_angle,cap_angle)
			var alignment:=smoothstep(.12,.96,cos(angle_difference(yaw,heading)))
			if rear_input: turn_power=alignment
			else: mv=Vector2(sin(yaw),cos(yaw))*mv.length()*alignment
	if mv!=Vector2.ZERO: sp=1.82 if crouch and not spr else (2.16 if aim else (SPRINT_SPEED+level("fitness")*.05 if spr else (RUN_SPEED+level("fitness")*.04 if run else WALK_SPEED)))
	if spr and mv!=Vector2.ZERO: crouch=false
	if crouch and run and mv!=Vector2.ZERO: sp=2.68
	if quiet_walk and not run: sp=minf(sp,2.35)
	if backward: sp=minf(sp,1.15 if crouch else WALK_SPEED*.5)
	elif rear_input: sp=lerpf(WALK_SPEED*.5,sp,turn_power)
	var slope:=0.
	if l==0 and not G.g.ridge.is_empty() and mv.length_squared()>.01:
		slope=maxf(0.,G.g.altitude(x+mv.x,z+mv.y)-G.g.altitude(x,z))
		sp*=1.-minf(.26,slope*.37)
	sp*=slow*(.75 if body.stamina<25 else 1.0)
	if swing_t>=0 or shove>0: sp*=.35
	if rear_input and vx*mv.x+vz*mv.y<0.: vx=0.; vz=0.
	var tv:=mv.limit_length()*sp; var k:=1.0-exp(-dt*(9.0 if run and tv.length_squared()>vx*vx+vz*vz else (18.0 if tv!=Vector2.ZERO else 24.0))); vx=lerpf(vx,tv.x,k); vz=lerpf(vz,tv.y,k)
	if rear_input:
		var retreat:=Vector2(vx,vz).limit_length(mv.length()*sp)
		vx=retreat.x; vz=retreat.y
	elif guiding:
		var facing:=Vector2(sin(yaw),cos(yaw))
		var along:=maxf(0.,Vector2(vx,vz).dot(facing))
		vx=facing.x*along; vz=facing.y*along
	var spd:=Vector2(vx,vz).length()
	if spd>.05:
		if mv!=Vector2.ZERO: G.pass_door(x,z,l,mv)
		# A long frame must not skip a door jamb or the top step.
		var ox:=x; var oz:=z
		var steps:=maxi(1,ceili(spd*dt/.18))
		for _s in steps:
			var r:=G.nav.move(x,z,l,vx*dt/steps,vz*dt/steps,.20,true)
			x=r.x; z=r.y; l=int(r.z)
			if r.w>=0 and G.ui and _s==0 and mv!=Vector2.ZERO: G.ui.targeting.blocked(self,int(r.w))
		var covered:=Vector2(x-ox,z-oz).length()
		stats.dist+=covered
		spd=minf(spd,covered/maxf(.0001,dt))
	y=G.g.ground_y(x,z,l); moving=spd
	var face:Vector2=ctl.get("face",Vector2.INF)
	if shove>.45: pass
	elif G.stage.immersive and not act: yaw=G.stage.yaw+PI
	elif aim or swing_t>=0: yaw=lerp_angle(yaw,atan2(aim_at.x-x,aim_at.z-z),1.0-exp(-dt*16))
	elif guiding: pass
	elif face.is_finite() and not act and not auto and not resting:
		if face!=Vector2.ZERO:
			var delta_yaw:=angle_difference(yaw,atan2(face.x,face.y))
			var max_turn:=dt*(4.5+3.5*face.length())
			yaw+=clampf(delta_yaw*(1.-exp(-dt*13.)),-max_turn,max_turn)
	elif spd>.2 and not act: yaw=lerp_angle(yaw,atan2(vx,vz),1.0-exp(-dt*17))
	if slope>0.: body.stamina=maxf(0.,body.stamina-dt*spd*slope*1.55)
	# stamina and noise
	var fit:=(1.0-level("fitness")*.055)*(1.-body.f("stride"))
	if spd>JOG: body.stamina-=dt*7.5*fit*maxf(1,enc); exert=1.0; gain("fitness",dt*.35)
	elif spd>STROLL: body.stamina-=dt*2.4*fit*maxf(1,enc); exert=maxf(exert,.6); gain("fitness",dt*.12)
	else: body.stamina+=dt*(1.+body.f("recovery"))*(5.5 if spd<.1 else 2.6)*(1.0-body.fatigue*.006)*(1.6 if resting else 1.0)
	body.stamina=clampf(body.stamina,0,100)
	if jump_time<=0.: step+=spd*dt
	if step>(1.05 if spd<STROLL else 1.7):
		step=0; var sm:=surface(); var q:float=(1.0+body.f("noise"))*(1.0-level("stealth")*.055)*(1.0-(float(eq.feet.g("quiet",0)) if eq.get("feet") else .3)); var rad:=(1.05 if quiet_walk and not run else 1.4 if crouch else (4.6 if spd<STROLL else (10.5 if spd<JOG else 15.0)))*q
		G.sfx.at("step_"+sm,x,z,l,(-22 if crouch or (quiet_walk and not run) else (-13 if spd<STROLL else -8))); G.noise(x,z,l,rad,"step")
		if crouch and G.zeds.L.size()>0 and G.threat<18: gain("stealth",.5)
	# strikes land part-way through the swing
	if swing_t>=0:
		swing_t+=dt
		if swing_t>=impact_after and swing_t-dt<impact_after:
			if eq.get("primary")==strike_weapon: _land()
			strike_weapon=null
		if swing_t>.62: swing_t=-1
	# animation
	var base:="idle" if aim or swing_t>=0 or shove>0 else "stand" # the fighting stance is only for fights
	if resting: base="sit"
	elif spd>JOG: base="sprint"
	elif spd>STROLL: base="jog"
	elif spd>.25: base="crouch_walk" if crouch else "walk"
	elif crouch: base="crouch_idle"
	var rate:=1.0
	if base=="walk":
		if spd>3.15: base="jog"; rate=spd/3.9
		else: rate=clampf(spd/1.85,.6,1.52)
	elif base=="jog": rate=spd/4.55
	elif base=="sprint": rate=spd/7.15
	elif base=="crouch_walk": rate=clampf(spd/1.4,.6,1.55)
	if rear_input and vx*sin(yaw)+vz*cos(yaw)<-.06 and base in ["walk","crouch_walk"]: rate=-rate
	hum.play(base,rate)
	var gun:bool=eq.get("primary")!=null and eq.primary.cat()=="gun"
	var bow:bool=gun and eq.primary.has("bow")
	hum.draw_strength=draw_strength; hum.nocked=bow and aim and (count("arrow")+count("broadhead")>0)
	if act==null and swing_t<0 and shove<=0:
		var stance:="bow_draw" if bow else ("shoulder" if gun and eq.primary.has("hands") else "pistol_idle")
		if hum.over in ["pistol_idle","bow_draw","shoulder"] and (not (aim and gun) or hum.over!=stance): hum.stop_act()
		if aim and gun and hum.over=="": hum.act(stance,1.,false,true)
	hum.blood=clampf((100-body.hp)*.006+body.dirt*.002,0,.7); hum.tick(dt)
	if flashlight:
		var i:Item=eq.get("light")
		if i and i.on:
			i.charge=maxf(0,i.charge-dt*.0007*G.rate_min())
			if i.charge<=0: _lights()
func surface()->String:
	var c:=Grid.ci(int(x),int(z),l); var f:=int(G.g.fl[c])-1
	if f<0:
		if G.sim.snow>.35: return "snow"
		f=G.g.terr[c%Grid.N]; if G.sim.wet>.6 and f>3: return "wet"
	return "wood" if f in [9,10,19] else ("grass" if f in [0,1,2,3,13] else "hard")
# ---- combat --------------------------------------------------------------------------------------------------
func attack()->void:
	if jump_time>0.: return
	if cd>0 or dead or act or car!=null or shove>.42: return
	auto=null
	var w:Item=eq.get("primary")
	if w and w.cond<=0: G.say(tr("%s broke.")%tr(w.d().name),"warn"); return
	if w and w.has("bow"): _loose(w); return
	if w and w.cat()=="gun": _shoot(w); return
	strike_weapon=w
	if w and w.cat()!="melee": w=null
	var c:=float(w.g("cd")) if w else .62; c*=1.11-level("melee")*.024+(.35 if body.stamina<20 else 0.0)
	cd=c/body.arm_factor(); swing_t=0; body.stamina=maxf(0,body.stamina-(3.0+(w.weight()*1.7 if w else 0.4))*(1.0-level("fitness")*.03)*(1.-body.f("swing"))); exert=1.0
	var stab:bool=w!=null and (w.g("kind")=="pierce" or w.tag("knife"))
	impact_after=clampf(c*(.20 if stab else .25),.13,.36)
	var anim:="jab" if stab else (("swing_a" if randf()<.5 else "swing_b") if w else ("punch" if randf()<.5 else "jab"))
	hum.act(anim,clampf(.95/c+.35,.9,1.95)); G.sfx.at("swing",x,z,l,-14 if stab else -9)
func _targets(r:float,cs:float)->Array:
	var o:=[]; var fx:=sin(yaw); var fz:=cos(yaw)
	for a in G.zeds.L:
		if a.l!=l: continue
		var dx:float=a.x-x; var dz:float=a.z-z; var d:=sqrt(dx*dx+dz*dz)
		if d<r and (d<.5 or (dx*fx+dz*fz)/d>cs) and G.g.reach(x,z,a.x,a.z,l): o.append([d+(.6 if a.st==Zeds.DOWN else 0.0),a,dx/maxf(d,.01),dz/maxf(d,.01)])
	o.sort_custom(func(p,q): return p[0]<q[0]); return o
const ARC_COS:=.45
func arc_cos()->float:
	var w:Item=eq.get("primary")
	if not w or w.cat()!="melee": return ARC_COS
	if w.g("kind")=="pierce": return .895
	if w.tag("knife"): return .67
	return .30 if w.has("hands") and w.g("kind")=="blunt" else ARC_COS
func melee_reach()->float:
	var w:Item=eq.get("primary")
	return (float(w.g("rng")) if w and w.cat()=="melee" else 1.0)+.38
func _land()->void:
	var w:Item=eq.get("primary")
	if w and w.cat()!="melee": w=null
	var thrust:bool=w and w.g("kind")=="pierce"
	var sweep:bool=w and w.has("hands") and w.g("kind")=="blunt"
	var T:=_targets(melee_reach(),arc_cos())
	var n:=2 if sweep or (thrust and w.id=="lance") else 1
	if sweep and level("melee")>=4: n=3
	if T.is_empty():
		var c:Array=[int(x+sin(yaw)*.9),int(z+cos(yaw)*.9)]; var k:=_edge_ahead()
		if k>=0 and G.g.blocked(k) and w: G.hurt_edge(k,float(w.g("dmg"))*.35,x,z); wear(w,1)
		return
	for q in mini(n,T.size()):
		var a:Zeds.Z=T[q][1]; var hitp:=.89+level("melee")*.019-body.panic*.0022-body.pain()*.002
		if thrust: hitp+=.06
		if q>0: hitp-=.09
		if not w and G.outbreak.progress<.18: hitp=1.
		if a.st==Zeds.DOWN or (a.aware<.35 and crouch): hitp=1.
		if randf()>hitp: G.sfx.at("swing",x,z,l,-14); continue
		var dm:=(float(w.g("dmg"))*(.45+.55*w.cond) if w else lerpf(21.,11.,G.outbreak.progress))*randf_range(.75,1.25)*(1.0+level("strength")*.055+level("melee")*.06)*clampf(.35+body.stamina*.011,.35,1.0)*body.arm_factor()
		if randf()<float(w.g("crit",.02) if w else .01)+level("melee")*.01+(.35 if a.aware<.3 else 0.0): dm*=3.0
		var quiet:bool=w!=null and w.tag("knife") and crouch and a.aware<.35
		if quiet: dm*=2.35; gain("stealth",3.5)
		if thrust: dm*=1.25 if T[q][0]>=1.38 else .68
		if q>0: dm*=.58 if q==1 else .34
		G.sfx.at("flesh",a.x,a.z,l,-10 if quiet else -4)
		G.noise(x,z,l,2.5 if quiet else (5. if thrust else (10. if sweep else 7.)),"melee"); G.shake(.045)
		G.zeds.hit(a,dm,T[q][2],T[q][3],(float(w.g("kb",.4)) if w else .35)*(1.0+level("strength")*.05),self); gain("melee",2.6); gain("strength",.9)
		if w and randf()<.75:
			wear(w,1.0-level("melee")*.05)
			if w.cond<=0: break
func _edge_ahead()->int:
	var d:=int(posmod(int(roundf(yaw/(PI*.5))),4)); var c:Array=[0,1,2,3]; return Grid.edge_key(int(x),int(z),l,c[d])
func push()->void:
	if jump_time>0.: return
	if shove>0 or dead or act or car!=null or (swing_t>=0 and swing_t<impact_after): return
	auto=null
	swing_t=-1.; strike_weapon=null
	shove=.75; body.stamina=maxf(0,body.stamina-4)
	hum.act("push",float(Lib.clip("push")[1])/60./.46)
	G.sfx.at("cloth",x,z,l,-8)
func _push_contact()->void:
	for t in _targets(1.25,.2).slice(0,3): G.zeds.hit(t[1],1.0,t[2],t[3],.75+level("strength")*.06+randf()*.4); t[1].tgt=self
func _shoot(w:Item)->void:
	if w.ammo<=0:
		G.sfx.at("dry",x,z,l,-8); cd=.4
		if count(w.g("ammo"))>0: reload()
	else:
		cd=float(w.g("cd")); w.ammo-=1; stats.shots+=1; hum.act("pistol_shoot",1.4); G.sfx.at(w.g("snd"),x,z,l,4); G.noise(x,z,l,float(w.g("noise")),"gunshot"); G.shake(.22); G.view_fx.muzzle(self); body.panic=minf(100,body.panic+3); wear(w,.35)
		var ax:=sin(yaw); var az:=cos(yaw); var far:=float(w.g("rng")); var pel:=int(w.g("pel",1)); var spread:=(.055 if pel==1 else .10)*(1.6-level("firearms")*.11)*(1.0+body.panic*.012)*(1.0 if moving<.3 else 1.7)*(1.0 if aim else 2.2)
		for q in pel:
			var an:=yaw+randf_range(-spread,spread); ax=sin(an); az=cos(an); var best=null; var bd:=far; 
			for a in G.zeds.L:
				if a.l!=l: continue
				var dx:float=a.x-x; var dz:float=a.z-z; var t:=dx*ax+dz*az
				if t<.2 or t>bd: continue
				if G.stage.immersive:
					var cam:=G.stage.cam; var at:=Vector3(a.x,y+.95,a.z)
					var closest:=cam.position-cam.basis.z*(at-cam.position).dot(-cam.basis.z)
					if absf(closest.y-at.y)>.96 or Vector2(closest.x-a.x,closest.z-a.z).length()>.59: continue
				if absf(dx*az-dz*ax)<.34 and G.g.los(x,z,a.x,a.z,l): bd=t; best=a
			if best:
				G.zeds.hit(best,float(w.g("dmg"))*randf_range(.8,1.3)*(1.0-bd/far*.45)*(2.4 if randf()<.10+level("firearms")*.025 else 1.0),ax,az,.8,self); gain("firearms",3.4)
			else:
				var L=G.vis.limit(ax,az)
				if L<far: G.shot_wall(x+ax*(L+.05),z+az*(L+.05),l,float(w.g("dmg")))
func reload()->void:
	var w:Item=eq.get("primary")
	if w==null or w.cat()!="gun" or busy(): return
	if w.has("bow"):
		var next:="arrow" if arrow_id()=="broadhead" else "broadhead"
		if count(next)>0: known.arrow=next; draw_strength=0.; G.say(tr(DB.items[next].name),"good")
		else: G.say(tr("No spare arrow type."),"warn")
		return
	var id:=str(w.g("ammo")); var nd:=mini(int(w.g("mag"))-w.ammo,count(id))
	if nd<=0: return
	start(tr("Reloading"),float(w.g("rld"))*(1.2-level("firearms")*.05),func():
		var left:=nd
		for b in carried(): for i in b.items.duplicate(): if i.id==id and left>0: var t:=mini(left,i.n); b.take(i,t) if t<i.n else b.take(i); left-=t
		w.ammo+=nd-left; G.sfx.at("reload",x,z,l,-6),{"clip":"pistol_reload","snd":"reload","noise":3})
func armour(p:String)->float: var s:String=Body.SLOT[p]; return (float(eq[s].g("prot",0.0))*(.4+.6*eq[s].cond) if s!="" and eq.get(s) else 0.0)
func bitten(a)->void:
	if dead or G.god: return
	if G.outbreak.progress<.2 and G.rng.randf()<.72*(1.-G.outbreak.progress*5.): return
	if car!=null: car.assault(a); return
	var fx:=sin(yaw); var fz:=cos(yaw); var d:=Vector2(a.x-x,a.z-z).normalized(); var back:=d.x*fx+d.y*fz<-.2
	cancel(); body.panic=minf(100,body.panic+14*(1.0+body.f("panic")))
	if randf()<.40+level("melee")*.02+level("fitness")*.015-(.2 if back else 0.0)-G.threat_close*.05: G.sfx.at("cloth",x,z,l,-6); return
	var pt:String=["l_arm","r_arm","l_hand","r_hand","torso","abdomen","neck","l_leg","r_leg","l_arm","r_arm","torso","head"][randi()%13]; var s:String=Body.SLOT[pt]
	var pr:=armour(pt)+body.f("skin")
	if randf()<pr:
		G.sfx.at("cloth",x,z,l,-2)
		if s!="" and eq.get(s): eq[s].cond=maxf(.05,eq[s].cond-.04)
		return
	var r=randf()-(.12 if back else 0.0)-G.threat_close*.03; var inf:=0.0
	if r<.16: body.wound(pt,randf_range(35,60)*G.outbreak.wounds,randf_range(1.1,1.9),true); inf=.8; G.say(tr("You have been bitten! (%s)")%tr(pt.capitalize()),"bad")
	elif r<.46: body.wound(pt,randf_range(22,40)*G.outbreak.wounds,randf_range(.6,1.3)); inf=.22 if int(G.cfg.infect)>1 else 0.0; G.say(tr("Deep laceration: %s")%tr(pt.capitalize()),"bad")
	else: body.wound(pt,randf_range(7,18)*G.outbreak.wounds,randf_range(.1,.35)); inf=.06 if int(G.cfg.infect)>1 else 0.0; G.say(tr("Scratched: %s")%tr(pt.capitalize()),"warn")
	if int(G.cfg.infect)>0 and randf()<inf: body.infected=true
	if s!="" and eq.get(s): eq[s].cond=maxf(.05,eq[s].cond-.12)
	G.sfx.at("flesh",x,z,l,0); G.hurt_flash=1.0; G.shake(.2); hum.act("hit_chest"); body.cause="the dead"; G.view_fx.blood(Vector3(x,y+1.2,z),d.x,d.y,30)
func save()->Dictionary:
	var e:={}
	for s in eq: if eq[s]: e[s]=eq[s].save()
	return {"x":x,"z":z,"l":l,"yaw":yaw,"body":body.save(),"inv":inv.save(),"eq":e,"hot":hot,"xp":xp,"lv":lv,"boost":boost,"occ":occ,"name":pname,"traits":traits,"known":known,"recipes":recipes,"explored":explored,"stats":stats,"ach":ach,"look":[hum.female,hum.head,hum.skin,hum.hair]}
func load_from(s:Dictionary)->void:
	x=s.x; z=s.z; l=s.l; yaw=s.yaw; body.load_from(s.body); inv=ItemBox.load_from(s.inv); eq={}
	for k in s.eq: eq[k]=Item.load_from(s.eq[k])
	for k in ["hot","xp","lv","boost","occ","traits","known","recipes","explored","stats","ach"]: set(k,s[k])
	pname=s.name; hum.female=s.look[0]; hum.head=s.look[1]; hum.skin=s.look[2]; hum.hair=s.look[3]

## A throw lands after a ballistic arc. Only the landing noise attracts the dead.
var toss_cd:=0.0
var projectiles:=[]
func has_lure()->bool: return count("tin")>0 or count("pebble")>0
func distract(dest:Vector3)->void:
	if car!=null or dead or busy() or toss_cd>0 or G.sleeping or G.paused: return
	var i:=find(func(q): return q.id=="tin")
	if not i: i=find(func(q): return q.id=="pebble")
	if not i:
		var cell:=Grid.ci(int(x),int(z),l)
		if l!=0 or G.g.roofed[cell] or G.g.terr[cell]==30:
			G.say(tr("Pick up pebbles outdoors, or keep an empty can."),"warn"); return
		start(tr("Gather pebbles"),1.15,func(): give(Item.make("pebble",2)),{"snd":"step_grass","noise":2.0})
		return
	var delta:=Vector2(dest.x-x,dest.z-z).limit_length(10.0+level("strength")*.55)
	var end:=Vector2(x,z)+delta
	if delta.length()<1.4 or not Grid.inside(int(end.x),int(end.y)) or not G.g.reach(x,z,end.x,end.y,l) or (l>0 and not G.g.walkable(int(end.x),int(end.y),l)):
		G.say(tr("Aim at clear ground beyond your feet."),"warn"); return
	if G.g.solid[Grid.ci(int(end.x),int(end.y),l)]==2:
		G.say(tr("Aim at clear ground beyond your feet."),"warn"); return
	yaw=atan2(delta.x,delta.y); auto=null; toss_cd=.95
	var item:=remove(i,1)
	var node:=MeshInstance3D.new(); node.mesh=Lib.mesh(item.d().model); node.scale=Vector3.ONE*.15/Lib.aabb(item.d().model).size.length()
	G.stage.vp.add_child(node)
	var start_pos:=Vector3(x,y+1.35,z)
	var end_pos:=Vector3(end.x,G.g.ground_y(end.x,end.y,l)+.09,end.y)
	node.position=start_pos
	var flight:=clampf(delta.length()*.079,.43,1.0)
	projectiles.append({"model":node,"from":start_pos,"to":end_pos,"t":.0,"flight":flight,"tin":item.id=="tin","l":l})
	hum.act("punch",1.58); G.sfx.at("swing",x,z,l,-17)
func _toss_tick(dt:float)->void:
	toss_cd=maxf(0,toss_cd-dt)
	for q in range(projectiles.size()-1,-1,-1):
		var s:Dictionary=projectiles[q]; s.t+=dt
		var u:=minf(1.0,s.t/s.flight)
		var pos:Vector3=s.from.lerp(s.to,u)
		pos.y+=4.905*s.t*maxf(0.,s.flight-s.t)
		s.model.position=pos; s.model.rotate_x(dt*8.6)
		if u<1.0: continue
		s.model.queue_free(); projectiles.remove_at(q)
		var radius:=24.0 if s.tin else 15.0
		G.sfx.at("metal_hit" if s.tin else "step_hard",s.to.x,s.to.z,s.l,0 if s.tin else -2)
		G.noise(s.to.x,s.to.z,s.l,radius,"decoy")
		if G.ui and G.ui.targeting: G.ui.targeting.echo(s.to)

## Arrows reserve one carried shaft on release. Every swept segment checks
## world edges and the nearest body before damage and possible recovery.
func arrow_id()->String:
	var id:="broadhead" if known.get("arrow","arrow")=="broadhead" else "arrow"
	if count(id)>0: return id
	return "arrow" if id=="broadhead" else ("broadhead" if count("broadhead")>0 else id)
func bow_range(w:Item)->float:
	return float(w.g("rng"))*lerpf(.32,1.,draw_strength)
func _loose(w:Item)->void:
	if not aim or draw_strength<.14 or w!=bow_item:
		G.say(tr("Hold aim to draw. Fire to release."),"warn"); cd=.10; return
	var id:=arrow_id(); var ammo:=find(func(i): return i.id==id)
	if not ammo:
		G.say(tr("Out of arrows. Carve more in Crafting."),"warn"); cd=.25; return
	var distance:=Vector2(aim_at.x-x,aim_at.z-z).length()
	if distance<.45: return
	var power:=draw_strength
	var reach:=minf(maxf(distance+.16,1.),bow_range(w))
	var flat:bool=G.ui and G.ui.targeting and (G.ui.targeting.bull!=null or G.ui.targeting.hover!=null)
	var spread:=lerpf(.095,.012,power)*(1.+body.panic*.013)*(1.6 if moving>.3 else 1.)*(1.-.045*level("firearms"))
	var angle:=yaw+G.rng.randf_range(-spread,spread)
	var d:=Vector2(sin(angle),cos(angle))
	var arrow:=remove(ammo,1)
	if not arrow: return
	var n:=MeshInstance3D.new()
	n.mesh=Lib.mesh(arrow.d().model); n.rotation.y=angle; n.scale=Vector3.ONE*.94
	G.stage.vp.add_child(n); n.position=Vector3(x,y+1.35,z)
	var force:=float(w.g("dmg"))*lerpf(.26,1.,power)*(.70+.3*w.cond)*body.arm_factor()*(1.32 if id=="broadhead" else 1.)
	flights.append({"n":n,"f":Vector2(x,z),"d":d,"start":y+1.35,"range":reach,"dist":.0,"v":lerpf(10.,29.,power),"l":l,"force":force,"flat":flat,"id":id,"last":Vector2i(int(x),int(z))})
	body.stamina=maxf(.0,body.stamina-2.-power*2.2)
	draw_strength=.0; cd=float(w.g("cd")); stats.shots+=1; exert=.42
	G.sfx.at("swing",x,z,l,-10); G.sfx.at("cloth",x,z,l,-5); G.noise(x,z,l,float(w.g("noise")),"bow")
	hum.act("bow_release",1.); wear(w,.76); G.ui_dirty=true
func _arrow_tick(dt:float)->void:
	for q in range(flights.size()-1,-1,-1):
		var a:Dictionary=flights[q]
		var end:=minf(a.range,a.dist+dt*a.v)
		var start:Vector2=a.f+a.d*a.dist
		var stop:Vector2=a.f+a.d*end
		var blocked:=false
		if not G.g.projectile_clear(start,stop,a.l):
			blocked=true
			var high:=end; var low:float=a.dist
			for i in 9:
				var middle:=(high+low)*.5; var pos:Vector2=a.f+a.d*middle
				if G.g.projectile_clear(start,pos,a.l): low=middle
				else: high=middle
			end=low; stop=a.f+a.d*end
		var victim:Zeds.Z
		for enemy in G.zeds.L:
			if enemy.l!=a.l: continue
			var offset:=Vector2(enemy.x,enemy.z)-Vector2(a.f)
			var t:=offset.dot(a.d)
			if t<maxf(.12,a.dist-.03) or t>end or absf(offset.cross(a.d))>.33: continue
			if not G.g.reach(start.x,start.y,enemy.x,enemy.z,a.l): continue
			victim=enemy; end=t; stop=a.f+a.d*t
		var practice:WObj; var err:=0.
		for stand in G.sim.all("bullseye"):
			if stand.l!=a.l: continue
			var offset:=Vector2(stand.x+.5,stand.y+.5)-Vector2(a.f)
			var t:=offset.dot(a.d)
			var miss:=absf(offset.cross(a.d))
			if t<maxf(.12,a.dist-.03) or t>end or miss>.46 or not G.g.projectile_clear(start,Vector2(stand.x+.5,stand.y+.5),a.l): continue
			victim=null; practice=stand; end=t; stop=a.f+a.d*t; err=miss
		var gx:=int(stop.x); var gz:=int(stop.y)
		if Grid.inside(gx,gz) and G.nav.star.has_point(Grid.ci(gx,gz,a.l)): a.last=Vector2i(gx,gz)
		var u:=minf(1.,end/a.range); var height:float=a.start+4.905*(end/a.v)*((a.range-end)/a.v)-.2*u-(.0 if a.flat else 1.1*pow(u,10.))
		var before:Vector3=a.n.position; var after:=Vector3(stop.x,height,stop.y)
		a.n.position=after
		a.n.rotation.x=-atan2(after.y-before.y,maxf(.01,end-a.dist)); a.dist=end
		if victim==null and practice==null and not blocked and u<.99999: continue
		a.n.queue_free(); flights.remove_at(q)
		if practice:
			_score(practice,end,err)
			_land_arrow(a,stop)
			continue
		if victim:
			var dmg:float=a.force*(1.35 if victim.aware<.3 else 1.)
			G.zeds.hit(victim,dmg,a.d.x,a.d.y,.38,self); gain("firearms",4.)
			G.sfx.at("flesh",stop.x,stop.y,a.l,-6)
		else: G.sfx.at("wood_hit",stop.x,stop.y,a.l,-13)
		G.noise(stop.x,stop.y,a.l,5. if blocked else 3.,"arrow")
		var recover:float=(.82 if a.id=="broadhead" else .61) if victim else (.38 if blocked else .92)
		if G.rng.randf()<recover and G.g.walkable(a.last.x,a.last.y,a.l):
			_land_arrow(a,stop)
			if G.ui and G.ui.targeting: G.ui.targeting.echo(Vector3(a.last.x+.5,a.l*3.+.08,a.last.y+.5))
func _score(target:WObj,distance:float,error:float)->void:
	var points:=clampi(10-floori(error*21.),1,10)
	G.noise(target.x+.5,target.y+.5,target.l,4.,"practice")
	G.sfx.at("wood_hit",target.x+.5,target.y+.5,target.l,-7)
	if G.ui: G.ui.targeting.hit(target.pos()+Vector3.UP*1.17,false)
	var day:=floori(G.time/1440.)
	if int(known.get("practice_day",-1))!=day: known.practice_day=day; known.practice=0
	if distance>=3. and int(known.get("practice",0))<6:
		known.practice=int(known.get("practice",0))+1
		gain("firearms",1.+points*.24+minf(2.,distance*.16))
	known.best_range=maxf(distance,known.get("best_range",0.))
	known.hits=int(known.get("hits",0))+1
	G.say(tr("Target · %d/10   %.1f m   ·   Practice %d/6")%[points,distance,int(known.get("practice",0))],"good")
	if distance>=7. and points>=9: G.achieve("Steady hand")
func _land_arrow(a:Dictionary,stop:Vector2)->void:
	var landing:Vector2i=a.last
	for j in range(0,15):
		var v:Vector2=stop-a.d*(.15*j)
		if not Grid.inside(int(v.x),int(v.y)): continue
		if G.nav.star.has_point(Grid.ci(int(v.x),int(v.y),a.l)) and G.g.reach(stop.x,stop.y,int(v.x)+.5,int(v.y)+.5,a.l):
			landing=Vector2i(int(v.x),int(v.y)); break
	G.drop(Item.make(a.id),landing.x,landing.y,a.l)
	if G.online(): G.net._chk("g%d"%Grid.ci(landing.x,landing.y,a.l))
