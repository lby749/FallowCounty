class_name Zeds extends RefCounted
## The dead. Near ones are individuals that see, hear, remember and lose interest; distant ones are a density map that drifts.
enum {IDLE,WANDER,INVESTIGATE,ALERT,PURSUE,ATTACK,SEARCH,RETURN,DOWN}
const NAMES:=["idle","wander","investigate","alert","pursue","attack","search","return","down"]
class Z:
	var id:int; var x:float; var z:float; var l:int; var yaw:float; var hp:float; var st:=0; var t:=0.0; var kind:int; var sd:int; var blood:=.1
	var tx:=0.0; var tz:=0.0; var tl:=0; var aware:=0.0; var clip:="z_idle"; var ct:=0.0; var old:="z_idle"; var ot:=0.0; var bl:=1.0; var sp:=1.0; var pt:=0.0; var cd:=0.0; var path:PackedVector3Array; var pi:=0; var tgt=null; var fade:=1.0; var stuck:=0.0; var vx:=0.0; var vz:=0.0; var see:=false; var hx:=0.0; var hz:=0.0; var moan:=0.0; var bash:=-1; var burn:=0.0; var fast:=false
	var runner:=false; var sprint_left:=0.0; var recovery:=0.0; var windup:=0.0
var G:Game
var L:Array[Z]=[]
var corpses:=[]        # {x,z,l,yaw,kind,sd,row,box,day,blood}
var pop:=PackedFloat32Array()
var hordes:=[]         # travelling groups {x,z,dx,dz,n,t}
var RW:int=Grid.W/16
var cells:={}
var nid:=1
var frame:=0
var pursuers:=0
var kills:=0
var rng:=RandomNumberGenerator.new()
func _init(gm:Game)->void: G=gm; pop.resize(RW*RW); rng.randomize()
func seed_population(total:float,safe:Vector2)->void:
	var w:=PackedFloat32Array(); w.resize(RW*RW); var s:=0.0
	for y in RW: for x in RW:
		var cx:=x*16+8; var cy:=y*16+8; var v:=.25
		if Grid.W>Grid.CLASSIC:
			var index:=Grid.ci(cx,cy)
			if G.g.terr[index]==30: v=.0
			elif G.g.bld[index]>0: v=2.55
			elif G.g.terr[index] in [4,5,7,8]: v=1.6
			else: v=.18
		elif cx>30 and cx<255 and cy>38 and cy<248: v=1.0+maxf(0,1.0-Vector2(cx-140,cy-140).length()/85.0)*2.2
		if Vector2(cx,cy).distance_to(safe)<26: v*=.12
		elif Vector2(cx,cy).distance_to(safe)<46: v*=.55
		v*=rng.randf_range(.4,1.6); w[y*RW+x]=v; s+=v
	if Grid.W==Grid.CLASSIC:
		for i in w.size(): pop[i]=w[i]/s*total
		return
	var remainder:=rng.randf()
	for i in w.size():
		remainder+=w[i]/s*total
		pop[i]=floorf(remainder); remainder-=pop[i]
func total()->int:
	var t:=float(L.size())
	for p in pop: t+=p
	for h in hordes: t+=h.n
	return int(t)
func spawn(x:float,z:float,l:int)->Z:
	var a:=Z.new(); a.id=nid; nid+=1; a.x=x; a.z=z; a.l=l; a.yaw=rng.randf()*TAU; a.hp=rng.randf_range(80,135); a.sd=1+rng.randi()%4000; a.kind=rng.randi()%Crowd.KINDS.size()
	if a.kind==11 and rng.randf()<.8: a.kind=rng.randi()%11
	a.runner=(absi(hash([a.sd,int(G.cfg.seed),"rush"]))%10000)<roundi(float(G.cfg.rush)*100.)
	a.sp=rng.randf_range(.78,1.16)*float(G.cfg.zspeed); a.fast=not G.outbreak.scheduled and float(G.cfg.zspeed)>1.6; a.blood=rng.randf()*.55; a.ct=rng.randf()*3; a.hx=x; a.hz=z; a.t=rng.randf()*6; a.pt=rng.randf()*.4; a.moan=rng.randf()*14; L.append(a); return a
