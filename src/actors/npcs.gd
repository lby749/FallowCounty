class_name Npcs extends RefCounted
## Other survivors. Each weighs its own needs, fears, job and memories, picks a task, and carries real supplies.
const FN_M:=["Marcus","Dale","Owen","Theo","Victor","Sam","Luis","Henry","Caleb","Ray"]
const FN_F:=["Ruth","Nadia","June","Carla","Imani","Grace","Tess","Olive","Rosa","Ellen"]
const LN:=["Hale","Okafor","Brandt","Reyes","Whitlock","Novak","Pell","Sato","Quinn","Mercer","Doyle","Lund"]
const JOBS:=["rest","guard","scavenge","farm","build","cook","haul","follow"]
class N:
	var id:int; var name:String; var fem:=false; var x:=0.0; var z:=0.0; var l:=0; var y:=0.0; var yaw:=0.0; var hum:Humanoid; var hp:=100.0; var hunger:=20.0; var thirst:=20.0; var fatigue:=20.0; var morale:=60.0; var skills:={}; var occ:=""; var inv:=ItemBox.new("npc",22.0); var eq:={}
	var trust:=0.0; var member:=false; var job:="scavenge"; var courage:=.5; var greed:=.5; var goal:="rebuild"; var mem:=[]; var home:=Vector3i(-1,-1,0); var task:=""; var path:PackedVector3Array; var pi:=0; var then:Callable; var wait:=0.0; var think:=0.0; var cd:=0.0; var infected:=false; var inf:=0.0; var fade:=1.0; var run:=false; var dest:=Vector3.ZERO; var spoke:=-99.0; var hurt:=false; var stuckt:=0.0; var G; var quest:={}
	func alive()->bool: return hp>0
	func bitten(a)->void:
		if randf()<.45: return
		var s:=randf(); hp-=(6+s*16)*G.outbreak.wounds; hum.act("hit_chest"); G.sfx.at("flesh",x,z,l,-5); G.view_fx.blood(Vector3(x,y+1.2,z),0,0,20)
		if s>.86 and int(G.cfg.infect)>0: infected=true
		if hp<=0: G.npcs.die(self)
var G:Game
var L:=[]
var nid:=1
var hubs:=[]
func _init(gm:Game)->void: G=gm
func populate(count:int)->void:
	if count<=0: return
	var rng:=RandomNumberGenerator.new(); rng.seed=hash([G.cfg.seed,"residents"])
	var p:=G.player; var origin:=Vector2(p.x,p.z)
	var used:={Grid.ci(int(p.x),int(p.z)):true}
	var first:=G.g.bld[Grid.ci(int(p.x),int(p.z))]
	var starter:=[]
	for y in range(int(p.z)-4,int(p.z)+5):
		for x in range(int(p.x)-4,int(p.x)+5):
			if not Grid.inside(x,y): continue
			var tile:=Grid.ci(x,y)
			if tile in used or not G.nav.star.has_point(tile) or G.g.stair[tile] or G.g.bld[tile]!=first: continue
			if not p.reaches(x+.5,y+.5,0,3.8): continue
			var dist:=origin.distance_to(Vector2(x+.5,y+.5))
			starter.append([absf(dist-1.5),x,y])
	starter.sort_custom(func(a,b): return a[0]<b[0])
	if not starter.is_empty():
		var choice:Array=starter[0]
		var friend:=spawn(choice[1]+.5,choice[2]+.5,false)
		if friend:
			friend.wait=38.; friend.trust=15.; friend.yaw=atan2(p.x-friend.x,p.z-friend.z)
			friend.quest["neighbor"]=true
			used[Grid.ci(choice[1],choice[2])]=true
	var streets:=[]
	for y in range(int(p.z)-42,int(p.z)+43):
		for x in range(int(p.x)-42,int(p.x)+43):
			if not Grid.inside(x,y): continue
			var tile:=Grid.ci(x,y)
			if G.g.bld[tile] or not G.nav.star.has_point(tile) or G.g.terr[tile] not in [4,5,7,8]: continue
			var d:=origin.distance_to(Vector2(x+.5,y+.5))
			if d>3.: streets.append([d+rng.randf()*10.,x,y])
	streets.sort_custom(func(a,b): return a[0]<b[0])
	var target:=mini(count,clampi(roundi(count*.16),2,10))
	for spot in streets:
		if L.size()>=target: break
		var x:int=spot[1]; var y:int=spot[2]
		if L.size()>4 and rng.randf()>.04: continue
		if L.any(func(n): return Vector2(n.x-x-.5,n.z-y-.5).length()<2.4): continue
		var n:=spawn(x+.5,y+.5,false)
		if n: n.wait=rng.randf_range(0.,6.); used[Grid.ci(x,y)]=true
	var camps:=[]
	for o in G.g.objs.values():
		if o.def=="tent": camps.append(o)
	camps.sort_custom(func(a,b): return a.pos().distance_squared_to(Vector3(p.x,0,p.z))<b.pos().distance_squared_to(Vector3(p.x,0,p.z)))
	# One gathering point per county region before any region gets a second.
	var spaced:=[]; var districts:={}
	for site in camps:
		var area:=G.gen.local_world(site.x,site.y) if G.gen.world==5 else G.gen.region_id(site.x,site.y) if G.gen.world>0 else int(site.x>150)
		if not districts.has(area) and spaced.size()<(4 if G.gen.world==5 else 3):
			districts[area]=true; spaced.append(site)
	for site in camps:
		if site not in spaced and spaced.size()<(4 if G.gen.world==5 else 3): spaced.append(site)
	camps=spaced
	var quota:=mini(camps.size(),maxi(1,count/12))
	for j in quota:
		if L.size()>=count: break
		var tent:WObj=camps[j]
		tent.st.camp=j+1; tent.st.relief=0; hubs.append(tent)
		for shift in 2:
			if L.size()>=count: break
			var camper:=spawn(tent.x-1.5+shift*4.,tent.y+1.5,false)
			if not camper: continue
			camper.inv.add(Item.make("plank",2)); camper.inv.add(Item.make("nails",5))
			camper.quest.camp=tent.id; camper.trust=20; camper.wait=2.
			camper.home=Vector3i(int(camper.x),int(camper.z),0)
			camper.inv.add(Item.make("bandage",2))
			camper.inv.add(Item.make(["rope","scrapmetal","battery","arrow"][(j+shift)%4],4))
			used[Grid.ci(int(camper.x),int(camper.z))]=true
	var blocks:=[]
	for b in G.g.blds.slice(1):
		if b.id==first or b.plan in ["shed","barn"]: continue
		blocks.append(b)
		if b.plan in ["clinic","apartment","grocery","hardware","fire","school","diner"]: blocks.append(b)
	for q in count*5:
		if L.size()>=count or blocks.is_empty(): break
		var b:Dictionary=blocks[rng.randi()%blocks.size()]
		var cell:=G.nav.near_free(b.x+rng.randi_range(1,b.w-2),b.y+rng.randi_range(1,b.h-2),0,5)
		if cell<0 or cell in used or G.nav.star.get_point_connections(cell).is_empty(): continue
		var pt:=Grid.cell_of(cell)
		var n:=spawn(pt.x+.5,pt.y+.5,not G.outbreak.safe() and rng.randf()<.12)
		if n: used[cell]=true; n.think=rng.randf_range(.3,5.)
