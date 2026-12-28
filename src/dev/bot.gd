extends Node
## Automated play sessions. godot --path . -- --test=<scenario> [--out=dir]
var app; var G:Game; var ok:=0; var bad:=0
func arg(k:String,d:String)->String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--"+k+"="): return a.split("=",true,1)[1]
	return d
func _ready()->void:
	get_tree().create_timer(float(arg("max","70"))).timeout.connect(func(): print("TIMEOUT"); get_tree().quit()); _go.call_deferred()
func _go()->void:
	if DisplayServer.get_name()=="headless": var z:=arg("size","1600x900"); get_window().size=Vector2i(int(z.get_slice("x",0)),int(z.get_slice("x",1))); app.ui_fit() # there is no real window to inherit a size from
	Keys.cf.set_value("opt","vsync",0); app.apply_video(); var t:=arg("test","smoke"); await call("t_"+t); print("RESULT %s: %d passed, %d failed"%[t,ok,bad]); app.shutdown()
func check(n:String,c:bool,info="")->void:
	if c: ok+=1
	else: bad+=1
	print(("  ok   " if c else "  FAIL ")+n+("   "+str(info) if str(info)!="" else ""))
func shot(n:String)->void:
	if DisplayServer.get_name()=="headless": return # no window, no picture
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(arg("out",".")+"/%s.png"%n)
func frames(n:int)->void: for i in n: await get_tree().process_frame
func secs(s:float)->void: # simulated seconds, stepped quickly
	var n:=int(s*30.0); for i in n: G._step(1.0/30.0,CTL); if i%15==14: await get_tree().process_frame
var CTL:={"move":Vector2.ZERO,"aim":false,"run":false,"sprint":false,"thr":0.0,"steer":0.0,"brake":false}
func start(c:={},pre:="classic",ch:={})->void:
	var cfg:=Game.DEF.duplicate(); cfg.world=int(arg("world","0")); cfg.seed=int(arg("seed","7")); cfg.merge(c,true); var h:={"name":"Test Person","fem":false,"head":"casual","skin":Color("b88866"),"hair":Color("3a2a1c"),"occ":"carpenter","traits":[]}; h.merge(ch,true)
	await app.start_game(pre,cfg,h); G=app.game
func t_smoke()->void:
	var t0:=Time.get_ticks_msec(); await start(); print("start ms ",Time.get_ticks_msec()-t0," zeds ",G.zeds.L.size()," total ",G.zeds.total()," npcs ",G.npcs.L.size()," objs ",G.g.objs.size())
	await frames(60); await shot("g_start"); app.ui.open("inv"); await frames(20); await shot("g_inv"); await secs(20); await frames(30); print("fps ",Engine.get_frames_per_second()," perf ",G.perf)
	for w in ["health","skills","craft","build","map","settle","help","debug","pause"]: app.ui.open(w); await frames(12); await shot("w_"+w); app.ui.shut(app.ui.wins[w])
	check("alive",not G.player.dead)
func place(x:float,z:float,l:=0)->void: G.player.x=x; G.player.z=z; G.player.l=l; G.player.y=G.g.ground_y(x,z,l); G.player.cancel()
func open_spot()->Vector2: # a quiet stretch of road
	return Vector2(114.5,143.5)
func clear_z()->void: G.zeds.L.clear(); G.zeds.pop.fill(0); G.zeds.hordes.clear()
func hours(h:float)->void:
	for i in int(h*60): G.tick_minute(); if i%200==199: await get_tree().process_frame
func obj(def:String)->WObj:
	for o in G.g.objs.values(): if o.def==def: return o
	return null