func region(x:float,z:float)->int: return clampi(int(z)>>4,0,RW-1)*RW+clampi(int(x)>>4,0,RW-1)
## moves people between the density map and live individuals as the player travels
func stream(pts:Array,first:=false)->void:
	if G.client(): return
	for i in range(L.size()-1,-1,-1):
		var a:=L[i]; var d:=999.0
		for p in pts: d=minf(d,maxf(absf(a.x-p.x),absf(a.z-p.y)))
		if d>82 or (d>66 and a.st in [IDLE,WANDER,RETURN]): pop[region(a.x,a.z)]+=1.0; L.remove_at(i)
	for p in pts: _stream_at(p.x,p.y,pts,first)
func _stream_at(px:float,pz:float,pts:Array,first:bool)->void:
	if G.outbreak.safe(): return
	var cx:=int(px)>>4; var cy:=int(pz)>>4
	var slots:=G.outbreak.headroom(px,pz)
	if slots<=0: return
	for y in range(maxi(0,cy-3),mini(RW,cy+4)): for x in range(maxi(0,cx-3),mini(RW,cx+4)):
		var i:=y*RW+x; var ring:=maxi(absi(x-cx),absi(y-cy))
		if pop[i]<1.0 or L.size()>=int(G.cfg.zmax) or (ring<2 and not first): continue
		for q in mini(int(pop[i]),mini(14,slots)):
			for tr in 8:
				var gx:=x*16+rng.randi()%16; var gy:=y*16+rng.randi()%16
				if not Grid.inside(gx,gy) or not G.outbreak.affected(gx,gy): continue
				var l:=0; var b=G.g.bld[Grid.ci(gx,gy)]
				if b>0:
					if rng.randf()<.62 and not first: continue
					if rng.randi()%3==0 and G.g.fl[Grid.ci(gx,gy,1)]>0: l=1
				if not G.nav.star.has_point(Grid.ci(gx,gy,l)) or pts.any(func(p): return Vector2(gx-p.x,gy-p.y).length()<(16.0 if first else 24.0)): continue
				if G.safe_bld>0 and b==G.safe_bld: continue
				spawn(gx+.5,gy+.5,l); pop[i]-=1.0; slots-=1; break
		if slots<=0: return