func spawn(x:float,z:float,hurt:bool)->N:
	var c=G.free_near(x,z)
	if c==Vector2.ZERO: return null
	var n:=N.new(); n.G=G; n.id=nid; nid+=1; n.fem=randf()<.5; n.name=(FN_F if n.fem else FN_M).pick_random()+" "+LN.pick_random(); n.x=c.x; n.z=c.y; n.courage=randf_range(.15,.95); n.greed=randf(); n.hunger=randf_range(5,60); n.thirst=randf_range(5,60); n.fatigue=randf_range(5,70); n.goal=["rebuild","find family","stay alive","leave the county"].pick_random()
	var oc:Array=G.people.o.keys(); n.occ=oc.pick_random()
	for k in Player.SKILLS: n.skills[k]=randi()%3
	for e in str(G.people.o[n.occ][3]).split(",",false): n.skills[e.get_slice(":",0)]=int(e.get_slice(":",1))+1
	for i in ["top","legs","feet"]: n.eq[i]=Item.make({"top":["shirt","hoodie","sweater","workvest","leatherjacket","winterjacket"],"legs":["jeans","cargo","overalls","trousers"],"feet":["boots","shoes"]}[i].pick_random())
	if randf()<.6: n.eq.back=Item.make(["schoolbag","backpack","duffel"].pick_random())
	n.eq.primary=Item.make(["ballbat","crowbar","hatchet","pipe","kitchenknife","hammer","axe","spear"].pick_random())
	for i in ["beans","soup","crackers","bandage","waterbottle"]: if randf()<.6: var it:=Item.make(i,2); it.water=float(it.g("cap",0.0)); n.inv.add(it)
	if hurt: n.hp=38; n.hurt=true; n.trust=10
	_body(n); L.append(n); return n
func _body(n:N)->void:
	n.hum=Humanoid.new(); G.stage.vp.add_child(n.hum); n.hum.female=n.fem; n.hum.head=(["casual","formal","suit","worker","punk","adventurer"] if n.fem else ["casual","casual2","farmer","suit","worker","punk","adventurer"])[n.id*5%6]; n.hum.skin=[Color("c39a7c"),Color("b08466"),Color("8a5f44"),Color("5e4030")][n.id*3%4]; n.hum.hair=[Color("2a1e16"),Color("4a3220"),Color("17130f"),Color("7a5c38"),Color("6a6660")][n.id%5]; n.hum.dress(n.eq)
func die(n:N)->void:
	if not n in L: return
	n.hp=0; n.then=Callable(); L.erase(n); n.hum.queue_free(); var b:=ItemBox.new("corpse",60); b.name=n.name; b.items=n.inv.items; for s in n.eq: if n.eq[s]: b.items.append(n.eq[s])
	G.zeds.corpses.append({"x":n.x,"z":n.z,"l":n.l,"yaw":n.yaw,"kind":n.id%11,"sd":n.id*31+5,"t":0.0,"box":b,"day":G.time,"blood":.6,"open":true})
	if n.member: G.say(tr("%s is dead.")%n.name,"bad"); G.player.body.morale=maxf(0,G.player.body.morale-18); G.player.body.stress+=15
	if n.infected: var a=G.zeds.spawn(n.x,n.z,n.l); a.st=Zeds.DOWN; a.t=30; a.clip="death"
func members()->Array: return L.filter(func(n): return n.member)
func say(n:N,t:String)->void:
	if G.real-n.spoke<5: return
	n.spoke=G.real; G.bubble(n,tr(t))
