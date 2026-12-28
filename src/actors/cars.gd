class_name Cars extends RefCounted
## Vehicles: a kinematic bicycle model with fuel, battery, wear, collisions against the lattice, storage, towing and noise.
class Car:
	var ride_y:=0.
	var pitch_body:=0.
	var lean:=0.
	var rev:=0.
	var loose:=false
	var road_phase:=0.
	var id:int; var type:String; var x:float; var z:float; var yaw:float; var v:=0.0; var steer:=0.0; var colour:=0; var fuel:=0.0; var batt:=1.0; var parts:={"engine":.5,"battery":.5,"tires":.5,"brakes":.5}
	var trunk:ItemBox; var locked:=false; var key:=false; var hot:=false; var eng:=false; var lamp:=false; var alarm:=false; var vis:CarVisual; var occ:=[]; var tow=null; var towed=null; var roll:=0.0; var snd:=0.0; var body:=1.0; var hit_cd:=0.0; var drv:=-1; var nx:=0.0; var nz:=0.0; var nyaw:=0.0; var G
	func d()->Dictionary: return CarVisual.defs()[type]
	func half()->Vector3: return vis.half
	func speed_kmh()->float: return absf(v)*3.6
	func assault(a)->void:
		body=maxf(0,body-.012); G.sfx.at("metal_hit",x,z,0,-6)
		if body<.35 and randf()<.25: var p=G.player; p.car=null; p.x=x+cos(yaw)*1.6; p.z=z-sin(yaw)*1.6; eng=false; G.cars.park(self); G.say(tr("They tore the door open!"),"bad")
var G:Game
var L:=[]
var nid:=1
func _init(gm:Game)->void: G=gm
func add(type:String,x:float,z:float,yaw:float,q:float)->Car:
	var rolls:=RandomNumberGenerator.new(); rolls.seed=hash([int(G.cfg.seed),nid,"car"])
	var c:=Car.new(); c.G=G; c.id=nid; nid+=1; c.type=type; c.x=x; c.z=z; c.yaw=yaw; c.colour=c.id*7+3; c.parts={"engine":clampf(q+rolls.randf_range(-.25,.2),.0,1),"battery":clampf(q+rolls.randf_range(-.4,.2),0,1),"tires":clampf(q+rolls.randf_range(-.2,.3),.05,1),"brakes":clampf(q+rolls.randf_range(-.2,.3),.1,1)}; c.batt=c.parts.battery; c.body=clampf(q+.25,.15,1); c.fuel=float(c.d().tank)*rolls.randf()*.45*(1.0 if q>.2 else .2); c.locked=rolls.randf()<.35; c.key=rolls.randf()<.30; _vis(c); L.append(c); park(c); return c
func _align(c:Car)->void:
	var g:=G.g
	var up:=Vector3(g.altitude(c.x-.8,c.z)-g.altitude(c.x+.8,c.z),1.6,g.altitude(c.x,c.z-.8)-g.altitude(c.x,c.z+.8)).normalized()
	var right:=up.cross(Vector3(sin(c.yaw),0,cos(c.yaw))).normalized()
	c.vis.basis=Basis(right,up,right.cross(up))
func _vis(c:Car)->void: c.vis=CarVisual.new().setup(c.type,c.colour,.75-.6*c.body); G.stage.vp.add_child(c.vis); c.vis.position=Vector3(c.x,G.g.altitude(c.x,c.z),c.z); _align(c)
func box(c:Car)->ItemBox:
	if c.trunk==null: c.trunk=ItemBox.new("trunk",float(c.d().trunk)); c.trunk.name="Trunk"; var r:=RandomNumberGenerator.new(); r.seed=hash([int(G.cfg.seed),"trunk",c.id]); Loot.fill(c.trunk,"trunk","",r,float(G.cfg.loot),G.sim.day(),9,int(G.cfg.world))
	return c.trunk