## every ten game minutes: diffusion, drift toward noise, travelling hordes
func migrate()->void:
	if G.outbreak.safe():
		for i in G.sound_heat.size(): G.sound_heat[i]*=.84
		return
	var n:=pop.duplicate(); var k:=.012*float(G.cfg.migrate)*G.outbreak.weight()
	for y in RW: for x in RW:
		var i:=y*RW+x; var h=G.sound_heat[i]
		if pop[i]<=0.: continue
		# The streaming layer can only instantiate whole actors. A fractional
		# diffusion field across 1,600 sectors otherwise dissolves scattered
		# groups until almost every occupied sector is below one walker.
		if G.outbreak.scheduled or Grid.W>Grid.CLASSIC:
			var weights:=Vector4.ZERO
			var chance:=0.
			for d in 4:
				var a:int=x+Grid.DX[d]; var b:int=y+Grid.DY[d]
				if a<0 or b<0 or a>=RW or b>=RW: continue
				var j:=b*RW+a
				if G.g.terr[Grid.ci(a*16+8,b*16+8)]==30: continue
				weights[d]=k+clampf((G.sound_heat[j]-h)*.02,0.,.20)
				chance+=weights[d]
			if chance<=0.: continue
			for actor in int(pop[i]):
				var draw:=rng.randf()
				if draw>=chance: continue
				for d in 4:
					draw-=weights[d]
					if draw<0.:
						n[i]-=1.; n[i+Grid.DY[d]*RW+Grid.DX[d]]+=1.; break
			continue
		for d in 4:
			var a:int=x+Grid.DX[d]; var b:int=y+Grid.DY[d]
			if a<0 or b<0 or a>=RW or b>=RW: continue
			var j:=b*RW+a; var f:=pop[i]*minf(.249,k+clampf((G.sound_heat[j]-h)*.02,0,.22)); n[i]-=f; n[j]+=f
	pop=n
	for i in G.sound_heat.size(): G.sound_heat[i]*=.86
	for q in range(hordes.size()-1,-1,-1):
		var H:Dictionary=hordes[q]; H.x+=H.dx*13.0; H.z+=H.dz*13.0; H.t-=1
		if H.t<=0 or H.x<8 or H.z<8 or H.x>Grid.W-8 or H.z>Grid.H-8: pop[region(clampf(H.x,8,Grid.W-9),clampf(H.z,8,Grid.H-9))]+=H.n; hordes.remove_at(q); continue
		if (G.net.points() if G.online() else [Vector2(G.player.x,G.player.z)]).any(func(p): return p.distance_to(Vector2(H.x,H.z))<62):
			var made:=0
			for tr in 260:
				if made>=H.n or L.size()>=int(G.cfg.zmax): break
				var gx:=int(H.x+rng.randf_range(-9,9)); var gy:=int(H.z+rng.randf_range(-9,9))
				if Grid.inside(gx,gy) and G.nav.star.has_point(Grid.ci(gx,gy)) and G.g.bld[Grid.ci(gx,gy)]==0: var a:=spawn(gx+.5,gy+.5,0); a.st=INVESTIGATE; a.tx=H.x+H.dx*70; a.tz=H.z+H.dz*70; a.t=60; made+=1
			if made<H.n: pop[region(H.x,H.z)]+=H.n-made
			hordes.remove_at(q)
	if G.outbreak.allow_big() and rng.randf()<float(G.cfg.respawn)*.05*float(G.cfg.zpop)*G.outbreak.progress: var e:=rng.randi()%RW; pop[[e,(RW-1)*RW+e,e*RW,e*RW+RW-1][rng.randi()%4]]+=1.0+rng.randi()%3
func horde(n:int,tow:Vector2)->Dictionary:
	var a:=rng.randf()*TAU; var s:=Vector2(Grid.W*.5,Grid.H*.5)+Vector2(cos(a),sin(a))*(Grid.W*.5-10); s=s.clamp(Vector2(10,10),Vector2(Grid.W-10,Grid.H-10)); var d:=(tow-s).normalized(); var H:={"x":s.x,"z":s.y,"dx":d.x,"dz":d.y,"n":n,"t":ceili(s.distance_to(tow)/13.)+12}; hordes.append(H); return H
## a sound reached the world: walls muffle it, near listeners walk over, regions beyond drift
func hear(x:float,z:float,l:int,r:float)->void:
	if G.client(): G.net.send(1,["noise",snappedf(x,.1),snappedf(z,.1),l,r],false); return
	r*=float(G.cfg.zsense)*G.outbreak.senses
	for a in L:
		var d:=absf(a.x-x)+absf(a.z-z)
		if d>r*1.4 or a.st in [PURSUE,ATTACK,DOWN]: continue
		d=Vector2(a.x-x,a.z-z).length(); var e:=r
		if a.l!=l: e*=.55
		if (G.g.room[Grid.ci(int(a.x),int(a.z),a.l)]>0)!=(G.g.room[Grid.ci(clampi(int(x),0,Grid.W-1),clampi(int(z),0,Grid.W-1),l)]>0): e*=.62
		if d<e: var j:=1.0+d*.12; a.tx=clampf(x+rng.randf_range(-j,j),2,Grid.W-3); a.tz=clampf(z+rng.randf_range(-j,j),2,Grid.W-3); a.tl=l; a.st=INVESTIGATE; a.t=10+d*1.3; a.path=PackedVector3Array(); a.pi=0; a.aware=minf(1.0,a.aware+.25)
func set_clip(a:Z,c:String)->void:
	if a.clip!=c: a.old=a.clip; a.ot=a.ct; a.clip=c; a.bl=0.0; if not Lib.humans.clips[c][2]: a.ct=0.0