func tick(dt:float)->void:
	var p=G.player
	for n in L.duplicate():
		if not n.alive(): continue
		var dx:float=n.x-p.x; var dz:float=n.z-p.z; var d2:=dx*dx+dz*dz
		if d2>9000 and not (G.online() and G.net.points().any(func(q): return q.distance_squared_to(Vector2(n.x,n.z))<9000)): n.hum.visible=false; continue
		n.cd-=dt; n.think-=dt; n.wait-=dt
		if n.think<=0: n.think=.5+randf()*.3; _think(n)
		var mv:=Vector2.ZERO; var sp:=3.3 if n.run else 1.9
		if n.hp<40: sp*=.7
		if n.wait<=0 and n.pi<n.path.size():
			var q=n.path[n.pi]; var v:=Vector2(q.x-n.x,q.z-n.z)
			if v.length()<.25: n.pi+=1
			else: mv=v.normalized()
			if n.pi>=n.path.size() and n.then.is_valid(): var f=n.then; n.then=Callable(); n.run=false; f.call()
		if mv!=Vector2.ZERO:
			var r=G.nav.move(n.x,n.z,n.l,mv.x*sp*dt,mv.y*sp*dt,.2)
			if r.w>=0:
				var k:=Grid.edge_key(int(n.x),int(n.z),n.l,int(r.w))
				if G.g.kind(k) in [Grid.DOOR,Grid.GARAGE,Grid.GATE] and G.g.blocked(k):
					var e:=G.g.rec(k)
					if (e.lock and not n.member) or int(e.plank)>0:
						n.path=PackedVector3Array(); n.then=Callable(); n.task=""; n.wait=1.2
						var other:int=Grid.ci(int(n.x)+Grid.DX[int(r.w)],int(n.z)+Grid.DY[int(r.w)])
						if G.g.bld[other]>0: n.mem.append(G.g.bld[other])
					else:
						if n.member: e.lock=false
						var landing:=Vector2(int(n.x)+Grid.DX[int(r.w)]+.5,int(n.z)+Grid.DY[int(r.w)]+.5)
						if G.zeds.L.any(func(z): return z.l==n.l and landing.distance_squared_to(Vector2(z.x,z.z))<10.):
							n.wait=1.; n.path=PackedVector3Array(); n.then=Callable()
						else: G.toggle_door(k,true); n.wait=.3
				n.stuckt+=dt
				if n.stuckt>1.5: n.stuckt=0; n.path=PackedVector3Array(); n.task=""; n.then=Callable()
			else: n.stuckt=0
			n.x=r.x; n.z=r.y; n.l=int(r.z); n.yaw=lerp_angle(n.yaw,atan2(mv.x,mv.y),dt*9); n.hum.play("jog" if n.run else "walk",1.0 if n.run else 1.4)
		elif n.wait<=0 or n.hum.over=="": n.hum.play("sit" if n.task=="sleep" else ("idle" if n.hum.over!="" and n.hum.over!="talk" else "stand"))
		n.y=G.g.ground_y(n.x,n.z,n.l); n.hum.position=Vector3(n.x,n.y,n.z); n.hum.rotation.y=n.yaw; var vis=G.can_see(n.x,n.z,n.l,G.see_far); n.fade=clampf(n.fade+(-dt*4 if vis else dt*3),0,1); n.hum.fade=n.fade; n.hum.visible=n.fade<.98; n.hum.tick(dt)
func go(n:N,x:float,z:float,l:int,task:String,f:=Callable(),run:=false)->bool:
	var p=G.nav.path(n.x,n.z,n.l,x,z,l,true)
	if p.is_empty(): n.task=""; return false
	n.path=p; n.pi=0; n.then=f; n.task=task; n.run=run; n.dest=Vector3(x,l,z); return true