func t_world()->void:
	await start({"zpop":0.0,"npcs":0}); var g:=G.g; var enter:=0; var multi:=0; var unreach:=[]; var rooms:=0; var from:=Grid.ci(114,143)
	# every room of every building must be reachable on foot
	for b in g.blds.slice(1):
		var good:=true
		if b.levels>1: multi+=1
		for r in b.rooms:
			var R:Dictionary=g.rooms[r]; if R.t=="stair": continue
			rooms+=1; var c:=-1
			for i in R.cells: if G.nav.star.has_point(i) and not G.nav.star.get_id_path(from,i).is_empty(): c=i; break
			if c<0: good=false; unreach.append("%s#%d %s L%d"%[b.plan,b.id,R.t,R.l])
		if good: enter+=1
	check("buildings enterable (40-80 wanted)",enter>=60,"%d of %d, %d rooms, %d multi-storey"%[enter,g.blds.size()-1,rooms,multi]); check("no sealed rooms",unreach.is_empty(),unreach.slice(0,8))
	# loot matches rooms
	var seen:={}; var n:={}
	for o in g.objs.values(): if o.has("cont"): var rt:String=g.rooms[g.room[Grid.ci(o.x,o.y,o.l)]].get("t","out"); var B:=G.box_of(o); for i in B.items: var k:=rt+":"+i.cat(); seen[k]=int(seen.get(k,0))+i.n; n[rt]=int(n.get(rt,0))+1
	check("kitchens hold food",seen.get("kitchen:food",0)>20*seen.get("kitchen:gun",0)+50,seen.get("kitchen:food",0)); check("armoury holds guns",seen.get("armory:gun",0)>0,seen.get("armory:gun",0)); check("pharmacy holds medicine",seen.get("pharmacy:med",0)+seen.get("pharmstore:med",0)>30); check("garages hold tools",seen.get("garage:tool",0)+seen.get("garage:mat",0)>40); check("hardware sells seeds",seen.get("hardware:seed",0)>0)
	var tot:=0; for k in n: tot+=n[k]
	print("  loot stacks ",tot," by room ",n); var parts:={}
	for o in g.objs.values(): if o.cont: for i in o.cont.items: if i.id in ["transformer","fusebox","pumpseal","generator_i","electronics","wire","antibiotics","bk_gen","pistol","rifle","shotgun","axe"]: parts[i.id]=int(parts.get(i.id,0))+i.n
	print("  key parts in town ",parts)
	# walk upstairs through real movement
	var up=null
	for b in g.blds.slice(1): if b.plan=="h_two": up=b; break
	var tgt:=-1
	for r in up.rooms: if g.rooms[r].l==1 and g.rooms[r].t=="bedroom": for i in g.rooms[r].cells: if G.nav.star.has_point(i): tgt=i
	var c:=Grid.cell_of(tgt); var s:=G.free_near(up.door.x,up.door.y+(-2 if up.rot else 2)); place(s.x,s.y); for k in g.edges: g.edges[k].lock=false
	var done:=[false]; G.player.goto_do(c.x+.5,c.y+.5,1,.5,func(): done[0]=true)
	for q in 60: await secs(.5); _doors(); if done[0]: break
	check("player climbs stairs to an upper bedroom",G.player.l==1 and absf(G.player.y-3.0)<.05,"level %d y %.2f"%[G.player.l,G.player.y]); await frames(40); await shot("upstairs")
	G.player.goto_do(s.x,s.y,0,.6,func(): pass)
	for q in 60: await secs(.5); _doors(); if G.player.auto==null: break
	check("and comes back down",G.player.l==0)
func _doors()->void: # opens doors in the player's way, as pressing E would
	var p:=G.player
	for d in 4: var k:=Grid.edge_key(int(p.x),int(p.z),p.l,d); if G.g.kind(k) in [2,7,8] and not G.g.rec(k).open: G.g.rec(k).lock=false; G.toggle_door(k)