func corners(c:Car,g:=0.0)->Array:
	var h:=c.half(); var f:=Vector2(sin(c.yaw),cos(c.yaw)); var s:=Vector2(f.y,-f.x); var o:=[]
	for q in [[1,1],[1,0],[1,-1],[0,1],[0,-1],[-1,1],[-1,0],[-1,-1]]: o.append(Vector2(c.x,c.z)+f*q[0]*(h.z*.94+g)+s*q[1]*(h.x*.86+g))
	return o
func park(c:Car)->void:
	unpark(c); var h:=c.half(); var f:=Vector2(sin(c.yaw),cos(c.yaw)); var s:=Vector2(f.y,-f.x); var seen:={}
	for a in range(-4,5): for b in [-.62,0.0,.62]:
		var p=Vector2(c.x,c.z)+f*h.z*.86*a/4.0+s*h.x*b; var i:=Grid.ci(clampi(int(p.x),1,Grid.W-2),clampi(int(p.y),1,Grid.W-2))
		if not seen.has(i) and G.g.solid[i]==0: seen[i]=true; G.g.solid[i]=1; c.occ.append(i); G.g.nav_dirty.append(i)
func unpark(c:Car)->void:
	for i in c.occ: G.g.solid[i]=0; G.g.nav_dirty.append(i)
	c.occ.clear()
func has_key(c:Car)->bool:
	return G.player.find(func(item): return item.id=="ignitionkey" and item.text==str(c.id))!=null
func can_start(c:Car)->String:
	if c.parts.engine<.06: return "The engine is ruined."
	if c.batt<.08 or c.parts.battery<.05: return "The battery is dead."
	if c.fuel<=.01: return "The tank is empty."
	if not c.key and not c.hot and not has_key(c): return "No key. It could be hotwired."
	return ""
func needs_key(c:Car)->bool:
	return not c.key and not c.hot and not has_key(c)
func trained()->bool:
	var p:=G.player
	return p.level("electrical")>=1 or p.level("mechanics")>=2 or p.occ=="burglar"
func hotwire_hint()->String:
	var p:=G.player
	return tr("Your skills · Electrical %d / Mechanics %d")%[p.level("electrical"),p.level("mechanics")]+("\n"+tr("Needs Electrical 1, Mechanics 2, or a burglar's experience.") if not trained() else "\n"+tr("Press Hotwire, wait for completion, then press %s to start.")%Keys.name_of("engine"))
func hotwire(c:Car)->void:
	var p:=G.player
	if p.busy() or not needs_key(c) or not trained(): return
	var allowed:=func(): return not p.rider and absf(c.v)<.3 and not c.eng and (p.car==c or (not p.car and p.l==0 and Vector2(p.x-c.x,p.z-c.z).length()<=c.half().z+1.5))
	if not allowed.call():
		G.say(tr("Stop and stay beside this vehicle or in the driver's seat."),"warn"); return
	if G.ui.wins.has("car"): G.ui.shut(G.ui.wins.car)
	p.start(tr("Hotwiring"),maxf(2.,9.-p.level("electrical")),func():
		c.hot=true
		var issue:=can_start(c)
		G.say(tr("The ignition is bypassed.")+"  "+(tr(issue) if issue!="" else tr("Press %s to start the engine.")%Keys.name_of("engine")),"good" if issue=="" else "warn")
	,{"snd":"tools","noise":5,"xp":["electrical",12],"check":allowed})
func toggle(c:Car)->void:
	if G.player.rider: return
	if c.eng: c.eng=false; G.sfx.at("metal_hit",c.x,c.z,0,-16); return
	if needs_key(c) and G.player.car==c:
		if not G.player.busy(): G.ui.open("car",c)
		return
	var e:=can_start(c)
	if e!="": G.say(tr(e),"warn"); G.sfx.at("dry",c.x,c.z,0,-4); return
	c.batt-=.02
	if randf()<.55-c.parts.engine: G.say(tr("It turns over but does not catch."),"warn"); G.noise(c.x,c.z,0,16,"starter"); return
	c.eng=true; G.sfx.at("starter",c.x,c.z,0,-4.); G.noise(c.x,c.z,0,24,"engine")