func _think(n:N)->void:
	var near:=[]; var threat=null; var td:=99.0
	for a in G.zeds.L:
		if a.l!=n.l: continue
		var d:=Vector2(a.x-n.x,a.z-n.z).length()
		if d<11 and G.g.los(n.x,n.z,a.x,a.z,n.l): near.append(a); if d<td: td=d; threat=a
	if threat:
		var brave:bool=near.size()<=1+int(n.courage*3.0+int(n.skills.get("melee",0))*.4) and n.hp>35
		if td<1.7 and G.g.reach(n.x,n.z,threat.x,threat.z,n.l):
			n.task="fight"
			n.yaw=atan2(threat.x-n.x,threat.z-n.z); n.path=PackedVector3Array()
			if n.cd<=0: n.cd=1.1; var w:Item=n.eq.get("primary"); n.hum.act("swing_a",1.3); G.sfx.at("flesh",n.x,n.z,n.l,-6); G.noise(n.x,n.z,n.l,8,"melee"); G.zeds.hit(threat,(float(w.g("dmg",20)) if w else 12.0)*randf_range(.6,1.3)*(1.0+int(n.skills.get("melee",0))*.08),sin(n.yaw),cos(n.yaw),.6,n)
			return
		if brave and td<6.5: go(n,threat.x,threat.z,n.l,"fight",Callable(),true); return
		if td<8 and n.task!="flee":
			var away:=Vector2(n.x-threat.x,n.z-threat.z).normalized()*14; var c=G.free_near(n.x+away.x,n.z+away.y)
			if c!=Vector2.ZERO and go(n,c.x,c.y,0,"flee",Callable(),true): say(n,"Too many. Fall back!"); return
	if not threat and _dispute(n): return
	if not threat and n.quest.has("bound_for") and n.pi<n.path.size(): return
	if n.quest.get("neighbor",false) and n.spoke<0 and G.real>2. and G.real<35 and G.outbreak.safe():
		say(n,"Morning. Are you heading into town too?")
	if n.wait>0 or (n.pi<n.path.size() and n.task!="follow"): return
	if not threat and not n.member and not G.outbreak.safe() and not n.quest.has("camp") and n.trust<10 and vigilance(n)>.54:
		var away:=Vector2(n.x-G.player.x,n.z-G.player.z)
		if away.length()<3.8 and n.l==G.player.l and G.g.los(n.x,n.z,G.player.x,G.player.z,n.l):
			var space:=G.free_near(n.x+away.normalized().x*5.,n.z+away.normalized().y*5.)
			if space!=Vector2.ZERO and go(n,space.x,space.y,0,"wary"):
				say(n,"Keep your distance."); return
	# needs outrank work
	if n.hp<70 and n.inv.count("bandage")>0: n.task="first aid"; _use(n,"bandage"); n.hp=minf(100,n.hp+30); n.hurt=false; n.wait=3; n.hum.act("interact"); return
	if n.thirst>50 and _drink(n): return
	if n.hunger>50 and _eat(n): return
	if not n.member and n.quest.has("camp"):
		var camp:WObj=G.g.objs.get(n.quest.camp)
		if camp:
			if n.l!=0 or Vector2(n.x-camp.x,n.z-camp.y).length()>5.:
				go(n,n.home.x+.5,n.home.y+.5,0,"camp")
			else:
				if n.quest.get("watch",false):
					n.task="guard"; n.yaw+=.9; n.wait=1.5; return
				n.task="sleep" if G.sim.hour()<6. else "camp"
				n.wait=4.; n.yaw=atan2(G.player.x-n.x,G.player.z-n.z)
			return
	var h=G.sim.hour()
	if n.fatigue>72 or ((h>22 or h<5.5) and n.job!="guard"):
		if n.home.x<0: _find_home(n)
		if n.home.x>=0 and (Vector2(n.x-n.home.x,n.z-n.home.y).length()>2.2 or n.l!=n.home.z): go(n,n.home.x+.5,n.home.y+.5,n.home.z,"home"); return
		n.task="sleep"; n.wait=6; return
	if n.member: _work(n)
	elif G.outbreak.safe():
		if G.outbreak.last_report>=6 and n.home.x<0: _find_home(n)
		if G.outbreak.last_report>=6 and n.home.x>=0:
			if Vector2(n.x-n.home.x,n.z-n.home.y).length()>2.: go(n,n.home.x+.5,n.home.y+.5,n.home.z,"home")
			n.wait=2.; return
		if n.quest.get("neighbor",false) and Vector2(n.x-G.player.x,n.z-G.player.z).length()<5.:
			n.wait=5.; return
		# Short errands between homes and the pavement. No looting before the emergency.
		for attempt in 12:
			var dx:=int(n.x)+randi_range(-11,11); var dy:=int(n.z)+randi_range(-11,11)
			if not Grid.inside(dx,dy): continue
			var i:=Grid.ci(dx,dy)
			if not G.nav.star.has_point(i) or G.g.bld[i]==G.safe_bld or G.g.terr[i]==30: continue
			if G.g.bld[i]!=0 and G.g.bld[i]!=G.g.bld[Grid.ci(int(n.x),int(n.z))]: continue
			if not G.g.reach(n.x,n.z,dx+.5,dy+.5,0): continue
			if go(n,dx+.5,dy+.5,0,"errand"): break
		n.wait=randf_range(2.,8.)
	elif Vector2(n.x-G.player.x,n.z-G.player.z).length()<7 and G.real-n.spoke>40 and G.can_see(n.x,n.z,n.l,14): n.yaw=atan2(G.player.x-n.x,G.player.z-n.z); n.wait=2.5; say(n,"Easy. I'm not one of them." if n.trust<20 else "Good to see you again."); n.trust+=1
	else: _scavenge(n)
func _use(n:N,id:String)->bool:
	for i in n.inv.items: if i.id==id: n.inv.take(i,1) if i.n>1 else n.inv.take(i); return true
	return false
func _food(b:ItemBox)->Item:
	var best=null
	for i in b.items: if i.cat()=="food" and float(i.g("h",0))>8 and i.stage()<2 and not (i.has("raw") and i.has("dang")): if best==null or i.age/float(i.g("d",9999))>best.age/float(best.g("d",9999)): best=i
	return best
func _eat(n:N)->bool:
	var i:=_food(n.inv)
	if i: n.task="eat"; n.inv.take(i); n.hunger=maxf(0,n.hunger-float(i.g("h"))*1.4); n.wait=3; n.hum.act("consume"); return true
	if n.member and G.home:
		for o in G.storage():
			var f:=_food(G.box_of(o))
			if f: return go(n,o.x+.5,o.y+.5,o.l,"eat",_meal.bind(n,o,f))
		say(n,"There's nothing left to eat."); n.morale=maxf(0,n.morale-1)
	return false
func _drink(n:N)->bool:
	for i in n.inv.items: if i.cat()=="water" and i.water>=.3 and i.taint<=.25: n.task="drink"; i.water-=.3; n.thirst=maxf(0,n.thirst-45); n.wait=2; n.hum.act("consume"); return true
	for i in n.inv.items: if i.has("drink"): n.task="drink"; n.inv.take(i); n.thirst=maxf(0,n.thirst-30); n.wait=2; return true
	var best=null; var bd:=60.0
	for t in ["collect","tank","filter"]: for o in G.sim.all(t): if G.water_in(o)>.5 and G.taint_in(o)<=.25: var d:=Vector2(o.x-n.x,o.y-n.z).length(); if d<bd: bd=d; best=o
	if best:
		var dest:=G.nav.beside(best,Vector2(n.x,n.z))
		if dest.is_finite(): return go(n,dest.x,dest.y,best.l,"drink",_sip.bind(n,best))
	return false
func _find_home(n:N)->void:
	if n.member and G.home:
		for o in G.sim.all("sleep"): if Vector2(o.x-G.home.x,o.y-G.home.y).length()<26 and not L.any(func(m): return m!=n and m.home==Vector3i(o.x,o.y,o.l)): var c:=_beside(o); if c.x>=0: n.home=c; return
		return
	var best:=9999.0
	for b in G.g.blds.slice(1): if b.plan.begins_with("h_"): var d:=Vector2(b.x-n.x,b.y-n.z).length(); if d<best and b.id!=G.safe_bld: var i=G.nav.near_free(b.x+b.w/2,b.y+b.h/2,0,3); if i>=0: best=d; var c:=Grid.cell_of(i); n.home=c
func _beside(o:WObj)->Vector3i:
	var v:=G.nav.beside(o,Vector2(o.x+.5,o.y+.5))
	return Vector3i(int(v.x),int(v.y),o.l) if v.is_finite() else Vector3i(-1,-1,0)