func tick(dt:float)->void:
	frame+=1; var p=G.player; pursuers=0; var g=G.g; var nav=G.nav
	if frame&1:
		cells.clear()
		for a in L:
			var k:=a.l*Grid.N+int(a.z)*Grid.W+int(a.x)
			if cells.has(k): cells[k].append(a)
			else: cells[k]=[a]
	var sight=G.sight_to_player(); var hub:=not L.is_empty()
	for idx in range(L.size()-1,-1,-1):
		var a:=L[idx]; var dx=p.x-a.x; var dz=p.z-a.z; var d2=dx*dx+dz*dz
		if a.runner:
			a.recovery=maxf(0.,a.recovery-dt)
			a.sprint_left=maxf(0.,a.sprint_left-dt)
			if a.st!=PURSUE: a.sprint_left=0.; a.windup=0.
		a.ct+=dt*(1.0 if a.clip!="z_walk" else a.sp*(1.55 if a.st==PURSUE else 1.0)); a.cd-=dt; a.t-=dt; a.bl=minf(1.0,a.bl+dt*5.0); a.moan-=dt
		if a.burn>0: a.burn-=dt; a.hp-=dt*14; if a.hp<=0: _die(a,idx,false); continue
		if a.st==DOWN:
			if a.t<=0:
				if a.clip=="knockback": set_clip(a,"getup"); a.t=1.5
				else: a.st=PURSUE if a.aware>.5 else SEARCH; a.t=8
			continue
		if a.moan<=0: a.moan=rng.randf_range(5,17) if a.st in [PURSUE,ATTACK] else rng.randf_range(12,40); if d2<900: G.sfx.at("z_moan",a.x,a.z,a.l,-4 if a.st==PURSUE else -11)
		# --- perception, a few times per second each
		a.pt-=dt
		if a.pt<=0:
			a.pt=.22+.02*float(a.id%9) if d2<900 else .7; _perceive(a,d2,sight)
		var want:=0.0; var gx:=0.0; var gz:=0.0; var tgt=a.tgt
		match a.st:
			IDLE:
				set_clip(a,"z_idle")
				if a.t<=0:
					if rng.randf()<.55: a.st=WANDER; a.t=rng.randf_range(3,9); var an:=rng.randf()*TAU; a.tx=a.x+cos(an)*7; a.tz=a.z+sin(an)*7
					else: a.t=rng.randf_range(3,11); a.yaw+=rng.randf_range(-1,1)
			WANDER,RETURN:
				gx=a.tx-a.x; gz=a.tz-a.z; want=.55
				if a.t<=0 or gx*gx+gz*gz<.5: a.st=IDLE; a.t=rng.randf_range(2,9)
			ALERT:
				a.yaw=lerp_angle(a.yaw,atan2(a.tx-a.x,a.tz-a.z),dt*4); set_clip(a,"z_idle")
				if a.t<=0: a.st=PURSUE if a.aware>=1.0 else INVESTIGATE; a.t=9
			INVESTIGATE,SEARCH:
				var v:=_route(a,a.tx,a.tz,a.tl); gx=v.x; gz=v.y; want=.8 if a.st==INVESTIGATE else .7
				if Vector2(a.tx-a.x,a.tz-a.z).length_squared()<2.2 or a.t<=0:
					if a.st==INVESTIGATE: a.st=SEARCH; a.t=rng.randf_range(7,15)
					elif a.t<=0: a.st=RETURN; a.t=14; a.tx=a.hx+rng.randf_range(-5,5); a.tz=a.hz+rng.randf_range(-5,5); a.aware=0; a.tgt=null
					if a.st==SEARCH: a.tx=clampf(a.x+rng.randf_range(-6,6),2,Grid.W-3); a.tz=clampf(a.z+rng.randf_range(-6,6),2,Grid.W-3); a.tl=a.l; a.path=PackedVector3Array()
			PURSUE:
				pursuers+=1; want=1.0
				if tgt==null: a.st=SEARCH; a.t=9; continue
				var ex:float=tgt.x-a.x; var ez:float=tgt.z-a.z; var e2:=ex*ex+ez*ez
				if a.see: a.tx=tgt.x; a.tz=tgt.z; a.tl=tgt.l; a.t=6.5
				if a.see and e2<1.0 and a.l==tgt.l and G.g.reach(a.x,a.z,tgt.x,tgt.z,a.l): a.st=ATTACK; a.t=.5; set_clip(a,"z_scratch"); a.ct=.25; a.cd=.55; continue
				if a.runner and not a.fast and G.outbreak.rush_fraction>0. and (G.outbreak.rush_fraction>=1. or (a.sd%100)<100.*G.outbreak.rush_fraction):
					if not a.see or a.l!=tgt.l or e2>225:
						a.sprint_left=0.; a.windup=0.
					elif a.windup>0.:
						a.windup-=dt
						a.yaw=lerp_angle(a.yaw,atan2(ex,ez),dt*10)
						if a.windup<=0.:
							a.sprint_left=1.95; a.recovery=8.0
						else: continue
					elif a.recovery<=0. and e2>=12.25 and e2<=105.0 and G.g.reach(a.x,a.z,tgt.x,tgt.z,a.l):
						a.windup=.53; a.recovery=1.5; a.ct=0.
						set_clip(a,"z_scratch"); G.sfx.at("z_moan",a.x,a.z,a.l,-2)
						continue
				if tgt==p and a.see and nav.field_dir(int(a.x),int(a.z),a.l)<4 and not (e2<30 and nav.clear(a.x,a.z,a.tx,a.tz,a.l)):
					var fd=nav.field_dir(int(a.x),int(a.z),a.l); gx=int(a.x)+Grid.DX[fd]+.5-a.x; gz=int(a.z)+Grid.DY[fd]+.5-a.z
				else: var v:=_route(a,a.tx,a.tz,a.tl); gx=v.x; gz=v.y
				if not a.see and (a.t<=0 or Vector2(a.tx-a.x,a.tz-a.z).length_squared()<1.4): a.st=SEARCH; a.t=rng.randf_range(9,19); a.path=PackedVector3Array(); a.aware=.6
			ATTACK:
				if tgt==null or not tgt.alive(): a.st=SEARCH; a.t=8; a.tgt=null; continue
				var ex:float=tgt.x-a.x; var ez:float=tgt.z-a.z; a.yaw=lerp_angle(a.yaw,atan2(ex,ez),dt*7)
				if a.cd<=0:
					if ex*ex+ez*ez<1.35 and a.l==tgt.l and G.g.reach(a.x,a.z,tgt.x,tgt.z,a.l): tgt.bitten(a)
					a.cd=rng.randf_range(1.15,1.7); a.ct=.2
				if ex*ex+ez*ez>1.9 or a.l!=tgt.l or not G.g.reach(a.x,a.z,tgt.x,tgt.z,a.l): a.st=PURSUE; a.t=6
		# --- steering
		if want>0.0 and (gx!=0.0 or gz!=0.0):
			var ln:=sqrt(gx*gx+gz*gz); gx/=ln; gz/=ln
			if (frame+a.id)%3==0:
				var sx:=0.0; var sz:=0.0; var ck:=a.l*Grid.N+int(a.z)*Grid.W+int(a.x)
				for q in [0,1,-1,Grid.W,-Grid.W]:
					var arr=cells.get(ck+q)
					if arr==null: continue
					for b in arr:
						if b==a: continue
						var ox:float=a.x-b.x; var oz:float=a.z-b.z; var o2:=ox*ox+oz*oz
						if o2<.5: var w:=(.72-sqrt(o2))*2.4; sx+=ox*w+(.02 if a.id>b.id else -.02); sz+=oz*w
				a.vx=clampf(sx,-1,1); a.vz=clampf(sz,-1,1)
			var rushing:=a.sprint_left>0 and a.st==PURSUE
			var s=want*a.sp*(4.6 if a.fast and G.outbreak.rush_fraction>0. else (4.48 if rushing else 1.4))*G.zed_weather*G.outbreak.walkers; var mx=(gx*s+a.vx)*dt; var mz=(gz*s+a.vz)*dt; var r=nav.move(a.x,a.z,a.l,mx,mz,.24)
			var mv:=absf(r.x-a.x)+absf(r.y-a.z)
			if r.w>=0.0:
				a.sprint_left=0.0
				_obstacle(a,int(r.w),dt,want)
				# The vault sets a new cell and get-up pose. The pre-vault
				# collision result is stale and must not pull the body back.
				if a.st==DOWN: continue
			else: a.bash=-1; a.stuck=maxf(0,a.stuck-dt)
			if mv<s*dt*.3: a.stuck+=dt; if a.stuck>1.6: a.stuck=0; a.path=PackedVector3Array(); if a.st in [WANDER,RETURN]: a.t=0
			a.x=r.x; a.z=r.y; a.l=int(r.z); a.yaw=lerp_angle(a.yaw,atan2(gx,gz),dt*5.0)
			if a.bash<0: set_clip(a,"sprint" if (a.fast or rushing) and want>=1.0 else "z_walk")