func tick(dt:float,ctl:Dictionary)->void:
	for c in L:
		if c.drv>=0 and G.online() and c.drv!=G.net.slot: G.net.car_tick(c,dt); continue
		var mine:bool=G.player.car==c and not G.player.rider
		if not mine and not c.eng and absf(c.v)<.02 and c.towed==null and not c.alarm:
			if c.vis.visible!=(Vector2(c.x-G.player.x,c.z-G.player.z).length_squared()<4900): c.vis.visible=not c.vis.visible
			continue
		_drive(c,dt,ctl if mine else {"thr":0.0,"steer":0.0,"brake":true})
func _drive(c:Car,dt:float,k:Dictionary)->void:
	var was:=c.v; var d:=c.d(); var g=G.g; c.hit_cd-=dt; var thr:float=k.thr if c.eng else 0.0; var top=float(d.top)/3.6*(.35+.65*c.parts.engine)*(.5+.5*c.parts.tires); var i:=Grid.ci(clampi(int(c.x),1,Grid.W-2),clampi(int(c.z),1,Grid.W-2)); var off=g.terr[i]<4 or g.terr[i]==7
	if off: top*=.55 if c.type!="tractor" and c.type!="pickup" and c.type!="suv" else .8
	var mass:=float(d.mass)+(c.trunk.weight() if c.trunk else 0.0)+(float(c.tow.d().mass)*.8 if c.tow else 0.0); var acc=float(d.power)*1000.0*(.52+.48*c.parts.engine)/mass/maxf(7.0,absf(c.v)+3.0)
	var grip:=clampf((.64+.36*c.parts.tires)*(1.-G.sim.snow*.35-G.sim.wet*.16),.38,1.)
	if off: grip*=.96 if c.type in ["tractor","pickup","suv"] else .78
	c.loose=off
	var throttle:=absf(thr) if c.v*thr>=0. else 0.
	var rpm:=clampf(absf(c.v)*.024+throttle*.41+.15*fmod(absf(c.v),8.)/8.,0.,1.)
	c.rev=lerpf(c.rev,rpm,1.-exp(-dt*6.))
	acc*=grip
	if c.eng:
		var launch:=lerpf(1.,0.,smoothstep(4.,16.,absf(c.v)))
		acc=maxf(acc,launch*(4.3+2.6*c.parts.engine)*sqrt(grip)*clampf(1700./mass,.42,1.))

	if thr!=0.0:
		if signf(thr)!=signf(c.v) and absf(c.v)>.6: c.v=move_toward(c.v,0,dt*(3.0+7.0*c.parts.brakes)*(1.0-G.sim.snow*.55-G.sim.wet*.2))
		else: c.v+=thr*minf(acc,7.2)*dt*(1.0 if thr>0 else .76)
	c.v=move_toward(c.v,0,dt*(.22+absf(c.v)*(.068 if c.eng and thr==0 else .026)+(.52 if off else 0.0)+(9.0*c.parts.brakes+2.0 if k.brake else 0.0))); c.v=clampf(c.v,-minf(8.,top),top)
	c.steer=lerpf(c.steer,k.steer*(.62/(1.0+absf(c.v)*.075)),1.0-exp(-dt*6)); var wb:float=c.half().z*1.25; c.yaw+=c.v*tan(c.steer)/wb*dt*grip
	if absf(c.v)>.03:
		if c.occ.size()>0: unpark(c); if c.towed: unpark(c)
		var ox:=c.x; var oz:=c.z; c.x+=sin(c.yaw)*c.v*dt; c.z+=cos(c.yaw)*c.v*dt; var bump:=false
		if c.x<5 or c.z<5 or c.x>Grid.W-5 or c.z>Grid.H-5: bump=true
		if not bump:
			var i2:=-1
			for p in corners(c):
				i2+=1
				if G.nav.clear(ox,oz,p.x,p.y,0) or _backing_off(c,i2,ox,oz): continue
				bump=_smash(c,p)
				if bump: break
		if bump:
			c.x=ox; c.z=oz; var s:=absf(c.v)
			if s>2.5 and c.hit_cd<=0: c.hit_cd=.4; c.body=maxf(0,c.body-s*.011); c.parts.engine=maxf(0,c.parts.engine-s*.007); G.sfx.at("crash",c.x,c.z,0,2); G.noise(c.x,c.z,0,18+s*2,"crash"); G.shake(.3); if G.player.car==c and s>9: G.player.body.wound(["torso","head","l_arm"][randi()%3],s*1.4,.2,false,s*1.2 if s>14 else 0.0)
			c.v*=-.18
		for a in G.zeds.L.duplicate():
			var dx:float=a.x-c.x; var dz:float=a.z-c.z
			if a.l!=0 or dx*dx+dz*dz>16: continue
			var fw:=dx*sin(c.yaw)+dz*cos(c.yaw); var sd:=dx*cos(c.yaw)-dz*sin(c.yaw)
			if absf(fw)<c.half().z+.25 and absf(sd)<c.half().x+.2 and absf(c.v)>1.5: var s:=absf(c.v); G.zeds.hit(a,s*17.0,sin(c.yaw)*signf(c.v),cos(c.yaw)*signf(c.v),1.4,G.player if G.player.car==c else null); c.v*=.88; c.body=maxf(0,c.body-.004); G.sfx.at("flesh",a.x,a.z,0,-2)
		if G.player.car==c: G.player.stats.driven+=absf(c.v)*dt; G.player.gain("mechanics",absf(c.v)*dt*.002)
		c.parts.tires=maxf(0,c.parts.tires-absf(c.v)*dt*.0000045*(3.0 if off else 1.0))
	if c.eng:
		c.fuel-=dt*G.rate_min()*(.006+absf(thr)*.022*mass/1500.0)*float(G.cfg.needs); c.batt=minf(c.parts.battery,c.batt+dt*.002); c.parts.engine=maxf(0,c.parts.engine-dt*.000012); c.snd-=dt
		if c.snd<=0: c.snd=.9; G.noise(c.x,c.z,0,17+absf(c.v)*1.3+(1.0-c.parts.engine)*12,"engine")
		if c.fuel<=0 or c.parts.engine<.04: c.fuel=maxf(0,c.fuel); c.eng=false; G.say(tr("The engine dies."),"bad")
	elif c.lamp: c.batt=maxf(0,c.batt-dt*.0006*G.rate_min()); if c.batt<=.02: c.lamp=false
	var motion:=smoothstep(.25,6.,absf(c.v))
	c.road_phase+=absf(c.v)*dt
	var bounce:=sin(c.road_phase*2.1)+.52*sin(c.road_phase*4.31)+.26*sin(c.road_phase*8.9)
	c.ride_y=lerpf(c.ride_y,bounce*motion*(.025 if off else .009),1.-exp(-dt*23.))
	c.pitch_body=lerpf(c.pitch_body,clampf((was-c.v)/maxf(.001,dt)*.0032,-.028,.042),1.-exp(-dt*8.))
	c.lean=lerpf(c.lean,clampf(c.steer*c.v*.012,-.045,.045),1.-exp(-dt*7.))
	c.roll+=c.v*dt/.33; c.vis.position=Vector3(c.x,G.g.altitude(c.x,c.z)+c.ride_y,c.z); _align(c)
	c.vis.basis=c.vis.basis*Basis.from_euler(Vector3(c.pitch_body,0,c.lean))
	c.vis.roll(c.roll,c.steer); c.vis.lights(c.lamp or (c.alarm and int(G.real*3)%2==0),k.brake and absf(c.v)>.3); c.vis.visible=true
	if c.tow:
		var t:Car=c.tow; if t.occ.size()>0: unpark(t)
		var hk:=Vector2(c.x-sin(c.yaw)*(c.half().z+.5),c.z-cos(c.yaw)*(c.half().z+.5)); var dd:=hk-Vector2(t.x,t.z); t.yaw=lerp_angle(t.yaw,atan2(dd.x,dd.y),clampf(absf(c.v)*dt*.6,0,1)); t.x=hk.x-sin(t.yaw)*(t.half().z+.3); t.z=hk.y-cos(t.yaw)*(t.half().z+.3); t.vis.position=Vector3(t.x,G.g.altitude(t.x,t.z),t.z); _align(t); t.vis.visible=true