func _scavenge(n:N)->void:
	# choose an unvisited building; prefer close and rich, remember the visit
	if n.inv.weight()>n.inv.cap*.8 and n.home.x>=0: go(n,n.home.x+.5,n.home.y+.5,n.home.z,"home",func(): n.wait=20); return
	var best=null; var bs:=-99.0
	var local:=G.g.blds.slice(1).filter(func(b): return absf(b.x-n.x)<55 and absf(b.y-n.z)<55)
	if local.is_empty(): n.wait=8.; return
	for q in mini(12,local.size()):
		var b:Dictionary=local[randi()%local.size()]
		if b.id in n.mem or b.id==G.safe_bld or b.plan=="custom": continue
		var s=-Vector2(b.x-n.x,b.y-n.z).length()*.05-G.zeds.pop[G.zeds.region(b.x,b.y)]*(1.0-n.courage)-b.looted*3.0+(2.0 if b.plan in ["grocery","pharmacy","hardware","conv"] else 0.0)*n.greed
		if s>bs: bs=s; best=b
	if best==null: n.wait=4; return
	var i=G.nav.near_free(best.x+best.w/2,best.y+best.h/2,0,4)
	if i<0: n.wait=2; return
	var c:=Grid.cell_of(i)
	if not go(n,c.x+.5,c.y+.5,c.z,"scavenge",func(): _search(n,best)): n.wait=3
func _search(n:N,b:Dictionary)->void:
	n.mem.append(b.id); if n.mem.size()>40: n.mem.pop_front()
	n.wait=9; n.hum.act("chest",1.0,false,true); G.noise(n.x,n.z,n.l,7,"rummaging"); b.looted=minf(.9,b.looted+.25); var got:=0
	for rid in b.rooms: for i in G.g.rooms[rid].cells: for o in G.g.at.get(i,[]):
		if got<4 and o.has("cont") and not o.has("field") and not o.st.get("locked",false) and randf()<.35:
			var bx=G.box_of(o)
			for it in bx.items.duplicate(): if got<4 and n.inv.fits(it) and it.cat() in ["food","med","water","tool","mat"] and randf()<.6: bx.take(it); n.inv.add(it); got+=1
	G.sim.note("%s searched %s"%[n.name,b.name])
func _work(n:N)->void:
	if n.job=="follow":
		var p=G.player
		if Vector2(p.x-n.x,p.z-n.z).length()>3.2: go(n,p.x+randf_range(-1.4,1.4),p.z+randf_range(-1.4,1.4),p.l,"follow",Callable(),Vector2(p.x-n.x,p.z-n.z).length()>7)
		return
	if G.home==null: _scavenge(n); return
	var hx:float=G.home.x; var hz:float=G.home.y
	match n.job:
		"guard": var a:=randf()*TAU; var c=G.free_near(hx+cos(a)*13,hz+sin(a)*13); if c!=Vector2.ZERO: go(n,c.x,c.y,0,"guard",func(): n.wait=randf_range(3,8))
		"scavenge":
			if n.inv.items.size()>5 and Vector2(n.x-hx,n.z-hz).length()<30 or n.inv.weight()>14: _deposit(n)
			elif Vector2(n.x-hx,n.z-hz).length()>95: go(n,hx,hz,0,"return")
			else: _scavenge(n)
		"haul": _haul(n)
		"farm": _tend(n)
		"build": _repair(n)
		"cook": _cook(n)
		_:
			n.wait=8; var c=G.free_near(hx+randf_range(-7,7),hz+randf_range(-7,7)); if c!=Vector2.ZERO: go(n,c.x,c.y,0,"rest")
func _deposit(n:N)->void:
	var S=G.storage(); if S.is_empty(): say(n,"We need somewhere to store all this."); n.wait=6; return
	var o:WObj=S[randi()%S.size()]
	go(n,o.x+.5,o.y+.5,o.l,"deposit",_drop_off.bind(n,o))
func _haul(n:N)->void:
	if n.inv.items.size()>3: _deposit(n); return
	for k in G.ground:
		var c:=Grid.cell_of(k)
		if G.ground[k].items.size()>0 and Vector2(c.x-G.home.x,c.y-G.home.y).length()<35: go(n,c.x+.5,c.y+.5,c.z,"haul",_pickup.bind(n,k)); return
	if n.inv.items.size()>0: _deposit(n)
	else: n.wait=6
func _tend(n:N)->void:
	var best=null; var bs:=0.0
	for o in G.sim.all("farm"):
		if Vector2(o.x-G.home.x,o.y-G.home.y).length()>34: continue
		var s:Dictionary=o.st; var v:=0.0
		if float(s.get("stage",0))>=4 and float(s.get("health",0))>0: v=100
		elif s.has("crop") and float(s.get("health",0))<=0: v=30
		elif s.has("crop") and float(s.get("moist",0))<35: v=70-s.moist
		elif not s.has("crop") and G.stock("seed")!=null: v=20
		if v>bs: bs=v; best=o
	if best==null: n.wait=7; return
	go(n,best.x+.5,best.y+.5,0,"farm",func(): _farm_at(n,best))
func _farm_at(n:N,o:WObj)->void:
	n.wait=4; var s:=o.st
	if float(s.get("stage",0))>=4 and s.get("health",0)>0: 
		n.hum.act("harvest"); var c:Array=WorldSim.CROPS[s.crop]
		for q in 1+int(c[4]*randf_range(.6,1.1)): n.inv.items.append(Item.make(c[3]))
		s.erase("crop"); G.view.refresh_obj(o)
	elif s.has("crop") and s.get("health",0)<=0: s.erase("crop"); G.view.refresh_obj(o)
	elif s.has("crop"): n.hum.act("watering"); s.moist=minf(95,float(s.moist)+45); G.view.refresh_obj(o)
	else:
		var e=G.stock("seed")
		if e: n.hum.act("plant"); s.crop=str(e[1].g("seed")); s.stage=0.0; s.health=100.0; s.moist=maxf(float(s.get("moist",30)),45); e[0].take(e[1],1) if e[1].n>1 else e[0].take(e[1]); G.view.refresh_obj(o)
	if n.inv.items.size()>6: _deposit(n)