## picks a heading toward a goal: straight if open, otherwise along a cached route
func _route(a:Z,tx:float,tz:float,tl:int)->Vector2:
	var dx:=tx-a.x; var dz:=tz-a.z
	if a.l==tl and dx*dx+dz*dz<160 and (frame+a.id)%8!=0 and a.path.is_empty(): return Vector2(dx,dz)
	if a.l==tl and dx*dx+dz*dz<160 and G.nav.clear(a.x,a.z,tx,tz,a.l): a.path=PackedVector3Array(); return Vector2(dx,dz)
	if a.path.is_empty():
		var p=G.nav.path(a.x,a.z,a.l,tx,tz,tl)
		if p.size()==1 and p[0]==Vector3.INF: return Vector2(dx,dz)
		if p.is_empty(): return Vector2(dx,dz)
		a.path=p; a.pi=0
	while a.pi<a.path.size() and Vector2(a.path[a.pi].x-a.x,a.path[a.pi].z-a.z).length_squared()<.16: a.pi+=1
	if a.pi>=a.path.size(): a.path=PackedVector3Array(); return Vector2(dx,dz)
	return Vector2(a.path[a.pi].x-a.x,a.path[a.pi].z-a.z)
func _perceive(a:Z,d2:float,sight:float)->void:
	var best=null; var bd:=9999.0; var p=G.player; var s2:=float(G.cfg.zsense)*G.outbreak.senses
	if p.alive() and not G.god:
		var d:=sqrt(d2); var rng2:=sight*s2; var f:=0.0
		if a.l==p.l or absf(p.y-a.l*3.0)<2.0:
			if d<rng2:
				var fx:=sin(a.yaw); var fz:=cos(a.yaw); var cs=((p.x-a.x)*fx+(p.z-a.z)*fz)/maxf(d,.01)
				if cs>.15 or d<1.5 or a.st==PURSUE:
					if G.g.los(a.x,a.z,p.x,p.z,p.l): f=clampf(1.35-d/rng2,.12,1.2)
			if d<1.1 and not p.crouch and G.g.los(a.x,a.z,p.x,p.z,a.l): f=maxf(f,.9)
		if f>0:
			a.aware=minf(1.3,a.aware+f*(.55 if p.crouch else 1.0))
			if a.aware>=1.0: best=p; bd=d
		else: a.aware=maxf(0,a.aware-.05)
	for n in G.npcs.L:
		if not n.alive() or n.l!=a.l: continue
		var d:float=Vector2(n.x-a.x,n.z-a.z).length()
		if d<minf(bd-2.0,11.0) and G.g.los(a.x,a.z,n.x,n.z,a.l): best=n; bd=d
	if G.online(): for m in G.net.mates.values():
		if not m.alive() or m.l!=a.l: continue
		var d:float=Vector2(m.x-a.x,m.z-a.z).length(); var far:=sight*s2*(.5 if m.crouch else 1.0)
		if d<minf(bd-1.0,far) and ((m.x-a.x)*sin(a.yaw)+(m.z-a.z)*cos(a.yaw)>d*.15 or d<1.5 or a.st==PURSUE) and G.g.los(a.x,a.z,m.x,m.z,a.l):
			a.aware=minf(1.3,a.aware+clampf(1.35-d/far,.12,1.2)*(.55 if m.crouch else 1.0))
			if a.aware>=1.0: best=m; bd=d
	a.see=best!=null
	if best!=null:
		a.tgt=best
		if not a.st in [PURSUE,ATTACK,DOWN]:
			var was:=a.st; a.st=ALERT if was in [IDLE,WANDER] and rng.randf()<.6 else PURSUE; a.t=.45 if a.st==ALERT else 7.0; a.tx=best.x; a.tz=best.z; a.tl=best.l; a.path=PackedVector3Array()
			if best==p: G.sfx.at("z_attack",a.x,a.z,a.l,-5); G.noise(a.x,a.z,a.l,7,"groan",false)
	elif a.aware>.35 and a.st in [IDLE,WANDER]: a.st=ALERT; a.t=.8; a.tx=p.x; a.tz=p.z; a.tl=p.l