## A car parked with its nose already in an obstacle must still be able to pull away from it.
func _backing_off(c:Car,i:int,ox:float,oz:float)->bool:
	var side:int=[1,1,1,0,0,-1,-1,-1][i]
	if side!=0 and signf(c.v)==float(side): return false
	var nx:=c.x; var nz:=c.z; c.x=ox; c.z=oz; var was:Vector2=corners(c)[i]; c.x=nx; c.z=nz
	return not G.nav.clear(ox,oz,was.x,was.y,0)
func _smash(c:Car,p:Vector2)->bool:
	# light fences give way at speed, everything else stops the car
	var x:=int(p.x); var y:=int(p.y)
	if absf(c.v)>5:
		for q in 4:
			var e:=Grid.edge_key(x,y,0,q)
			if G.g.kind(e) in [Grid.LOWFENCE,Grid.FENCE,Grid.GATE]: G.hurt_edge(e,999,c.x,c.z); c.v*=.8; c.body-=.01; return false
	return true
func door_spot(c:Car)->Vector2:
	var origin:=Vector2(c.x,c.z)
	var side:=Vector2(cos(c.yaw),-sin(c.yaw))
	var forward:=Vector2(sin(c.yaw),cos(c.yaw))
	var width:=c.half().x; var depth:=c.half().z
	for d in [side,-side,forward,-forward]:
		var aim:Vector2=origin+d*((width if absf(d.dot(side))>.9 else depth)+.68)
		var cell:=G.nav.approach(origin,0,depth+1.0,aim)
		if not cell.is_finite(): continue
		var rel:=cell-origin
		if absf(rel.dot(side))>width+.09 or absf(rel.dot(forward))>depth+.09: return cell
	return Vector2.INF