func t_senses()->void:
	await start({"grace":0,"zpop":0.0,"npcs":0}); clear_z(); var p:=G.player; var s:=open_spot(); G.sim.type="clear"; G.sim.cloud=0; await hours(3); clear_z(); place(s.x,s.y); await frames(5)
	var a:=G.zeds.spawn(s.x+10,s.y,0); a.yaw=PI*.5; await secs(1.5); check("facing away does not notice a still player",a.st!=Zeds.PURSUE,Zeds.NAMES[a.st])
	a.yaw=-PI*.5; a.st=Zeds.IDLE; a.t=5; await secs(1.5); check("sees the player in its cone and pursues",a.st in [Zeds.PURSUE,Zeds.ALERT,Zeds.ATTACK],Zeds.NAMES[a.st])
	# occlusion: put a wall between
	clear_z(); var B:Dictionary; for b in G.g.blds.slice(1): if b.plan=="grocery": B=b
	place(B.x+3.5,B.y+B.h+1.5); var w:=G.zeds.spawn(B.x+3.5,B.y+B.h-5.5,0); w.yaw=0; w.st=Zeds.IDLE; w.t=9; var clr:=G.g.los(w.x,w.z,p.x,p.z,0); await secs(1.2); check("line of sight result matches walls",(w.st==Zeds.PURSUE or w.st==Zeds.ALERT or w.st==Zeds.ATTACK)==clr,"los %s state %s"%[clr,Zeds.NAMES[w.st]])
	# lose track
	clear_z(); place(s.x,s.y); a=G.zeds.spawn(s.x+7,s.y,0); a.yaw=-PI*.5; await secs(2.0); var was:=a.st; place(60,200); var states:={}; for q in 30: await secs(1); states[Zeds.NAMES[a.st]]=true; if a.st in [Zeds.IDLE,Zeds.WANDER]: break
	check("loses a player who is gone, after searching",was==Zeds.PURSUE and a.st in [Zeds.RETURN,Zeds.IDLE,Zeds.WANDER] and states.has("search"),"%s -> %s"%[Zeds.NAMES[was],states.keys()])
	# hearing
	clear_z(); place(s.x,s.y); a=G.zeds.spawn(s.x+20,s.y,0); a.yaw=PI*.5; await secs(.3); G.noise(s.x,s.y,0,40,"test"); check("noise makes it investigate",a.st==Zeds.INVESTIGATE); await secs(12); check("it walks to the sound",Vector2(a.x-s.x,a.z-s.y).length()<16,"%.1f m"%Vector2(a.x-s.x,a.z-s.y).length())
	a.st=Zeds.IDLE; a.x=s.x+30; G.noise(s.x,s.y,0,8,"quiet"); check("quiet noise far away is ignored",a.st==Zeds.IDLE)
	# stealth radius
	p.crouch=false; var v1:=G.sight_to_player(); p.crouch=true; var v2:=G.sight_to_player(); p.crouch=false; check("crouching shortens sight range",v2<v1*.7,"%.1f -> %.1f"%[v1,v2])
	# doors: zombie breaks in
	clear_z(); var H:Dictionary=G.g.blds[1]; var i:int=-1; for r in H.rooms: if G.g.rooms[r].l==0: for q in G.g.rooms[r].cells: if G.nav.star.has_point(q): i=q
	var c:=Grid.cell_of(i); place(c.x+.5,c.y+.5); var out:=G.free_near(H.door.x+.5,H.door.y+(-3 if H.rot else 4)); var dk:=0
	for q in 4: a=G.zeds.spawn(out.x+q*.3,out.y,0); a.aware=1.3; a.tgt=p; a.st=Zeds.PURSUE; a.tx=p.x; a.tz=p.z; a.t=60
	G.god=true; var hp0:=0.0
	for k in G.g.edges: hp0+=G.g.edges[k].hp
	for q in 60: await secs(1); for z in G.zeds.L: z.t=60; z.tx=p.x; z.tz=p.z; if z.st==Zeds.SEARCH: z.st=Zeds.PURSUE
	var hp1:=0.0
	for k in G.g.edges: hp1+=G.g.edges[k].hp
	var ins:=0; for z in G.zeds.L: if G.g.bld[Grid.ci(int(z.x),int(z.z))]==H.id: ins+=1
	check("zombies batter through doors or windows",hp1<hp0-20 or ins>0,"damage %.0f, inside %d of 4"%[hp0-hp1,ins]); await frames(10); await shot("siege")