func _obstacle(a:Z,d:int,dt:float,want:float)->void:
	var k:=Grid.edge_key(int(a.x),int(a.z),a.l,d); var kd=G.g.kind(k)
	if not a.st in [PURSUE,INVESTIGATE,SEARCH] or not G.g.blocked(k): return
	if kd==Grid.LOWFENCE or (kd==Grid.WINDOW and (G.g.rec(k).broken or G.g.rec(k).open) and int(G.g.rec(k).plank)==0):
		a.stuck+=dt*.6
		if a.stuck>1.3: _hop(a,d)
		return
	if kd in [Grid.DOOR,Grid.WINDOW,Grid.GARAGE,Grid.GATE,Grid.FENCE] or (kd==Grid.WALL and G.g.edges.has(k)):
		if want<.75 and kd in [Grid.FENCE,Grid.GARAGE]: return
		a.bash=k; a.stuck=0; set_clip(a,"z_scratch")
		if a.cd<=0: a.cd=rng.randf_range(1.0,1.6); a.ct=.3; G.hurt_edge(k,rng.randf_range(5,11)*G.outbreak.damage,a.x,a.z)
func _hop(a:Z,d:int)->void:
	a.stuck=0; var nx=int(a.x)+Grid.DX[d]; var ny=int(a.z)+Grid.DY[d]
	if Grid.inside(nx,ny) and G.g.solid[Grid.ci(nx,ny,a.l)]==0 and G.g.walkable(nx,ny,a.l): a.bash=-1; a.x=nx+.5; a.z=ny+.5; a.st=DOWN; a.t=.7; set_clip(a,"getup"); a.ct=.6; a.path=PackedVector3Array()