func leave(c:Car)->void:
	var p:=G.player; var riding:=p.rider
	var pos:=door_spot(c)
	if not pos.is_finite(): G.say(tr("There is no safe place to get out."),"warn"); return
	p.car=null
	if not riding:
		c.v=0; park(c)
		if c.tow: park(c.tow)
	p.rider=false; p.x=pos.x; p.z=pos.y; p.l=0; p.y=G.g.altitude(p.x,p.z); p.vx=0; p.vz=0
func can_pull_out(c:Car)->bool:
	var front:=Vector2(sin(c.yaw),cos(c.yaw)); var side:=Vector2(front.y,-front.x)
	var origin:=Vector2(c.x,c.z)
	var h:=c.half()
	for step in 6:
		for dx in [-1.0,0.0,1.0]:
			var q:Vector2=origin+front*(h.z*.94+.43*step)+side*h.x*dx
			if not Grid.inside(int(q.x),int(q.y)): return false
			var cell:=Grid.ci(int(q.x),int(q.y))
			if not G.g.walkable(int(q.x),int(q.y),0) or (G.g.solid[cell] and not cell in c.occ): return false
			if not G.g.reach(c.x,c.z,q.x,q.y,0): return false
	return door_spot(c).is_finite()
func save()->Array: return L.map(func(c): return [c.type,c.x,c.z,c.yaw,c.colour,c.fuel,c.batt,c.parts,c.trunk.save() if c.trunk else null,c.locked,c.key,c.hot,c.lamp,c.body,c.id])
func load_from(a:Array)->void:
	for c in L: c.vis.queue_free()
	L.clear()
	for s in a: var c:=Car.new(); c.G=G; c.type=s[0]; c.x=s[1]; c.z=s[2]; c.yaw=s[3]; c.colour=s[4]; c.fuel=s[5]; c.batt=s[6]; c.parts=s[7]; c.trunk=ItemBox.load_from(s[8]) if s[8] else null; c.locked=s[9]; c.key=s[10]; c.hot=s[11]; c.lamp=s[12]; c.body=s[13]; c.id=s[14]; nid=maxi(nid,c.id+1); _vis(c); L.append(c); park(c)