func t_fight()->void:
	await start({"grace":0,"zpop":0.0,"npcs":0}); clear_z(); var p:=G.player; var s:=open_spot(); place(s.x,s.y); await hours(3); clear_z(); p.equip(Item.make("ballbat"),"primary"); var a:=G.zeds.spawn(s.x+1.3,s.y,0); a.hp=400; var n:=0; var mn:=100.0; G.god=true
	while a in G.zeds.L and n<80:
		# Follow through after knockback. God mode suppresses the opponent's pursuit.
		var d:=Vector2(a.x-p.x,a.z-p.z)
		if d.length()>1.48:
			var ctl:=CTL.duplicate(); ctl.move=d.normalized()
			for q in 5: G._step(1.0/30,ctl)
		p.yaw=atan2(a.x-p.x,a.z-p.z); p.aim_at=Vector3(a.x,0,a.z); p.attack()
		mn=minf(mn,p.body.stamina); await secs(.5); n+=1
	check("a zombie dies to a bat",not a in G.zeds.L,"%d swings, stamina %.0f, bat %.2f"%[n,p.body.stamina,p.eq.primary.cond]); check("kill counted, corpse left",G.zeds.kills==1 and G.zeds.corpses.size()==1); check("stamina spent and weapon worn",mn<97 and p.eq.primary.cond<1.0,"lowest stamina %.0f, bat %.2f"%[mn,p.eq.primary.cond])
	var gun:=Item.make("shotgun"); gun.ammo=6; p.equip(gun,"primary"); for q in 5: G.zeds.spawn(s.x+4+q*.4,s.y+q*.2-.4,0)
	var far:=G.zeds.spawn(s.x-45,s.y,0); var m0:=G.zeds.L.size(); for q in 6: p.yaw=PI*.5; p.aim_at=Vector3(s.x+6,0,s.y); p.aim=true; p.attack(); await secs(1.2)
	check("shotgun drops several",G.zeds.L.size()<m0-1,"%d left of %d"%[G.zeds.L.size(),m0]); check("the shots drew a distant zombie",far.st==Zeds.INVESTIGATE or far.x>s.x-44)
	var amm:=Item.make("shells",10); p.inv.add(amm); p.reload(); await secs(6); check("reload uses shells",gun.ammo==6 and p.count("shells") in [4,5],"%d in gun, %d left"%[gun.ammo,p.count("shells")])
	# being attacked
	clear_z(); G.god=false; p.body.hp=100; place(s.x,s.y); for q in 3: a=G.zeds.spawn(s.x+.8,s.y+q*.5,0); a.aware=1.3; a.tgt=p; a.st=Zeds.PURSUE; a.t=20
	await secs(14); var w:=0; for k in Body.PARTS: if p.body.parts[k].cut>0: w+=1
	check("attackers wound specific body parts",w>0,"%d parts, hp %.0f, bleeding %.2f, pain %.0f"%[w,p.body.hp,p.body.bleeding(),p.body.pain()]); check("panic rises",p.body.panic>10,p.body.panic); await frames(5); await shot("fight")
	clear_z(); p.body.hp=80; p.dead=false
	for k in Body.PARTS: p.body.parts[k]=Body.new().parts[k]
	var f0:=p.body.leg_factor(); p.body.wound("l_leg",50,.5,false,60); check("a broken leg slows the player",p.body.leg_factor()<f0-.3,"%.2f -> %.2f"%[f0,p.body.leg_factor()]); p.inv.add(Item.make("bandage",3)); p.inv.add(Item.make("splint")); p.inv.add(Item.make("disinfectant")); G.inter.treat("l_leg","bandage"); G.inter.treat("l_leg","disinf"); G.inter.treat("l_leg","splint"); await secs(18); var L:Dictionary=p.body.parts.l_leg; check("first aid works",L.dress>.3 and L.splint and L.clean>.9 and p.body.bleeding()<.1,"dress %.2f clean %.2f"%[L.dress,L.clean]); p.body.hunger=0; p.body.thirst=0
	for d in 6: p.body.hunger=5; p.body.thirst=5; await hours(24)
	check("wound heals over days",p.body.parts.l_leg.cut<25,"cut %.0f frac %.0f"%[p.body.parts.l_leg.cut,p.body.parts.l_leg.frac])
	p.body.hp=.5; p.body.wound("torso",80,3.0); p.body.cause="the dead"; TranslationServer.set_locale("zh"); await hours(1); await get_tree().create_timer(5.5).timeout; check("death screen",G.over and is_instance_valid(app.ui.over) and app.ui.over.modulate.a>.9); await shot("death"); check("back to menu from the death screen",(await press("Back to menu") or await press("回到主菜单")) and app.menu!=null)