## returns true when the blow kills
func hit(a:Z,dmg:float,dx:float,dz:float,kb:float,by=null)->bool:
	dmg/=G.outbreak.toughness
	if by==G.player and G.ui and G.ui.targeting:
		G.ui.targeting.hit(Vector3(a.x,G.g.ground_y(a.x,a.z,a.l)+1.15,a.z),a.hp<=dmg*(1.7 if a.st==DOWN else 1.0))
	if G.client(): G.view_fx.blood(Vector3(a.x,G.g.ground_y(a.x,a.z,a.l)+1.2,a.z),dx,dz,dmg); return G.net.zhit(a,dmg*G.outbreak.toughness,dx,dz,kb,by!=null)
	a.windup=0.; a.sprint_left=0.; a.recovery=maxf(a.recovery,2.3)
	a.hp-=dmg*(1.7 if a.st==DOWN else 1.0); a.blood=minf(.98,a.blood+dmg*.004); G.view_fx.blood(Vector3(a.x,G.g.ground_y(a.x,a.z,a.l)+1.2,a.z),dx,dz,dmg)
	if a.hp<=0:
		var i:=L.find(a); if i>=0: _die(a,i,by!=null and not by is Net.Mate)
		return true
	var r=G.nav.move(a.x,a.z,a.l,dx*kb*.5,dz*kb*.5,.24); a.x=r.x; a.z=r.y; a.l=int(r.z); a.aware=1.2
	if by!=null: a.tgt=by; a.tx=by.x; a.tz=by.z; a.tl=by.l
	if a.st!=DOWN:
		if kb*rng.randf()>.62 or dmg>75: a.st=DOWN; a.t=1.0+rng.randf()*.9; set_clip(a,"knockback")
		else: a.cd=maxf(a.cd,.7); set_clip(a,"hit_chest"); a.st=ALERT; a.t=.42; a.aware=1.2
	return false