func _repair(n:N)->void:
	var best:=-1; var bd:=30.0
	for k in G.g.edges: var r:Dictionary=G.g.edges[k]; if (r.hp<r.max*.8 or (r.broken and G.g.kind(k)==Grid.WINDOW and r.plank<2)): var c:=Grid.cell_of(k>>1); var d:=Vector2(c.x-G.home.x,c.y-G.home.y).length(); if d<bd and c.z==0: bd=d; best=k
	if best<0: n.wait=8; return
	var pl=G.stock_id("plank"); var na=G.stock_id("nails")
	if pl==null or na==null: say(n,"I need planks and nails to fix this place up."); n.wait=9; return
	var c:=Grid.cell_of(best>>1); var i=G.nav.near_free(c.x,c.y,0,1)
	if i<0: n.wait=4; return
	var q:=Grid.cell_of(i)
	go(n,q.x+.5,q.y+.5,0,"build",_mend.bind(n,best))
func r_plank(k:int)->void:
	var r=G.g.rec(k)
	if r.broken and G.g.kind(k)==Grid.WINDOW: r.plank=mini(4,r.plank+1); r.hp=60.0*r.plank; G.g.refresh_edge(k)
func _cook(n:N)->void:
	for o in G.storage():
		var b=G.box_of(o)
		for i in b.items: if i.has("cooks") and i.stage()<2: go(n,o.x+.5,o.y+.5,o.l,"cook",_cooked.bind(n,b,i)); return
	n.wait=9
func population_goal()->int:
	var initial:=int(G.cfg.get("initial_people",G.cfg.npcs))
	if G.outbreak.safe() or G.cfg.zpop<=0: return initial
	var days:=maxf(0.,G.outbreak.elapsed)
	return roundi(initial*maxf(.08,1.-.80*log(1.+days/60.)/log(1.+365./60.)))
func hourly()->void:
	if not G.client() and not G.outbreak.safe(): _settle_hour()
	if not G.client() and G.cfg.has("initial_people") and int(G.time)%360==0 and L.size()>population_goal():
		# Only people outside every player's active area may leave the county.
		var eyes:=G.net.points() if G.online() else [Vector2(G.player.x,G.player.z)]
		for person in L.duplicate():
			if person.member or (person.quest.has("camp") and not person.quest.has("settler")) or person.quest.has("neighbor") or person.trust>=12 or person.infected: continue
			if eyes.any(func(pt): return pt.distance_to(Vector2(person.x,person.z))<105.): continue
			person.then=Callable(); L.erase(person); person.hum.queue_free()
			G.cfg.evacuated=int(G.cfg.get("evacuated",0))+1
			break
	for n in L.duplicate():
		n.hunger=minf(100,n.hunger+2.6*float(G.cfg.needs)); n.thirst=minf(100,n.thirst+3.4*float(G.cfg.needs)); n.fatigue=clampf(n.fatigue+(-13 if n.task=="sleep" else 3.8),0,100)
		if n.quest.has("camp") and not n.member:
			var site:WObj=G.g.objs.get(n.quest.camp)
			if site:
				var relief:=int(site.st.relief)
				if n.thirst>60 and (relief>=1 or randf()<.28): n.thirst-=36
				if n.hunger>60 and (relief>=2 or randf()<.21): n.hunger-=26
		if n.hunger>95 or n.thirst>95: n.hp-=2.0
		elif n.hp<100 and not n.hurt: n.hp=minf(100,n.hp+1.6)
		if n.hurt and randf()<.1: n.hp-=2
		if n.infected: n.inf+=2.2; n.hp-=2.6 if n.inf>40 else 0.0
		if n.member: n.morale=clampf(n.morale+(1.0 if n.hunger<50 and n.thirst<50 else -2.5)+(.5 if n.home.x>=0 else -.6),0,100); if n.morale<12 and randf()<.12: n.member=false; n.job="scavenge"; G.say(tr("%s has left the settlement.")%n.name,"bad")
		var far:=Vector2(n.x-G.player.x,n.z-G.player.z).length()>95
		if G.outbreak.safe() and not n.member:
			if G.sim.water_on() and n.thirst>44: n.thirst-=32.
			if n.hunger>58 and G.sim.grid_on(): n.hunger-=26.
			if far: continue
		if far: # aggregate life off-screen
			var d=G.zeds.pop[G.zeds.region(n.x,n.z)]
			if n.hunger>40 and randf()<.4: n.hunger-=30
			if n.thirst>40 and randf()<.55: n.thirst-=40
			if not n.member and randf()<.00035*d*(1.3-n.courage)*(.16 if n.quest.has("camp") else 1.): n.hp=0
			if (n.quest.has("camp") or n.quest.has("bound_for")) and n.hp>0: continue
			var b:Dictionary=G.g.blds[1+randi()%(G.g.blds.size()-1)]
			if randf()<.35 and Vector2(b.x-n.x,b.y-n.z).length()<70: var i=G.nav.near_free(b.x+b.w/2,b.y+b.h/2,0,3); if i>=0 and Vector2(b.x-G.player.x,b.y-G.player.z).length()>60: var c:=Grid.cell_of(i); n.x=c.x+.5; n.z=c.y+.5; n.l=0; _search(n,b); n.hum.stop_act()
		if n.hp<=0: die(n)