func press(_t:String)->bool: return false
func t_needs()->void:
	await start({"zpop":0.0,"npcs":0}); clear_z(); var p:=G.player; var b:=p.body; var h0:=b.hunger; var t0:=b.thirst; await hours(10); check("hunger and thirst rise",b.hunger>h0+20 and b.thirst>t0+30,"hunger %.0f thirst %.0f fatigue %.0f"%[b.hunger,b.thirst,b.fatigue])
	var beans:=p.find(func(i): return i.id=="beans"); var h1:=b.hunger; G.inter._eat(beans); await secs(4); check("eating works",b.hunger<h1-20 and p.count("beans")==0); var wb:=p.find(func(i): return i.cat()=="water"); var t1:=b.thirst; G.inter.item(wb)[0].f.call(); await secs(3); check("drinking works",b.thirst<t1-20 and wb.water<.5,"%.0f -> %.0f"%[t1,b.thirst])
	b.fatigue=80; b.thirst=10; b.hunger=10; var tm:=G.time; G.sleep(obj("bed_double")); var ts:=Time.get_ticks_msec()
	while G.sleeping and Time.get_ticks_msec()-ts<20000: await get_tree().process_frame

	check("sleep restores",b.fatigue<10 and G.time-tm>240,"slept %.1f h, fatigue %.0f"%[(G.time-tm)/60.0,b.fatigue])
	# cold and wet
	var s:=open_spot(); place(s.x,s.y); G.cfg.season=3; G.sim.snow=1; for k in ["top","legs"]: p.eq[k]=null
	await frames(3); b.wet=80; b.hunger=5; b.thirst=5; for q in 120: G.tick_minute()
	await frames(3); check("exposure chills the body",b.temp<36.0,"%.1f C outside %.1f C"%[b.temp,G.sim.temp]); p.eq.top=Item.make("winterjacket"); p.eq.legs=Item.make("winterpants"); p.eq.head=Item.make("beanie"); p.eq.hands=Item.make("wintergloves"); p.dress(); b.wet=0; var bt:=b.temp; b.hunger=5; b.thirst=5; print("cold start ambient=",G.sim.temp," wet=",b.wet," snow/rain=",G.sim.gr," weather=",G.sim.type," insulation=",p.insulation()," proof=",p.rainproof())
	for t in 4:
		await hours(1)
		print("rewarming h",t+1," ambient=",G.sim.temp," wet=",b.wet," snow/rain=",G.sim.gr," weather=",G.sim.type," core=",b.temp)
	check("winter clothes warm it again",b.temp>bt+.3,"%.1f -> %.1f"%[bt,b.temp])
	var sick:=0
	for q in 30:
		b.sick=0; var food:=Item.make("chicken"); p.inv.add(food); G.inter._ate(food)
		if b.sick>0: sick+=1
	check("raw meat is risky",sick>5 and sick<29,"%d of 30"%sick); check("skills gain",p.lv.carpentry==4 and p.xp.fitness>=0); p.gain("carpentry",400); check("levels up",p.lv.carpentry>4)
	b.hunger=100; b.thirst=100; b.hp=60; await hours(30); check("neglect kills",G.over,p.body.cause)