func _die(a:Z,i:int,credit:bool)->void:
	L.remove_at(i); G.sfx.at("z_die",a.x,a.z,a.l,-6); if credit: kills+=1
	var b:=ItemBox.new("corpse",30); b.name="Corpse"; corpses.append({"x":a.x,"z":a.z,"l":a.l,"yaw":a.yaw,"kind":a.kind,"sd":a.sd,"t":0.0,"box":b,"day":G.time,"blood":maxf(a.blood,.5),"open":false})
	if corpses.size()>260: corpses.pop_front()
func draw(cr:Crowd,dt:float)->void:
	var p=G.player; var px=p.x; var pz=p.z; cr.begin(); var lim=G.see_far
	for a in L:
		var dx=a.x-px; var dz=a.z-pz
		if dx*dx+dz*dz>2700: a.fade=1.0; continue
		var vis=G.can_see(a.x,a.z,a.l,lim); a.fade=clampf(a.fade+(-dt*4.5 if vis else dt*3.0),0,1)
		if not vis and (p.l!=a.l or not G.g.los(p.x,p.z,a.x,a.z,p.l)): a.fade=1.0
		if a.fade>=1.0: continue
		var ra:=Lib.row(a.clip,a.ct); var y=G.g.ground_y(a.x,a.z,a.l)
		if a.fade>.02: cr.push(a.kind,Vector3(a.x,y,a.z),a.yaw,.94+(a.sd%13)*.01,ra,ra,-a.fade,float(a.sd)+a.blood*.95)
		else: cr.push(a.kind,Vector3(a.x,y,a.z),a.yaw,.94+(a.sd%13)*.01,ra,Lib.row(a.old,a.ot),1.0-a.bl,float(a.sd)+a.blood*.95)
	for c in corpses:
		var dx:float=c.x-px; var dz:float=c.z-pz
		if dx*dx+dz*dz>2700 or c.l>p.l or (c.l==0 and G.g.bld[Grid.ci(int(c.x),int(c.z))]!=G.in_bld and G.g.bld[Grid.ci(int(c.x),int(c.z))]!=0): continue
		if not G.god_eye and not G.g.los(p.x,p.z,c.x,c.z,c.l): continue
		c.t+=dt; cr.push(c.kind,Vector3(c.x,G.g.ground_y(c.x,c.z,c.l)+.02,c.z),c.yaw,.97,Lib.row("death",c.t),0,0,float(c.sd)+c.blood)
	cr.finish()
func save()->Dictionary: return {"move_state":rng.state,"pop":pop,"hordes":hordes,"kills":kills,"z":L.map(func(a): return [a.x,a.z,a.l,a.yaw,a.hp,a.st,a.kind,a.sd,a.blood,a.tx,a.tz,a.tl,a.aware,a.runner,a.sp,a.recovery]),"c":corpses.map(func(c): var q:Dictionary=c.duplicate(); q.box=c.box.save(); return q)}
func load_from(s:Dictionary)->void:
	pop=s.pop; hordes=s.hordes; kills=s.kills; L.clear(); corpses.clear()
	for q in s.z: var a:=spawn(q[0],q[1],q[2]); a.yaw=q[3]; a.hp=q[4]; a.st=q[5] if q[5] in [IDLE,WANDER,INVESTIGATE,SEARCH] else SEARCH; a.t=8; a.kind=q[6]; a.sd=q[7]; a.blood=q[8]; a.tx=q[9]; a.tz=q[10]; a.tl=q[11]; a.aware=q[12]; if q.size()>=16: a.runner=q[13]; a.sp=q[14]; a.recovery=q[15]
	for c in s.c: c.box=ItemBox.load_from(c.box); corpses.append(c)
	if s.has("move_state"): rng.state=s.move_state