func save()->Array: return L.map(_pack)
func _pack(n:N)->Array:
	var e:={}
	for s in n.eq: if n.eq[s]: e[s]=n.eq[s].save()
	return [n.name,n.fem,n.x,n.z,n.l,n.hp,n.hunger,n.thirst,n.fatigue,n.morale,n.skills,n.occ,n.inv.save(),e,n.trust,n.member,n.job,n.courage,n.greed,n.goal,n.mem,n.home,n.infected,n.inf,n.hurt,n.id,n.quest]
func load_from(a:Array)->void:
	hubs=G.g.objs.values().filter(func(o): return o.st.has("camp"))
	for n in L: n.then=Callable(); n.hum.queue_free()
	L.clear()
	for q in a: add_saved(q)
func add_saved(q:Array)->void:
		var n:=N.new(); n.G=G; n.name=q[0]; n.fem=q[1]; n.x=q[2]; n.z=q[3]; n.l=q[4]; n.hp=q[5]; n.hunger=q[6]; n.thirst=q[7]; n.fatigue=q[8]; n.morale=q[9]; n.skills=q[10]; n.occ=q[11]; n.inv=ItemBox.load_from(q[12])
		for k in q[13]: n.eq[k]=Item.load_from(q[13][k])
		n.trust=q[14]; n.member=q[15]; n.job=q[16]; n.courage=q[17]; n.greed=q[18]; n.goal=q[19]; n.mem=q[20]; n.home=q[21]; n.infected=q[22]; n.inf=q[23]; n.hurt=q[24]; n.id=q[25]; n.quest=q[26] if q.size()>26 else {}; nid=maxi(nid,n.id+1); _body(n); L.append(n)
func _sip(n:N,o:WObj)->void:
	if not G.g.objs.has(o.id) or G.taint_in(o)>.25: return
	var actual:=G.draw_water(o,.6); n.thirst=maxf(0,n.thirst-70*actual/.6); n.wait=2; n.hum.act("consume")
	for i in n.inv.items: if i.cat()=="water": i.water+=G.draw_water(o,float(i.g("cap"))-i.water)
func _meal(n:N,o:WObj,f:Item)->void:
	var b=G.box_of(o)
	if f in b.items: b.take(f); n.hunger=maxf(0,n.hunger-float(f.g("h"))*1.4); n.wait=3; n.hum.act("consume")
func _drop_off(n:N,o:WObj)->void:
	var b=G.box_of(o); n.wait=2; n.hum.act("chest")
	for i in n.inv.items.duplicate(): if b.fits(i) and not (i.cat()=="water" and i.water>0) and i.id!="bandage": n.inv.take(i); b.add(i)
func _pickup(n:N,k:int)->void:
	var b=G.ground.get(k)
	if b==null: return
	for i in b.items.duplicate(): if n.inv.fits(i): b.take(i); n.inv.add(i)
	G.ground_changed(k); n.hum.act("pickup"); n.wait=1.5
func _mend(n:N,k:int)->void:
	var r=G.g.rec(k); G.take_stock("plank",1); G.take_stock("nails",2); r.hp=minf(r.max,r.hp+90); r_plank(k); n.wait=5; n.hum.act("fix",1.0,true); G.sfx.at("hammer",n.x,n.z,n.l,-6); G.noise(n.x,n.z,n.l,13,"hammering")
func _cooked(n:N,b:ItemBox,i:Item)->void:
	if i in b.items: b.take(i); b.add(Item.make(i.g("cooks"))); n.wait=5; n.hum.act("interact")

func vigilance(n:N)->float:
	var initial:=maxi(1,int(G.cfg.get("initial_people",G.cfg.npcs)))
	var loss:=clampf(1.-float(L.size())/initial,0.,1.)
	return clampf(.1+loss*.8+maxf(n.hunger,n.thirst)*.002-n.trust*.005,0.,1.)

func _ration_for(n:N,water:bool)->Item:
	if not water: return _food(n.inv)
	for it in n.inv.items:
		if it.cat()=="water" and it.water>.2 and it.taint<.25: return it
	return null

func _cease(a:N,b:N)->void:
	for who in [a,b]:
		if not who: continue
		who.quest.erase("rival"); who.quest.erase("taking"); who.quest.erase("strikes")
		who.quest.peace=G.time+240.; who.task=""; who.wait=2.; who.path=PackedVector3Array(); who.then=Callable()

func _dispute(n:N)->bool:
	if G.client() or G.outbreak.safe() or n.member: return false
	var other:N
	if n.quest.has("rival"):
		for q in L:
			if q.id==n.quest.rival: other=q; break
		if not other or not other.alive() or other.member or n.l!=other.l or other.quest.get("rival",-1)!=n.id:
			_cease(n,null); return false
		var gap:=Vector2(other.x-n.x,other.z-n.z)
		if gap.length()>7. or not G.g.los(n.x,n.z,other.x,other.z,n.l):
			_cease(n,other); return false
		if n.wait>0: return true
		if gap.length()>1.45:
			if n.pi>=n.path.size(): go(n,other.x,other.z,n.l,"fight",Callable(),true)
			return true
		if not G.g.reach(n.x,n.z,other.x,other.z,n.l): _cease(n,other); return false
		n.path=PackedVector3Array(); n.yaw=atan2(gap.x,gap.y)
		if n.cd>0.: return true
		n.cd=1.15; n.hum.act("punch",1.45); n.quest.strikes=int(n.quest.get("strikes",0))+1
		other.hp=maxf(0.,other.hp-randf_range(5.,9.)-int(n.skills.get("melee",0)))
		other.hum.act("hit_chest"); other.morale=maxf(0.,other.morale-6.)
		G.sfx.at("flesh",n.x,n.z,n.l,-12); G.noise(n.x,n.z,n.l,6.,"melee")
		if other.hp<=0.: _cease(n,other); die(other); return true
		if other.hp<32. or n.quest.strikes>=3:
			if n.quest.get("taking",false):
				var loot:=_ration_for(other,n.quest.get("water",false))
				if loot and n.inv.fits(loot): n.inv.add(other.inv.take(loot,1))
			_cease(n,other); say(other,"Back off!"); var away:=gap.normalized()*7.
			var point:=G.free_near(other.x+away.x,other.z+away.y)
			if point!=Vector2.ZERO: go(other,point.x,point.y,0,"flee",Callable(),true)
		return true
	if n.quest.has("camp") or n.hp<40 or n.trust>=15 or n.wait>0 or G.time<float(n.quest.get("peace",0)): return false
	var water:=n.thirst>n.hunger
	if maxf(n.hunger,n.thirst)<62 or _ration_for(n,water)!=null: return false
	if randf()>clampf((.01+vigilance(n)*.16)*n.greed,.002,.22): return false
	for q in L:
		if q==n or q.member or q.quest.has("rival") or q.l!=n.l or G.time<float(q.quest.get("peace",0)): continue
		if Vector2(n.x-q.x,n.z-q.z).length()>4.5 or not G.g.reach(n.x,n.z,q.x,q.z,n.l): continue
		if not _ration_for(q,water): continue
		for who in [n,q]:
			who.path=PackedVector3Array(); who.then=Callable(); who.task="dispute"; who.wait=1.8; who.quest.strikes=0
		n.quest.rival=q.id; q.quest.rival=n.id; n.quest.taking=true; n.quest.water=water
		say(n,"Give me the water!" if water else "I need that food!"); say(q,"That is my last ration!")
		return true
	return false

func _settle_hour()->void:
	if hubs.is_empty(): return
	var days:=maxf(0.,G.outbreak.elapsed)
	var grouped:={}
	for camp in hubs: grouped[camp.id]=[]
	for n in L:
		if n.member or not n.alive() or n.quest.has("rival"): continue
		if n.quest.has("camp"):
			if grouped.has(n.quest.camp): grouped[n.quest.camp].append(n)
			continue
		if not n.quest.has("bound_for"):
			var onset:=1.+float(absi(hash([G.cfg.seed,n.id,"settle"]))%250)/10.
			if days<onset or n.id%5==0: continue
			var best:=INF; var chosen:WObj
			for site in hubs:
				var score:=Vector2(n.x-site.x,n.z-site.y).length()
				if G.gen.local_world(n.x,n.z)!=G.gen.local_world(site.x,site.y): score+=800.
				if score<best: best=score; chosen=site
			if not chosen: continue
			n.quest.bound_for=chosen.id
		var tent:WObj=G.g.objs.get(n.quest.bound_for)
		if not tent: n.quest.erase("bound_for"); continue
		var delta:=Vector2(tent.x+.5-n.x,tent.y+.5-n.z)
		if delta.length()<7. and n.l==0:
			n.quest.settler=true; n.quest.camp=tent.id; n.quest.erase("bound_for"); n.home=Vector3i(int(n.x),int(n.z),0)
			grouped[tent.id].append(n); n.path=PackedVector3Array(); n.then=Callable(); continue
		var next:=Vector2(n.x,n.z)+delta.limit_length(36.)
		var dest:=G.free_near(next.x,next.y)
		if dest==Vector2.ZERO: continue
		var eyes:=G.net.points() if G.online() else [Vector2(G.player.x,G.player.z)]
		if eyes.any(func(eye): return eye.distance_to(Vector2(n.x,n.z))<96. or eye.distance_to(dest)<96.):
			if n.task!="migrate" or n.pi>=n.path.size(): go(n,dest.x,dest.y,0,"migrate")
		else:
			n.x=dest.x; n.z=dest.y; n.l=0; n.path=PackedVector3Array(); n.then=Callable()
	for tent in hubs:
		var people:Array=grouped[tent.id]; tent.st.residents=people.size()
		for j in people.size(): people[j].quest.watch=j%4==0
		if people.size()<2 or days<1: continue
		var stock:=G.box_of(tent)
		for n in people:
			for it in n.inv.items.duplicate():
				if it.id in ["plank","nails","scrapmetal"] and stock.fits(it): stock.add(n.inv.take(it))
		if int(G.time/60.)%6!=0: continue
		# Collect only existing materials from unclaimed containers.
		var supplies:=G.near_boxes(tent.x,tent.y,0,14.)
		for box in supplies:
			if box==stock or (box.holder and (box.holder.st.get("own",false) or box.holder.has("field"))): continue
			for item in box.items.duplicate():
				if item.id in ["plank","nails","scrapmetal"] and stock.fits(item): stock.add(box.take(item))
		_fortify(tent,stock)

func _fortify(tent:WObj,box:ItemBox)->bool:
	var count:=int(tent.st.get("fortified",0))
	if count>=8 or box.count("plank")<1 or box.count("nails")<2: return false
	for i in 8:
		var index:=(count+i)%8; var d:=index%4
		var x:int=tent.x+Grid.DX[d]*4+Grid.DY[d]*(1 if index<4 else -1)
		var y:int=tent.y+Grid.DY[d]*4+Grid.DX[d]*(1 if index<4 else -1)
		if not Grid.inside(x,y) or G.g.bld[Grid.ci(x,y)] or G.g.terr[Grid.ci(x,y)]>=4 or G.g.solid[Grid.ci(x,y)]: continue
		var edge:=Grid.edge_key(x,y,0,d)
		if G.g.kind(edge)!=Grid.NONE: continue
		for key in ["plank","nails"]:
			var left:=1 if key=="plank" else 2
			for it in box.items.duplicate():
				if it.id!=key: continue
				var take:=mini(left,it.n); box.take(it,take); left-=take
				if left<=0: break
		G.g.set_edge(edge,Grid.FENCE); tent.st.fortified=count+1
		G.noise(x,y,0,7.,"hammer"); return true
	return false
