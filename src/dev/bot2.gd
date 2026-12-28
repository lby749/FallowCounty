extends "res://src/dev/bot.gd"
func give(ids:Array,n:=40)->void: for i in ids: G.player.inv.add(Item.make(i,n))
func _put(id:String,w:Vector3)->void:
	G.begin_build(id); var a:=G.aim_build(w)
	if a[0]: G.do_build(a)
	else: print("   cannot place ",id," ",w)
	G.build=null; await secs(14)
func _field()->Vector2i:
	var g:=G.g
	for y in range(45,240): for x in range(40,240):
		var good:=true
		for b in range(-1,6): for a in range(-1,6): var i:=Grid.ci(x+a,y+b); if good and (g.solid[i] or g.fl[i] or g.terr[i]>2 or g.en[i] or g.ew[i] or g.bld[i]): good=false
		if good: return Vector2i(x,y)
	return Vector2i.ZERO
func t_build()->void:
	await start({"zpop":0.0,"npcs":0}); clear_z(); var p:=G.player; var g:=G.g; var f:=_field(); var X:=f.x; var Y:=f.y; place(X+1.5,Y+1.5); give(["plank","nails","screws","rag","tarp","jar"],200)
	for t in ["hammer","saw","shovel","screwdriver"]: p.inv.add(Item.make(t))
	p.lv.carpentry=5; await frames(5)
	for q in 3: await _put("wall_wood" if q!=1 else "doorframe",Vector3(X+q+.5,0,Y+2.98)); await _put("wall_wood",Vector3(X+q+.5,0,Y+.02)); await _put("wall_wood",Vector3(X+.02,0,Y+q+.5)); await _put("wall_wood" if q!=1 else "window",Vector3(X+2.98,0,Y+q+.5))
	var dk:=Grid.ek(X+1,Y+3,0,0); var wk:=Grid.ek(X+3,Y+1,0,1); check("walls, door and window stand",g.kind(dk)==Grid.DOOR and g.kind(Grid.ek(X,Y,0,0))==Grid.WALL and g.kind(wk)==Grid.WINDOW)
	check("walls block walking and sight",not g.los(X+1.5,Y+1.5,X+.5,Y-1.5,0) and G.nav.cross(X,Y,0,2)==-1)
	for y in 3: for x in 3: await _put("roof",Vector3(X+x+.5,0,Y+y+.5))
	await frames(12); check("roofed hut counts as indoors",G.indoors and G.in_bld>0,"roofed %d bld %d"%[g.roofed[Grid.ci(X+1,Y+1)],G.in_bld]); await _put("crate",Vector3(X+.5,0,Y+.5)); var cr=g.objs_at(X,Y,0)
	check("crate placed and usable",cr.size()==1 and cr[0].has("cont")); app.ui.move_item(p.find(func(i): return i.id=="screws"),p.inv,G.box_of(cr[0])); await secs(30); check("items go into the crate",G.box_of(cr[0]).count("screws")>0)
	G.inter._board(wk); check("window barricaded",g.rec(wk).plank==1); var before:float=g.rec(dk).hp; G.hurt_edge(dk,50,X,Y); check("built door takes damage",g.rec(dk).hp<before); await frames(50); await shot("hut"); check("route planner uses the new door",G.nav.path(X+1.5,Y+1.5,0,X+1.5,Y+6.5,0,true).size()>0)
	var ch:=g.add_obj("chair",X+2,Y,0,0); G.lift(ch); check("furniture lifts",not g.objs.has(ch.id)); G.build.rot=1; var a:=G.aim_build(Vector3(X+2.5,0,Y+2.5)); if a[0]: G.do_build(a)
	check("and is set down elsewhere",g.objs.has(ch.id) and ch.x==X+2 and ch.y==Y+2); G.build=null
	G.begin_build("signpost"); check("no building through a shut door",not G.aim_build(Vector3(X+1.5,0,Y+4.5))[0]); G.build=null
	place(X+1.5,Y+2.5); G.toggle_door(dk)
	await _put("signpost",Vector3(X+1.5,0,Y+4.5)); check("settlement founded",G.home!=null); p.inv.add(Item.make("log",2)); var n0:=p.count("plank")
	for r in DB.table("recipes"): if r[0]=="planks": G.craft(r)
	await secs(10); check("crafting consumes and produces",p.count("plank")==n0+3 and p.count("log")==1)
	p.x=X+1.5; p.z=Y+1.5; p.body.wound("l_arm",30,.2); G.sim.snow=.4; g.rec(dk).open=true; g.refresh_edge(dk); G.marks.append([5,5,"hello",1]); var objs:=g.objs.size(); var tm:=G.time; var ply:=p.count("plank"); check("save writes",G.save_game("test")); var fa:=FileAccess.open(Game.save_path("test"),FileAccess.READ); var sz:=fa.get_length(); fa.close(); var t0:=Time.get_ticks_msec()
	await app.load_game("test"); G=app.game; p=G.player; g=G.g; print("  save %d KB, load %d ms"%[sz/1024,Time.get_ticks_msec()-t0]); check("structures persist",g.kind(dk)==Grid.DOOR and g.rec(dk).open and g.rec(wk).plank==1 and g.roofed[Grid.ci(X+1,Y+1)]==1); check("objects persist",g.objs.size()==objs,"%d vs %d"%[g.objs.size(),objs]); check("container contents persist",G.box_of(g.objs_at(X,Y,0)[0]).count("screws")>0)
	check("player state persists",p.count("plank")==ply and p.body.parts.l_arm.cut>20 and absf(p.x-X-1.5)<.1); check("world state persists",G.time>=tm and G.sim.snow>.35 and G.home!=null and G.player.known.notes.size()==1 and G.marks.is_empty()); await frames(30); await shot("reloaded"); G.tick_minute(); await secs(2); check("the loaded game keeps running",not p.dead)
	for q in ["test.fcs","test.fcs.meta"]: DirAccess.remove_absolute("user://saves/"+q)
func t_infra()->void:
	await start({"grace":0,"zpop":0.0,"npcs":0,"weather":0.0}); clear_z(); var p:=G.player; var g:=G.g; var S:=G.sim; S.power_day=99; S.water_day=99; S.cool=2000 # isolate powered cooling from random outages, also tested explicitly below
	G.god=true; await hours(1); var fr:=obj("fridge"); var fz:=obj("freezer"); var cb:=obj("counter")
	for o in [fr,fz,cb]: G.box_of(o).items.clear(); G.box_of(o).add(Item.make("steak"))
	var sk:=obj("kitchensink"); check("mains water runs",G.water_in(sk)>50 and G.taint_in(sk)<.1); check("grid powers fridges",S.powered(fr)); await _days(2); var a:Item=fr.cont.items[0]; var b:Item=cb.cont.items[0]; var c:Item=fz.cont.items[0]; check("cold slows spoilage",a.age<b.age*.5 and c.age<.1 and c.frozen,"fridge %.2f counter %.2f freezer %.2f days"%[a.age,b.age,c.age])
	S.power_day=0; S.water_day=0; await hours(1); check("grid failure cuts power",not S.powered(fr)); check("water failure empties taps",G.water_in(sk)<1.0,G.water_in(sk)); var ag:=a.age; await _days(1); check("food spoils faster without power",a.age-ag>.35,"%.2f per day"%(a.age-ag))
	var gn:=g.add_obj("generator",fr.x,fr.y+(4 if g.solid[Grid.ci(fr.x,fr.y+4)]==0 else -4),0,0); gn.st.own=true; gn.st.fuel=8.0; gn.st.on=true; await hours(1); check("generator restores local power",S.powered(fr),S.nets.map(func(n): return [n.live,n.supply,n.load])); var f0:float=gn.st.fuel; await hours(5); check("and burns fuel",gn.st.fuel<f0,"%.1f -> %.1f L"%[f0,gn.st.fuel])
	var heard:float=G.sound_heat[G.zeds.region(gn.x,gn.y)]; check("and is loud",heard>3,heard); gn.st.on=false; await hours(1); check("shut down, dark again",not S.powered(fr)); var bk:=g.add_obj("batterybank",gn.x+2,gn.y,0,0); bk.st.kwh=20.0; await hours(1); check("battery bank carries the load",S.powered(fr),bk.st.kwh)
	var co:=g.add_obj("collector",150,170,0,0,true); app.ui._wx("rain"); S.temp=10; await hours(4); check("rain fills collectors",float(co.st.get("water",0))>15,"%.0f L at %.0f C"%[co.st.get("water",0),S.temp]); check("ground is wet",S.wet>.5,S.wet); app.ui._wx("clear")
	var pl:=g.add_obj("planter",152,172,0,0,true); pl.st={"crop":"carrot","stage":0.0,"moist":60.0,"health":100.0}
	for d in 10: await _days(1); pl.st.moist=70.0
	check("watered carrots ripen in season",pl.st.stage>=4,"stage %.1f T %.0f health %.0f"%[pl.st.stage,S.temp,pl.st.health]); G.inter._harvest(pl); var nn:=0
	for k in G.ground: nn+=G.ground[k].items.filter(func(i): return i.id=="carrot").size()
	check("harvest yields food",nn>=2,nn); var dry:=g.add_obj("planter",153,172,0,0,true); dry.st={"crop":"carrot","stage":1.0,"moist":0.0,"health":30.0}; await _days(1); check("neglected crops wither",dry.st.health<20,dry.st.health)
	var cp:=g.add_obj("coop",156,172,0,0,true); cp.st.hens=8; G.box_of(cp).items.clear(); cp.cont.add(Item.make("animalfeed",40)); await _days(2); check("fed hens lay",cp.cont.count("eggs")>0,"%d eggs"%cp.cont.count("eggs"))
	for i in WorldSim.PROJECT.power[1]: p.inv.add(Item.make(i,30))
	G.inter._install("power"); check("parts installed",S.restore_ready("power")); G.inter._restore("power"); await hours(1); check("county grid restored",S.grid_on() and S.powered(fr)); await _days(18); check("vegetation creeps in",S.over>.2,S.over); check("seasons turn",S.season()>=2,S.season_name())
func _days(n:int)->void:
	for d in n*4: G.player.body.hunger=5; G.player.body.thirst=5; G.player.body.fatigue=5; G.player.body.hp=100; await hours(6)
func t_car()->void:
	await start({"zpop":0.0,"npcs":0}); var p:=G.player; await hours(3); clear_z(); G.god=true
	for q in G.cars.L.duplicate(): if absf(q.z-143.5)<6: G.cars.unpark(q); G.cars.L.erase(q); q.vis.queue_free()
	var c=G.cars.add("car1",92,144.5,PI*.5,.9); c.key=true; c.locked=false; c.fuel=30; c.batt=1; c.parts={"engine":.9,"battery":.9,"tires":.9,"brakes":.9}; place(92,147); await frames(4); p.car=c
	for q in 6: if not c.eng: G.cars.toggle(c)
	check("engine starts",c.eng); var f0:float=c.fuel; var x0:float=c.x; var k:=CTL.duplicate(); k.thr=1.0
	for i in 105: G._step(1.0/30,k)
	check("car accelerates",c.v>6 and c.x>x0+15,"%.0f km/h, %.0f m"%[c.speed_kmh(),c.x-x0]); await frames(4); await shot("drive"); k.steer=.5
	for i in 14: G._step(1.0/30,k)
	check("steering turns it",absf(c.yaw-PI*.5)>.05,c.yaw-PI*.5); k.thr=0; k.steer=0; k.brake=true
	for i in 90: G._step(1.0/30,k)
	check("brakes stop it",absf(c.v)<.3); check("fuel burned",c.fuel<f0,"%.3f L"%(f0-c.fuel)); c.x=200; c.z=144.5; c.yaw=PI*.5; c.v=0; clear_z()
	for q in 3: G.zeds.spawn(214+q*2,144.5,0)
	k.brake=false; k.thr=1
	for i in 110: G._step(1.0/30,k)
	check("ramming hurts zombies",G.zeds.L.size()<3 or G.zeds.L.any(func(a): return a.hp<70),"%d left"%G.zeds.L.size()); var B:Dictionary=G.g.blds[1]; c.x=B.x+B.w*.5; c.z=B.y-3.5; c.yaw=0; c.v=11; var e0:float=c.parts.engine
	for i in 40: G._step(1.0/30,k)
	check("walls stop and damage it",c.z<B.y+.5 and c.parts.engine<e0,"engine %.2f -> %.2f"%[e0,c.parts.engine]); check("engine noise carries",G.rings.any(func(r): return r[4]=="engine" and r[2]>16)); c.z=B.y-4.5; c.eng=false; G.cars.leave(c); check("driver gets out on free ground",p.car==null and G.g.solid[Grid.ci(int(p.x),int(p.z))]==0); check("parked car blocks movement",c.occ.size()>3)
	var tr=G.cars.box(c); p.inv.add(Item.make("tire")); app.ui.move_item(p.find(func(i): return i.id=="tire"),p.inv,tr); await secs(4); check("trunk stores cargo",tr.count("tire")>=1); p.inv.add(Item.make("enginepart")); p.inv.add(Item.make("wrench")); c.parts.engine=.1; G.inter.car_fix(c,"engine"); await secs(16); check("part replacement repairs",c.parts.engine>.5,c.parts.engine); app.ui.open("car",c); await frames(12); await shot("carpanel"); app.ui.shut(app.ui.wins.car)
	var pk=G.cars.add("pickup",110,144.5,PI*.5,.9); var tw=G.cars.add("car2",103,144.5,PI*.5,.3); pk.tow=tw; tw.towed=pk; pk.key=true; pk.eng=true; pk.fuel=20; pk.v=0; p.car=pk; k.steer=0; k.thr=.8; var tx:float=tw.x
	for i in 90: G._step(1.0/30,k)
	check("tow rope pulls",tw.x>tx+8 and Vector2(tw.x-pk.x,tw.z-pk.z).length()<9,"%.1f m behind, moved %.0f m"%[Vector2(tw.x-pk.x,tw.z-pk.z).length(),tw.x-tx])
func t_npc()->void:
	await start({"grace":0,"zpop":.35,"npcs":10}); var p:=G.player; var N:=G.npcs; G.god=true; var pos:={}
	for n in N.L: pos[n.id]=Vector2(n.x,n.z)
	for q in G.npcs.L.size(): if q%2==0: G.npcs.L[q].thirst=95.0
	var neighbor:=N.spawn(p.x+4,p.z+6,false)
	neighbor.thirst=92; neighbor.hunger=10; neighbor.hp=100
	var flask:=Item.make("waterbottle"); flask.water=.7; neighbor.inv.add(flask)
	var tasks:={}
	for q in 75: await secs(1); for n in N.L: if n.task!="": tasks[n.task]=int(tasks.get(n.task,0))+1
	check("survivors choose tasks on their own",tasks.size()>=2 and tasks.has("drink") and neighbor.thirst<90,tasks); await _days(1); var moved:=0
	for n in N.L: if pos.has(n.id) and pos[n.id].distance_to(Vector2(n.x,n.z))>4: moved+=1
	check("they move about off-screen too",moved>=3,"%d moved, %d alive"%[moved,N.L.size()]); var inv:=0
	for n in N.L: inv+=n.inv.items.size()
	check("they gather supplies",inv>N.L.size()*2,inv); var H:Dictionary=G.g.blds[G.safe_bld]; clear_z(); while int(G.sim.hour())!=9: G.tick_minute()
	clear_z(); var c:=G.free_near(H.door.x+.5,H.door.y+(-3 if H.rot else 3)); place(c.x,c.y); await frames(3); var bd:=G.g.add_obj("signpost",int(c.x),int(c.y),0,0,true); bd.st.own=true; G.set_home(bd); var st:=0
	for r in H.rooms: for i in G.g.rooms[r].cells: for o in G.g.at.get(i,[]): if o.has("cont") and st<5: o.st.own=true; G.box_of(o); st+=1
	for q in 14: G.storage()[0].cont.items.append(Item.make("beans"))
	for q in 3: var cl:=G.free_near(c.x+q*2,c.y+2); G.g.add_obj("bedroll",int(cl.x),int(cl.y),0,0,true)
	var co:=G.g.add_obj("collector",int(c.x)+3,int(c.y)+1,0,0,true); co.st.water=150.0; var m=N.spawn(c.x+2,c.y+2,false); m.trust=60; m.greed=0; m.infected=false; G.inter._invite(m); check("a trusting survivor joins",m.member); m.job="rest"; m.hunger=70; m.thirst=70; m.fatigue=5
	for q in 45: await secs(2); if m.hunger<60 and m.thirst<60: break
	check("members eat and drink from the stores",m.hunger<60 and m.thirst<60,"hunger %.0f thirst %.0f task %s"%[m.hunger,m.thirst,m.task]); var pl:=G.g.add_obj("planter",int(c.x)+5,int(c.y)+3,0,0,true); pl.st={"crop":"carrot","stage":4.0,"moist":50.0,"health":100.0}; m.job="farm"; m.path=PackedVector3Array(); m.wait=0; m.fatigue=5
	for q in 60: await secs(1); if not pl.st.has("crop"): break
	check("farm job harvests a ripe plot",not pl.st.has("crop"),"%s at %.0f m"%[m.task,Vector2(m.x-pl.x,m.z-pl.y).length()]); m.job="follow"; m.path=PackedVector3Array(); m.wait=0; var c2:=G.free_near(c.x+12,c.y+(-4 if H.rot else 4)); place(c2.x,c2.y)
	for q in 25: await secs(1)
	check("follow job keeps up",Vector2(m.x-p.x,m.z-p.z).length()<6,"%.1f m"%Vector2(m.x-p.x,m.z-p.z).length()); var z:=G.zeds.spawn(m.x+3,m.z,0); z.hp=60; m.courage=.9; m.hp=100
	for q in 20: await secs(1); if not z in G.zeds.L: break
	check("survivor deals with a lone zombie",not z in G.zeds.L or m.task in ["fight","flee"],m.task); app.ui.open("settle"); await frames(20); await shot("settle"); app.ui.shut(app.ui.wins.settle); app.ui.open("trade",m); await frames(10); await shot("trade")
func t_misc()->void:
	await start({"npcs":0,"zpop":0.0}); clear_z(); var p:=G.player; G.god=true; print("  sound sets ",app.sfx.bank.size()); await frames(90); var playing:=0; for k in app.sfx.beds: if app.sfx.beds[k][0].playing: playing+=1
	check("ambience and music play",playing>=2,playing); var cap:=AudioEffectCapture.new(); AudioServer.add_bus_effect(0,cap); G.sfx.at("pistol",p.x+2,p.z,p.l,6); await get_tree().create_timer(.4).timeout; var pk:=0.0; for v in cap.get_buffer(cap.get_frames_available()): pk=maxf(pk,absf(v.x)+absf(v.y))
	check("the mix carries signal",pk>.01,"peak %.3f"%pk); var need:=[]; for n in ["step_wood","step_grass","step_snow","step_wet","step_hard","door_open","glass","thunder","engine_loop","gen_loop","heli_loop","z_moan","shotgun","rifle","eat","drink","horn","hammer","siren"]: if not app.sfx.bank.has(n): need.append(n)
	check("every sound the game asks for exists",need.is_empty(),need); var lk:=0; for o in G.g.objs.values(): if o.has("lock") and o.st.get("locked",false): lk+=1
	check("gun lockers start locked",lk>0,lk); var t0:=G.time; var bk:=Item.make("bk_carp2"); p.inv.add(bk); G.inter._read(bk); await secs(16); check("reading takes game time and boosts learning",G.time-t0>80 and p.boost.has("carpentry"),"%d min"%int(G.time-t0)); var lamp=null; for o in G.sim.all("light"): if not o.has("street") and o.st.get("on",false) and G.sim.powered(o): lamp=o
	var a:=_lit_n(); G.sim.power_day=0; await hours(1.1); var b:=_lit_n(); check("windows go dark with the grid",a>0 and b==0,"%d -> %d"%[a,b]); var ch=null
	for o in G.g.objs.values(): if o.def=="chair": ch=o; break
	var n0:=G.g.objs.size(); G.lift(ch); G.save_game("misc"); check("saving while carrying furniture keeps it",G.g.objs.size()==n0); DirAccess.remove_absolute("user://saves/misc.fcs"); DirAccess.remove_absolute("user://saves/misc.fcs.meta")
	var w0:=get_window().size; var worst:=0.0
	for sz in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(1366,768)]: for rows in [540,450,300]:
		get_window().size=sz; await frames(3); G.stage.pixel_rows=rows; await frames(3)
		for q in [Vector3(2,0,1),Vector3(-3,0,2),Vector3(4,0,-4)]: var wp=Vector3(p.x,p.y,p.z)+q; worst=maxf(worst,G.stage.ground_at(G.stage.to_screen(wp),p.y).distance_to(wp))
		var cover:Vector2=Vector2(G.stage.vp.size)*G.stage.zoom-get_viewport().get_visible_rect().size; if cover.x<-.5 or cover.y<-.5: worst=99.0
	check("picking stays exact at any window and pixel size",worst<.05,"%.3f m"%worst); get_window().size=w0; G.stage.pixel_rows=450; await frames(4)
	place(114.5,143.5); while int(G.sim.hour())!=22: G.tick_minute()
	await frames(60); await shot("nightstreet"); var fl:=Item.make("flashlight"); p.equip(fl,"light"); fl.on=true; p._lights(); p.yaw=PI*.6; await frames(30); await shot("torch"); fl.on=false; p._lights(); var cc=G.cars.add("suv",118,146,PI*.5,.9); cc.lamp=true; cc.batt=1; p.car=cc; await frames(40); await shot("headlights")
func _lit_n()->int:
	var n:=0
	for k in G.g.edges: if G.g.edges[k].get("lit",false): n+=1
	return n
func _states()->Dictionary:
	var z:={}
	for a in G.zeds.L: var k:String=Zeds.NAMES[a.st]; z[k]=int(z.get(k,0))+1
	return z
func t_perf()->void: # real-time measurements in the rendered game; vsync off
	await start({"grace":0,"zmax":400,"npcs":8}); var vp:=G.stage.vp.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(vp,true); G.god=true; await hours(3); place(140,161); await frames(120); print("  window ",get_window().size," internal ",G.stage.vp.size," gpu ",RenderingServer.get_video_adapter_name())
	for n in [int(G.zeds.L.size()),100,200,300]:
		if n>G.zeds.L.size(): app.ui.spawn_z(n-G.zeds.L.size())
		for a in G.zeds.L: a.aware=1.3; a.tgt=G.player; a.st=Zeds.PURSUE; a.tx=G.player.x; a.tz=G.player.z; a.t=30
		await frames(60); var L:=[]; var gpu:=0.0; var z:=0; var sums:={}; var t0:=Time.get_ticks_usec(); var last:=t0
		while Time.get_ticks_usec()-t0<4000000: await get_tree().process_frame; var now:=Time.get_ticks_usec(); L.append(now-last); last=now; gpu+=RenderingServer.viewport_get_measured_render_time_gpu(vp); z+=G.perf.zeds; for k in G.perf: sums[k]=int(sums.get(k,0))+G.perf[k]
		L.sort(); print("  %d active zombies: average %.0f fps, 1%% low %.0f fps, frame %.2f ms, gpu 3D %.2f ms, zombie AI %.2f ms per step"%[G.zeds.L.size(),L.size()/4.0,1e6/L[int(L.size()*.99)],4000.0/L.size(),gpu/L.size(),z/1000.0/L.size()])
		for k in sums: sums[k]=sums[k]/L.size()
		print("     us per frame ",sums," draw calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," pending chunks ",G.view.pending()," states ",_states())
		if n==300: check("60 fps in the crowded scene",1e6/L[int(L.size()*.99)]>=60.0 and G.zeds.L.size()>=280,G.zeds.L.size())
func t_horde()->void: # navigation stability and cost with many active pursuers
	await start({"grace":0,"zpop":0.0,"npcs":0,"zmax":400}); clear_z(); await hours(4); clear_z(); G.god=true; var p:=G.player; place(140,161); await frames(80); var n:=int(arg("n","250")); seed(int(arg("seed","7"))+374); app.ui.spawn_z(n)
	for a in G.zeds.L: a.aware=1.3; a.tgt=p; a.st=Zeds.PURSUE; a.tx=p.x; a.tz=p.z; a.t=30
	var t0:=Time.get_ticks_usec(); var us:=0; var worst:=0; var fr:=0; var stuck:=0; var pos:={}; for a in G.zeds.L: pos[a.id]=Vector2(a.x,a.z)
	while Time.get_ticks_usec()-t0<8000000: await get_tree().process_frame; fr+=1; us+=G.perf.zeds; worst=maxi(worst,G.perf.zeds); if fr==60: await shot("horde")
	var dt:=(Time.get_ticks_usec()-t0)/1e6; print("  %d zombies: %.0f fps average, zombie step %.2f ms mean, %.2f ms worst, gpu %.2f ms"%[G.zeds.L.size(),fr/dt,us/1000.0/fr,worst/1000.0,RenderingServer.viewport_get_measured_render_time_gpu(G.stage.vp.get_viewport_rid())]); var near:=0; var bad_cell:=0
	var against_doors:=0
	for a in G.zeds.L:
		var d:=Vector2(a.x-p.x,a.z-p.z).length()
		if d<9: near+=1
		if G.g.solid[Grid.ci(int(a.x),int(a.z),a.l)] or not G.g.walkable(int(a.x),int(a.z),a.l): bad_cell+=1
		if pos.has(a.id) and pos[a.id].distance_to(Vector2(a.x,a.z))<.4 and d>10:
			var edges:=[]; var attack_surface:=false
			for dir in 4:
				var key:=Grid.edge_key(int(a.x),int(a.z),a.l,dir)
				edges.append(G.g.kind(key))
				if key==a.bash and G.g.blocked(key): attack_surface=true
			print("low movement ",a.id," cell ",Vector2(a.x,a.z)," state ",Zeds.NAMES[a.st]," clip ",a.clip," bash ",a.bash," edges ",edges," direction ",G.nav.field_dir(int(a.x),int(a.z),a.l)," path ",a.pi,"/",a.path.size())
			stuck+=1
			if attack_surface: against_doors+=1
	print("collision coverage ",G.zeds.L.size()," · blocked and bashing ",against_doors)
	check("the crowd converges",near>n/8,"%d within 9 m"%near); check("nobody is inside walls or furniture",bad_cell==0,bad_cell); check("few are stuck",stuck<n/8,stuck)
func key(k:int,down:=true)->void: var e:=InputEventKey.new(); e.physical_keycode=k as Key; e.keycode=k as Key; e.pressed=down; Input.parse_input_event(e)
func tap(k:int)->void: key(k); await frames(3); key(k,false); await frames(3)
func mouse(p:Vector2,b:=0,down:=true)->void:
	p*=get_window().content_scale_factor; var m:=InputEventMouseMotion.new(); m.position=p; m.global_position=p; Input.parse_input_event(m); await frames(2)
	if b: var e:=InputEventMouseButton.new(); e.position=p; e.global_position=p; e.button_index=b as MouseButton; e.pressed=down; Input.parse_input_event(e); await frames(2)
func click(p:Vector2,b:=1)->void: await mouse(p,b,true); await mouse(p,b,false)
func find_btn(n:Node,t:String)->Button:
	if n is Button and n.is_visible_in_tree() and n.text.begins_with(t): return n
	for c in n.get_children(): var r:=find_btn(c,t); if r: return r
	return null
func press(t:String)->bool: # clicks a visible button by its label, through the real input path
	var b:=find_btn(app,t)
	if b==null: return false
	var a:Node=b
	while a:
		if a is ScrollContainer: a.ensure_control_visible(b); await frames(3)
		a=a.get_parent()
	var hit:=[false]; b.pressed.connect(func(): hit[0]=true)
	for q in 4: # another program taking the focus between press and release cancels a click; only then try again
		var n:=lost; await click(b.get_global_rect().get_center()); await frames(4)
		if hit[0] or lost==n or not is_instance_valid(b): break
		await frames(20)
	return hit[0]
var lost:=0
func _notification(w:int)->void: if w==NOTIFICATION_WM_WINDOW_FOCUS_OUT: lost+=1
func t_ui()->void:
	TranslationServer.set_locale("en"); app.to_menu(); await frames(5); await shot("menu"); check("menu: New game",await press("New game")); await shot("presets"); check("menu: preset",await press("Classic")); await shot("sandbox"); check("menu: character",await press("Create character")); await frames(8); check("pick an occupation",await press("Farmer")); check("pick traits",await press("Strong") and await press("Drawbacks") and await press("Weak") and await press("Smoker")); check("opposite traits exclude each other",not "strong" in app.menu.ch.traits and "weak" in app.menu.ch.traits,app.menu.ch.traits); await shot("character")
	check("menu: begin",await press("Begin")); for q in 24000: await frames(1); if not app.loading and app.game and app.game.player and not app.game.paused and app.game.view.chunks.size()>60: break
	await frames(100); G=app.game; var p:=G.player; clear_z()
	for actor in G.npcs.L: actor.then=Callable(); actor.hum.queue_free()
	G.npcs.L.clear(); check("farmer starts with seeds",p.count("seed_potato")>0); var x0:=p.x; var z0:=p.z; key(KEY_W); await get_tree().create_timer(.6).timeout; key(KEY_W,false); var d1:=Vector2(p.x-x0,p.z-z0).length(); key(KEY_S); await get_tree().create_timer(.6).timeout; key(KEY_S,false); check("WASD moves",d1>.2 or Vector2(p.x-x0,p.z-z0).length()>.2,"%.2f m"%d1)
	TranslationServer.set_locale("zh"); await tap(KEY_B); check("B opens the inventory",app.ui.wins.has("inv") and app.ui.wins.has("loot")); await frames(10); var row:ItemView=null; for q in _rows(app.ui.wins.inv): if q.item.id=="beans": row=q
	check("rows are listed",row!=null)
	if row: # drag beans to the first quick slot
		var a:=row.get_global_rect().get_center(); var h:Control=app.ui.hotb.get_child(0); var b:=h.get_global_rect().get_center(); await mouse(a,1,true); for q in 8: var m:=InputEventMouseMotion.new(); m.position=a.lerp(b,q/7.0)*get_window().content_scale_factor; m.global_position=m.position; m.relative=(b-a)/8; m.button_mask=MOUSE_BUTTON_MASK_LEFT; Input.parse_input_event(m); await frames(2)
		await mouse(b,1,false); await frames(6); check("drag and drop to the hotbar",p.hot[0]=="beans",p.hot); await click(a,2); await frames(4); check("right-click opens the item menu",app.ui.popup.visible and app.ui.popup.item_count>2,app.ui.popup.item_count); await shot("ctx"); await tap(KEY_ESCAPE); await frames(3)
	await tap(KEY_B); check("B closes it",not app.ui.wins.has("inv")); await tap(KEY_1); await frames(4); check("quick slot eats beans",p.act!=null or p.count("beans")==0); await get_tree().create_timer(3.2).timeout; check("beans eaten",p.count("beans")==0)
	for e in [[KEY_H,"health"],[KEY_K,"skills"],[KEY_N,"craft"],[KEY_J,"build"],[KEY_M,"map"],[KEY_G,"settle"],[KEY_F1,"help"]]: await tap(e[0]); check("key opens "+e[1],app.ui.wins.has(e[1])); await tap(e[0])
	await tap(KEY_CTRL); check("Ctrl crouches",p.crouch); await tap(KEY_CTRL); var y0:=G.stage.want_yaw; await tap(KEY_Z); check("Z turns the camera",absf(G.stage.want_yaw-y0)>1); await tap(KEY_X); await tap(KEY_F); check("F lights the flashlight",p.eq.get("light")!=null and p.eq.light.on); await tap(KEY_F)
	# world right-click on a container
	var best=null; for o in G.g.objs.values(): if o.has("cont") and o.l==p.l and Vector2(o.x-p.x,o.y-p.z).length()<7 and G.view.nodes.has(o.id) and G.view.nodes[o.id].visible and G.g.bld[Grid.ci(o.x,o.y)]==G.in_bld: best=o; break
	if best: G.vis.dirty=true; var sp:=G.stage.to_screen(best.pos()+Vector3(0,.4,0)); app.ui.pointer=sp; await tap(KEY_TAB); await frames(5); check("Tab on furniture offers actions",app.ui.popup.visible and app.ui.popup.item_count>2,"%s: %d entries"%[best.def,app.ui.popup.item_count]); await shot("worldmenu"); await tap(KEY_ESCAPE); await frames(3); check("Esc dismisses the action list",not app.ui.popup.visible and app.ui.wins.is_empty())
	var zz:=G.zeds.spawn(p.x+1.0,p.z,p.l); zz.hp=1; G.god=true; await frames(4); await click(G.stage.to_screen(Vector3(zz.x,p.y,zz.z)),1); check("left click swings at a zombie",p.swing_t>=0 or p.cd>0); G.zeds.L.clear(); await frames(5); await tap(KEY_P); check("P pauses",G.paused); await tap(KEY_P); await tap(KEY_PERIOD); check("period speeds time up",G.speed==3); G.speed=1; await tap(KEY_F5); check("F5 saves",FileAccess.file_exists(Game.save_path(G.slot))); await tap(KEY_ESCAPE); check("Esc opens the menu",app.ui.wins.has("pause")); TranslationServer.set_locale("en"); check("settings open",await press("Settings") or await press("设置")); await frames(5); await shot("settings"); check("back to game",await press("Back")); await frames(3)
	var used:=G.slot; if app.ui.wins.has("pause"): app.ui.shut(app.ui.wins.pause)
	await frames(2); for q in ["save1","save2","save3","autosave"]: if q!=used and FileAccess.file_exists(Game.save_path(q)): print("   note: another save exists: ",q)
	app.to_menu(); await frames(5); check("Continue appears",find_btn(app,"Continue")!=null); await press("Continue"); for q in 24000: await frames(1); if not app.loading and app.game and app.game.player and app.game.view.chunks.size()>60: break
	check("Continue resumes the farmer",app.game.player.occ=="farmer"); for q in [used+".fcs",used+".fcs.meta"]: DirAccess.remove_absolute("user://saves/"+q)
func _rows(n:Node)->Array:
	var o:=[]
	if n is ItemView: o.append(n)
	else: for c in n.get_children(): o.append_array(_rows(c))
	return o
func t_events()->void:
	await start({"grace":0,"npcs":4}); G.god=true; await hours(3); var seen:={}
	for e in ["car_alarm","house_alarm","gunfire","horde","heli","cache","distress","shelter","survivor","outage","siren","mast"]:
		var a:=G.sim.alarms.size(); var h:=G.zeds.hordes.size(); var m:=G.marks.size(); var n:=G.npcs.L.size(); var hl:=G.sim.heli.size(); var heat:=0.0; for q in G.sound_heat: heat+=q
		G.sim.run_event(e); await hours(.2); var h2:=0.0; for q in G.sound_heat: h2+=q
		seen[e]=G.sim.alarms.size()!=a or G.zeds.hordes.size()!=h or G.marks.size()!=m or G.npcs.L.size()!=n or G.sim.heli.size()!=hl or absf(h2-heat)>1.5 or G.sim.out_till>G.time or e=="mast"
	check("every event changes the simulation",not false in seen.values(),seen); var pop0:=G.zeds.pop.duplicate(); await hours(24); var ch:=0; for i in G.zeds.pop.size(): if absf(pop0[i]-G.zeds.pop[i])>.5: ch+=1
	check("regional danger shifts over a day",ch>20,"%d regions changed, total %d"%[ch,G.zeds.total()]); app.ui._wx("storm"); await frames(40); await shot("storm"); app.ui._wx("fog"); await frames(200); await shot("fog")
func t_soak()->void: # wanders the town under time pressure with everything switched on
	await start({"grace":0,"npcs":10,"zpop":1.2,"migrate":2.0}); G.god=true; var p:=G.player; var t0:=Time.get_ticks_msec(); var d:=0; var r:=RandomNumberGenerator.new(); r.seed=5; var mx:=0
	while Time.get_ticks_msec()-t0<float(arg("dur","40"))*1000:
		var b:Dictionary=G.g.blds[1+r.randi()%(G.g.blds.size()-1)]; var c:=G.free_near(b.x+b.w*.5,b.y+b.h*.5); if c!=Vector2.ZERO: place(c.x,c.y)
		p.body.hunger=10; p.body.thirst=10; p.body.fatigue=10; p.body.hp=100; d+=1; if d%4==0: G.sim._director(); G.sim.cool=0
		for q in 30: G._step(1.0/30,{"move":Vector2(r.randf_range(-1,1),r.randf_range(-1,1)).normalized(),"aim":r.randf()<.3,"run":r.randf()<.5,"sprint":false,"thr":0.0,"steer":0.0,"brake":false})
		p.attack(); await frames(3); await hours(1.0); mx=maxi(mx,G.zeds.L.size())
	print("  simulated %.1f days, visited %d places, up to %d active zombies, %d corpses, %d survivors, memory %d MB"%[G.sim.day(),d,mx,G.zeds.corpses.size(),G.npcs.L.size(),OS.get_static_memory_usage()/1048576]); check("still running",not p.dead); check("saves after a long run",G.save_game("soak")); await app.load_game("soak"); check("and loads",app.game.player!=null); DirAccess.remove_absolute("user://saves/soak.fcs"); DirAccess.remove_absolute("user://saves/soak.fcs.meta")
func t_cycle()->void: # start, leave and reload the world over and over
	for i in 7: await start({"seed":50+i,"zpop":1.5}); G.god=true; await secs(2); app.ui.spawn_z(40); await frames(15); check("cycle %d"%i,G.save_game("cyc%s"%arg("id","0"))); await app.load_game("cyc%s"%arg("id","0")); await frames(10); app.to_menu(); await frames(3)
	for e in [".fcs",".fcs.meta"]: DirAccess.remove_absolute("user://saves/cyc%s%s"%[arg("id","0"),e])
func t_presets()->void:
	var i:=0
	for r in DB.table("presets"):
		var c:={}
		for kv in r[3].split(";",false): c[kv.get_slice("=",0)]=float(kv.get_slice("=",1))
		for k in ["season","infect","permadeath","kit","start","npcs"]: if c.has(k): c[k]=int(c[k])
		c.seed=100+i; if not c.has("start"): c.start=i%5
		i+=1; await start(c,r[0],{"fem":i%2==0,"head":"casual","occ":["doctor","police","ranger","burglar","chef","electrician","firefighter"][i%7],"traits":["smoker","keen"]}); await secs(6); await hours(2); var p:=G.player; await frames(20)
		check(r[1],not p.dead and G.nav.near_free(int(p.x),int(p.z),p.l,1)>=0,"start %d, %d zombies near, %d in county, %.0f C, grid %s"%[c.start,G.zeds.L.size(),G.zeds.total(),G.sim.temp,G.sim.grid_on()]); await shot("preset%d"%i)
## Picture stability: the character must glide, not tremble, and a still scene must stay still.
func _jit(a:PackedVector2Array)->float: # mean frame-to-frame change of velocity, in screen pixels
	var s:=0.0
	for i in range(2,a.size()): s+=(a[i]-2.0*a[i-1]+a[i-2]).length()
	return s/maxi(1,a.size()-2)
func _grab()->Image: await RenderingServer.frame_post_draw; var i:=get_viewport().get_texture().get_image(); i.convert(Image.FORMAT_RGB8); return i
func _diff(a:Image,b:Image,r:Rect2i)->float: # share of screen pixels that visibly changed
	var n:=0; var c:=0
	for y in range(r.position.y,r.end.y,3): for x in range(r.position.x,r.end.x,3): var p:=a.get_pixel(x,y); var q:=b.get_pixel(x,y); n+=1; if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>.12: c+=1
	return 100.0*c/n
func t_steady()->void:
	await start({"zpop":0.0,"npcs":0,"weather":0.0}); clear_z(); G.god=true; var p:=G.player; Engine.max_fps=60; place(120,137.5); await frames(90)
	var full:=Rect2i(0,0,1600,900); var still:=0.0; var a:=await _grab(); await shot("still")
	for q in 6: await frames(3); var b:=await _grab(); still=maxf(still,_diff(a,b,full)); a=b
	check("a still scene stays still",still<.6,"%.2f%% of the picture changes"%still)
	for e in [["walk",KEY_D,false],["run",KEY_D,true],["diagonal",KEY_S,false]]:
		place(120,137.5); await frames(60)
		if e[2]: key(KEY_SHIFT)
		key(e[1]); await frames(30); var S:=PackedVector2Array(); var W:=PackedVector2Array(); var anchor:=Vector3(p.x,0,p.z)
		for q in 60: await RenderingServer.frame_post_draw; S.append(G.stage.cam.unproject_position(p.hum.position)*G.stage.zoom); W.append(G.stage.to_screen(anchor))
		key(e[1],false); key(KEY_SHIFT,false); var ja:=_jit(S); var jw:=_jit(W); check("%s: character glides"%e[0],ja<.4,"%.2f px"%ja); check("%s: ground glides"%e[0],jw<.4,"%.2f px"%jw)
	Engine.max_fps=0
func t_cue()->void: # prompts name the key and the action for whatever is in reach; running is clearly faster
	await start({"zpop":0.0,"npcs":0}); clear_z(); G.god=true; TranslationServer.set_locale("zh"); var p:=G.player; var ui=app.ui
	var fr:=obj("fridge"); var fc:=G.nav.near_free(fr.x,fr.y,fr.l,2); var v:=Grid.cell_of(fc); place(v.x+.5,v.y+.5); p.yaw=atan2(fr.x+.5-p.x,fr.y+.5-p.z); await frames(60)
	check("prompt near furniture",ui.cuep.visible and ui.cuet.text!="",ui.cuet.text); check("prompt shows the bound key",ui.cuek.text==Keys.name_of("interact"),ui.cuek.text); await shot("cue"); var c=G.cars.L[0]
	for q in G.cars.L: if q.half().z<3: c=q; break
	c.locked=false; place(c.x+cos(c.yaw)*1.6,c.z-sin(c.yaw)*1.6); p.yaw=atan2(c.x-p.x,c.z-p.z); await frames(60); check("prompt near a car",ui.cuep.visible,ui.cuet.text); await shot("cue_car")
	var D:={}
	for e in ["walk","run","sprint"]:
		place(100,143.5); p.body.stamina=100; var x0:=Vector2(p.x,p.z); var k:=CTL.duplicate(); k.move=Vector2(1,0); p.vx=0.; p.vz=0.; k.run=e!="walk"; k.sprint=e=="sprint"
		for q in 90: G._step(1.0/30,k)
		D[e]=Vector2(p.x,p.z).distance_to(x0)/3.0
	check("running and sprinting are clearly faster",D.run>D.walk*1.15 and D.sprint>D.run*1.12 and D.sprint<6.1,"%.1f / %.1f / %.1f m/s"%[D.walk,D.run,D.sprint])

## Reproduces pitfalls in narrow rooms on an isolated quiet stretch of road.
func t_barriers()->void:
	await start({"zpop":0.0,"npcs":0,"weather":0.0})
	clear_z()
	var g:=G.g; var p:=G.player; var ui:UI=app.ui
	var x:=115; var y:=143; var k:=Grid.ek(x,y,0,1)
	place(x-.31,y+.5); p.yaw=PI*.5
	var o:=g.add_obj("crate",x,y,0,0); o.st.own=true
	var box:=G.box_of(o); var test_item:=Item.make("wire",10); box.add(test_item)
	g.set_edge(k,Grid.WALL)
	check("wall blocks sight at arm's length",not G.can_see(x+.31,y+.5,0,12.0))
	check("wall filters inventory and recipes",not ui.boxes_near().any(func(b): return b[0]==box) and box not in G.craft_boxes())
	g.set_edge(k,Grid.WINDOW); var r:=g.rec(k)
	check("glass transmits sight, not touch",G.can_see(x+.31,y+.5,0,12.0) and not p.can_touch(o))
	check("window blocks nearby list and crafting",not ui.boxes_near().any(func(b): return b[0]==box) and box not in G.craft_boxes())
	r.curtain=2; g.refresh_edge(k)
	check("drawn curtain blocks vision",not G.can_see(x+.31,y+.5,0,12.0))
	r.lock=true; r.curtain=0; g.refresh_edge(k)
	g.remove_obj(o); G.climb(k)
	check("locked window blocks climb",not p.busy() and not r.open)
	r.lock=false; r.plank=1; g.refresh_edge(k); G.climb(k)
	check("plank blocks climb",not p.busy() and not r.open)
	r.plank=0; g.refresh_edge(k); G.climb(k); await secs(2)
	check("clear window permits a climb",p.x>x and r.open)
	var high:=Grid.ek(x,y,1,1); g.set_edge(high,Grid.WINDOW)
	place(x-.31,y+.5,1); p.yaw=PI*.5
	var action:Dictionary=ui.best_act()
	check("upper window does not offer a fall",not G.clear_landing(high) and not action.is_empty() and action.t.begins_with(tr("Inspect")),action.get("t",""))
	g.set_edge(high,Grid.NONE)
	place(x-.31,y+.5); p.yaw=PI*.5
	g.set_edge(k,Grid.DOOR,{"open":true,"broken":false,"lock":false,"plank":0,"hp":150,"max":150,"curtain":0})
	var a:=G.zeds.spawn(x+.31,y+.5,0); a.st=Zeds.ATTACK; a.tgt=p; a.pt=9; a.cd=0.0
	check("open door: enemy can be reached",p._targets(1.4,.2).size()==1)
	G.toggle_door(k)
	check("shut door: no melee or sight",p._targets(1.4,.2).is_empty() and not G.can_see(a.x,a.z,0,10))
	var before:=p.body.hp
	G._step(.04,CTL)
	check("closing door cancels bite at impact",a.st!=Zeds.ATTACK and p.body.hp==before and p.body.bleeding()==0)
	clear_z(); g.put(o); G.toggle_door(k)
	check("open door permits nearby looting",ui.boxes_near().any(func(b): return b[0]==box))
	ui.move_item(test_item,box,p.inv); G.toggle_door(k); await secs(.5)
	check("queued transfer retests a closed door",test_item in box.items and test_item not in p.inv.items)
	g.remove_obj(o)
	for d in 4: g.set_edge(Grid.edge_key(x,y,0,d),Grid.WALL)
	G.nav.flush()
	var fired:=[false]
	p.goto_do(x+.5,y+.5,0,.6,func(): fired[0]=true)
	await secs(.3)
	check("sealed destination does not execute remotely",p.auto==null and not fired[0])
	check("a blocked corner is symmetric",not g.los(x-.5,y-.5,x+.5,y+.5,0) and not g.los(x+.5,y+.5,x-.5,y-.5,0))
	var b:Dictionary=g.blds[G.safe_bld]
	check("opening position has a real door",b.has("door"))
	var s:=G.stage
	for tilt in 3:
		s.tilt=tilt
		for dir in 4:
			s.want_yaw=PI*.25+PI*.5*dir
			for j in 26: s.follow(Vector3(p.x,p.y,p.z),.032)
			var dest:=Vector3(p.x+1.8,p.y,p.z-2.6)
			check("camera %d / %d round trip"%[tilt,dir],s.ground_at(s.to_screen(dest),p.y).distance_to(dest)<.005)
	for d in 4: g.set_edge(Grid.edge_key(x,y,0,d),Grid.NONE)
	G.nav.flush()
	G.god=true; place(110,143.5); p.vx=0; p.vz=0; p.body.stamina=66
	var ctl:=CTL.duplicate(); ctl.move=Vector2(1,0)
	for q in 120: G._step(1.0/60,ctl)
	check("brisk walk recovers stamina",p.body.stamina>66 and p.x>117.0,"%.2f m, %.1f stamina"%[p.x-110,p.body.stamina])
	var walk:=p.body.stamina
	ctl.run=true
	for q in 60: G._step(1.0/60,ctl)
	check("running costs stamina",p.body.stamina<walk)
	var stop:=p.x
	for q in 30: G._step(1.0/60,CTL)
	check("release stops in a quarter metre",p.x-stop<.25,"%.3f m"%(p.x-stop))

func t_reload()->void:
	await app.load_game("save1")
	if app.game==null: check("0.3.0 save opens",false); return
	G=app.game
	var p:=G.player
	check("0.3.0 save opens",G.g.blds.size()>40 and p.alive())
	await frames(25)
	var pos:=Vector3(p.x,p.y,p.z)
	var items:=p.load_weight()
	G.paused=true
	check("roundtrip saves",G.save_game("testcopy"))
	await app.load_game("testcopy"); G=app.game; G.paused=true
	check("roundtrip retains position and pack",pos.distance_to(Vector3(G.player.x,G.player.y,G.player.z))<.3 and absf(items-G.player.load_weight())<.01)

func t_gallery()->void:
	app.to_menu()
	await frames(12); await shot("title")
	app.menu.presets(); await frames(6); await shot("modes")
	app.menu._pick(DB.table("presets")[0]); await frames(5); await shot("sandbox")
	app.menu.character(); await frames(12); await shot("create")
	app.menu.settings(); await frames(6); await shot("options")
	await start({"zpop":0.85,"npcs":4,"weather":0.0}); G.god=true
	var p:=G.player; var ui:UI=app.ui
	await frames(45); await shot("start")
	ui.open("inv"); await frames(6); await shot("loot")
	ui.shut(ui.wins.inv); await frames(5)
	ui.open("map"); await frames(8); await shot("map")
	ui.shut(ui.wins.map)
	var b:Dictionary=G.g.blds[G.safe_bld]
	print("start: ",G.safe_bld," ",b.plan," ",Vector2(p.x,p.z)," door ",b.door, " rows ",G.stage.pixel_rows)
	for q in 4:
		G.stage.yaw=PI*.25+q*PI*.5; G.stage.want_yaw=G.stage.yaw
		await frames(20); await shot("room%d"%q)
	G.stage.yaw=PI*.25; G.stage.want_yaw=G.stage.yaw
	place(b.x+b.w*.5,b.y-1.1); await frames(70); await shot("occluded")
	place(112.5,143.5); G.time=200; await frames(65); await shot("road")
	place(172,190); G.time=550; await frames(70); await shot("evening")
	G.time=855; ui._torch(); await frames(40); await shot("dusk")
	check("rendered open world",G.view.chunks.size()>50)

func t_trails()->void:
	await start({"zpop":0.0,"npcs":0,"weather":0.0})
	G.god=true; clear_z()
	var p:=G.player; var T:=G.trails
	check("twelve real leads",T.cases.size()==12,T.cases.size())
	check("initial leads and career",p.known.trails.has("porch") and p.known.trails.has("roof") and p.known.trails.size()>=3,p.known.trails)
	check("four stations can be tracked",T.stations.size()==4,T.stations.keys())
	var src:=Grid.ci(int(p.x),int(p.z)); var routes:=0
	var capacities:=0; var locked:=0; var places:=[]; var alarm:WObj; var second:WObj
	for key in T.cases:
		var o:WObj=T.cases[key]
		var dest:=Grid.ci(o.x,o.y,o.l)
		if G.nav.star.has_point(dest) and not G.nav.star.get_id_path(src,dest).is_empty(): routes+=1
		if o.cont.weight()<=o.cont.cap+.01 and o.cont.items.size()>=2: capacities+=1
		if o.st.locked and o.cont.items.size()>0: locked+=1
		if o.st.risk=="bell":
			if alarm==null: alarm=o
			else: second=o
		places.append([key,o.x,o.y,o.l,o.st.risk,T.location(o)])
	print("sites ",places)
	check("all cases reachable",routes==12,routes)
	check("all twelve contain supplies and fit",capacities==12 and locked==12,capacities)
	check("panel parts really present",T.cases.wire.cont.count("transformer")==2 and T.cases.wire.cont.count("fusebox")==3)
	check("two alarm choices",alarm!=null and second!=null)
	var start_count:int=p.known.trails.size(); var o:WObj=T.cases.porch
	place(o.x+.5,o.y+.5,o.l); await frames(6)
	check("sealed cache not in inventory",o.cont not in G.craft_boxes() and not app.ui.boxes_near().any(func(q): return q[0]==o.cont))
	await shot("lead")
	app.ui.interact()
	check("E starts a search",p.busy())
	await secs(1.3); await frames(5)
	check("case opens and is tracked in the journal",not o.st.locked and app.ui.wins.has("loot") and app.ui.loot_box==o.cont and p.known.trails.size()>start_count and p.stats.finds==1)
	await shot("find")
	var screw:Item
	for it in o.cont.items:
		if it.id=="screwdriver": screw=it; break
	if screw: app.ui.swap(screw,o.cont); await secs(.8)
	check("loot to player",p.tool("screwdriver")!=null)
	if app.ui.wins.has("inv"): app.ui.shut(app.ui.wins.inv)
	place(alarm.x+.5,alarm.y+.5,alarm.l); T.begin(alarm,true); await secs(2.8)
	check("screwdriver disarms bell",not alarm.st.locked and G.sim.alarms.is_empty())
	place(second.x+.5,second.y+.5,second.l); T.begin(second,false); await secs(2.1)
	check("forcing case sets off alarm",not second.st.locked and G.sim.alarms.size()==1 and G.sound_heat[G.zeds.region(second.x,second.y)]>1)
	var old_pin:=T.current()
	var old_len:int=o.cont.items.size()
	check("save annotations",G.save_game("trailcheck"))
	await app.load_game("trailcheck"); G=app.game; T=G.trails
	check("opened cases, supplies, alarm & pin survive reload",not T.cases.porch.st.locked and T.cases.porch.cont.items.size()==old_len and T.current()==old_pin and G.player.stats.finds==3 and not G.sim.alarms.is_empty())
	app.ui.open("map"); await frames(6); await shot("journal")

func t_materials()->void:
	await start({"zpop":0.0,"npcs":0,"weather":0.0})
	G.god=true; G.paused=true
	var p:=G.player; var st:=G.stage
	st.size_m=9; st.want=9
	await frames(55); await shot("initial")
	st.cam.get_child(0).visible=false; await frames(5); await shot("no_edges")
	st.sun.shadow_enabled=false
	st.env.ssao_enabled=false; await frames(6); await shot("no_shadows")
	var mat:=Lib.mat("world"); var shader:=mat.shader; var simple:=Shader.new()
	simple.code=shader.code.replace('#include "common.gdshaderinc"','#include "res://shaders/common.gdshaderinc"').replace("ALBEDO=enc(ALBEDO);","ALBEDO=enc(vec3(.22,.18,.15));")
	mat.shader=simple; await frames(8); await shot("flat"); mat.shader=shader
	check("material gallery",G.view.pending()==0)

func t_slotguard()->void:
	await start({"zpop":0.0,"npcs":0,"weather":0.0})
	var first:=G.world_id
	check("first save",G.save_game("save1") and G.save_game("save2") and G.save_game("save3"))
	check("first autosave",G.save_game("autosave"))
	await start({"permadeath":1,"npcs":0})
	check("full slots selected fourth",G.slot=="save4" and G.world_id!=first,G.slot)
	check("second save",G.save_game(G.slot) and G.save_game("autosave"))
	var second:=G.world_id
	await app.load_game("auto_"+second); G=app.game
	check("auto restores parent slot",G.slot=="save4" and G.world_id==second)
	G.die(); await frames(4)
	check("unrelated worlds protected",FileAccess.file_exists(Game.save_path("auto_"+first)) and FileAccess.file_exists(Game.save_path("save1")) and not FileAccess.file_exists(Game.save_path("save4")) and not FileAccess.file_exists(Game.save_path("auto_"+second)))
	await app.load_game("auto_"+first); G=app.game
	check("first world intact",G.world_id==first and G.save_game(G.slot))
	var p:=G.player; p.body.hunger=90
	var item:=p.find(func(i): return i.id=="beans")
	G.inter._eat(item); G.inter._eat(item); await secs(7.0)
	check("one meal cannot be eaten twice",p.stats.meals==1,p.stats.meals)
	var book:=Item.make("bk_carp1"); p.inv.add(book); p.hot[0]=book.id; app.ui.use_hot(0)
	check("unavailable book is not dropped",p.owns(book) and not p.busy())
	var water:=p.find(func(i): return i.id=="waterbottle")
	water.water=0.0; p.hot[1]=water.id; app.ui.use_hot(1)
	check("empty bottle is not dropped",p.owns(water) and not p.busy())

func t_recon()->void:
	await start({"grace":0,"zpop":0.0,"npcs":0,"weather":0.0})
	var g:=G.g; var p:=G.player; var ui:UI=app.ui; G.god=true; clear_z()
	var wkey:=-1
	var player_tile:=-1
	for k in g.edges:
		if g.kind(k)!=Grid.WINDOW or g.opaque(k): continue
		var aa:int=k>>1; var bb:int=aa-(1 if k&1 else Grid.W)
		if aa>=Grid.N or g.room[aa]==0 or g.room[bb]!=0 or not G.nav.star.has_point(bb) or g.bld[bb]!=0: continue
		if g.bld[aa]!=G.safe_bld: continue
		wkey=k; player_tile=bb; break
	check("an unobstructed window",wkey>=0)
	if wkey>=0:
		var c:=Grid.cell_of(player_tile)
		place(c.x+.5,c.y+.5); p.yaw=PI*.5 if wkey&1 else 0.0
		await frames(42)
		check("outside roof is intact",G.inspection<0 and G.view.in_bld==-1)
		key(KEY_V); await frames(10)
		check("V opens only a real aperture",G.inspection==wkey>>1 and G.view.in_bld==G.safe_bld and G.in_bld==-1 and not G.indoors and G.view.show_rooms.size()==1)
		await shot("peek")
		var r:=g.rec(wkey); r.curtain=2; g.refresh_edge(wkey); await frames(6)
		check("drawing curtain closes the inspection",G.inspection<0 and G.view.in_bld==-1)
		r.curtain=0; g.refresh_edge(wkey); key(KEY_V,false)
	place(114.5,143.5); p.yaw=PI*.5
	await frames(55)
	var wall:=Grid.ek(116,143,0,1); g.set_edge(wall,Grid.WALL)
	var n:=p.count("pebble"); p.distract(Vector3(124.5,0,143.5))
	check("cannot throw through a wall",p.count("pebble")==n and p.projectiles.is_empty())
	g.set_edge(wall,Grid.NONE); var a:=G.zeds.spawn(131.5,143.5,0); a.st=Zeds.IDLE; a.t=40.0
	p.distract(Vector3(124.5,0,143.5))
	check("throw consumes a pebble",p.count("pebble")==n-1 and p.projectiles.size()==1)
	await secs(.25); check("sound waits for impact",a.st==Zeds.IDLE)
	await secs(1.4); check("real zombie follows the landing",a.st==Zeds.INVESTIGATE and a.tx>120.0 and a.tx<127.0 and a.x<131.25,"state=%s x=%.2f heading=%.2f"%[Zeds.NAMES[a.st],a.x,a.tx])
	check("no projectile left",p.projectiles.is_empty())
	clear_z()
	var enemy:=G.zeds.spawn(115.8,143.5,0); enemy.st=Zeds.IDLE; enemy.t=80.0; enemy.fade=0.0
	p.yaw=PI*.5; await frames(16); var torso:=G.stage.to_screen(Vector3(enemy.x,1.34,enemy.z))
	var pos:Vector3=ui.targeting.solve(torso)
	check("aim maps a torso back to its feet",Vector2(enemy.x-pos.x,enemy.z-pos.z).length()<.01)
	await mouse(torso,MOUSE_BUTTON_RIGHT,true); await get_tree().create_timer(.35).timeout
	check("holding RMB aims",ui.aiming and p.aim)
	await shot("aim")
	await mouse(torso,MOUSE_BUTTON_RIGHT,false)
	await frames(4); check("release cancels aiming",not ui.aiming)
	ui.open("map"); await frames(8)
	var chart=ui.chart
	chart._switch(1); await frames(4); chart._choose("@power"); await frames(4)
	check("recovery pin",G.trails.current()=="@power" and chart.rows.size()==4)
	await shot("services")
	var canvas:Control=chart.canvas
	var test_spot:=canvas.get_global_rect().get_center()+Vector2(44,30)
	chart.note.text="Water"; await click(test_spot); await frames(5)
	check("click saves a private mark",p.known.notes.any(func(m): return m[2]=="Water") and G.trails.current()=="waypoint")
	await click(test_spot,2); await frames(5)
	check("right click removes a private mark",p.known.notes.is_empty())

func t_walkout()->void:
	await _walkout(int(arg("seed","7")))
func t_onboarding()->void:
	for key in [1,7,42,101,192,301,610,819,932,1221,2718,4021,4921,7300,8265,9281,10546,27111,48215,76153]:
		await _walkout(key)
func t_live_routes()->void:
	for key in [7,42,101,610,1221,819,10546,76153]:
		await _walkout(key,true)

func _walkout(seed_:int,alive:=false)->void:
	# No teleport, god mode, manual door unlocks or inventory injection. Walk from
	# a fresh house to the first available lead using only navigation and E.
	if alive: await start({"seed":seed_,"grace":0})
	else: await start({"zpop":0.0,"npcs":0,"weather":0.0,"seed":seed_})
	var p:=G.player; var g:=G.g; var t:=G.trails; var o:WObj=t.cases.porch
	var start_point:=Vector2(p.x,p.z); var dst:=Vector2(o.x+.5,o.y+.5)
	var path:=G.nav.star.get_id_path(Grid.ci(int(p.x),int(p.z),p.l),Grid.ci(o.x,o.y,o.l))
	var doors:=0; var locked:=false; var boarded:=false
	for j in range(1,path.size()):
		var a:=Grid.cell_of(path[j-1]); var b:=Grid.cell_of(path[j])
		var d:=1 if a.x<b.x else (3 if a.x>b.x else (0 if a.y<b.y else 2))
		var k:=Grid.edge_key(a.x,a.y,a.z,d)
		if g.kind(k) in [Grid.DOOR,Grid.GATE,Grid.GARAGE] and g.blocked(k):
			doors+=1; locked=locked or g.rec(k).lock; boarded=boarded or g.rec(k).plank>0
	print("route seed ",G.cfg.seed," origin ",start_point," end ",dst," length ",path.size()," doors ",doors," locked ",locked," boarded ",boarded)
	check("world has a path from home",not path.is_empty())
	check("first route requires no lockpicking",not locked and not boarded)
	if locked or boarded: return
	var arrived:=[false]
	p.goto_do(dst.x,dst.y,0,1.5,func(): arrived[0]=true)
	var opened:=0; var known:int=p.known.trails.size(); var peak:=0
	for q in 1800:
		if p.auto==null: break
		var route:PackedVector3Array=p.auto.p
		var idx:=int(p.auto.i)
		if idx<route.size():
			var step:=route[idx]
			var a:=Vector2i(int(p.x),int(p.z)); var b:=Vector2i(int(step.x),int(step.z))
			if absi(a.x-b.x)+absi(a.y-b.y)==1:
				var d:=1 if a.x<b.x else (3 if a.x>b.x else (0 if a.y<b.y else 2))
				var k:=Grid.edge_key(a.x,a.y,p.l,d)
				if g.kind(k) in [Grid.DOOR,Grid.GATE,Grid.GARAGE] and g.blocked(k):
					p.yaw=d*PI*.5; app.ui.interact()
					if not g.blocked(k): opened+=1
		G._step(1./30.,CTL)
		peak=maxi(peak,G.zeds.pursuers)
		if q%12==0: await frames(1)
	if alive:
		print("LIVE n=",G.zeds.L.size()," peak chase=",peak," hp=",p.body.hp," mood=",p.body.panic," alive=",p.alive())
	check("walks all the way and opens the right doors",arrived[0] and p.can_touch(o),"end=%s walked=%.2f doors=%d"%[Vector2(p.x,p.z),p.stats.dist,opened])
	if not p.can_touch(o): return
	await frames(20); await tap(KEY_E); await secs(1.35); await frames(5)
	check("E unlocks actual first case",app.ui.wins.has("loot") and not o.st.locked and app.ui.loot_box==o.cont)
	check("discovered another lead",p.known.trails.size()>known and t.current()!="porch")

func t_profile()->void:
	var outside:=not OS.get_user_data_dir().replace("\\","/").ends_with("/FallowCounty")
	check("test profile separated from personal saves",outside)
	check("current build",ProjectSettings.get_setting("application/config/version")=="0.5.8")
	check("release content",DB.table("trails").size()==12 and DB.items.has("pebble") and DB.objects.has("fc_med"))

func t_bootcheck()->void:
	var mode:=arg("pathway","quick")
	print("boot mode ",mode)
	if mode!="bare":
		app.to_menu(); await frames(40)
		if mode=="title":
			check("title opened",app.menu!=null)
			return
		if mode in ["char","panels"]:
			app.menu.presets(); await frames(12)
			app.menu._pick(DB.table("presets")[0]); await frames(10)
			app.menu.character(); await frames(24)
			if mode=="char": check("character opened",app.menu!=null); return
			app.menu.settings(); await frames(10)
	if mode=="quick": app.menu._quick()
	else: await start({"npcs":1})
	for q in 500:
		if app.game and app.game.player and app.game.view.pending()==0: break
		await frames(1)
	G=app.game
	await frames(65); check("game live",G.player.alive())
	if mode=="back":
		app.to_menu(); await frames(50); check("back at title",app.menu!=null)

func t_midgame()->void:
	await start({"zpop":0.0,"npcs":0,"weather":0.0,"power":0,"water":0})
	var p:=G.player; var g:=G.g; var T:=G.trails; var ui:UI=app.ui
	clear_z(); G.god=true
	var o:WObj=T.cases.porch
	var key:Item=null
	for it in o.cont.items:
		if it.id=="ignitionkey": key=it
	check("a specific car key was packed",key!=null and T.keyed_car!=null)
	if key==null: return
	place(o.x+.5,o.y+.5,o.l); T.begin(o,true); await secs(1.3); await frames(5)
	ui.swap(key,o.cont); await secs(.5); await frames(6)
	var car:Cars.Car=T.keyed_car
	check("taking the key marks the parking spot",G.cars.has_key(car) and T.current()=="vehicle" and T.target("vehicle").distance_to(Vector2(car.x,car.z))<.1)
	check("key fits only the matching car",not G.cars.L.any(func(c): return c!=car and G.cars.has_key(c)))
	for k in ui.wins.keys():
		if ui.wins.has(k): ui.shut(ui.wins[k])
	var outside:=G.cars.door_spot(car)
	check("a real door approach",outside.is_finite() and G.g.reach(car.x,car.z,outside.x,outside.y,0), "dist=%.8f radius=%.8f"%[Vector2(car.x-outside.x,car.z-outside.y).length(),car.half().z+1.0])
	if not outside.is_finite(): return
	place(outside.x,outside.y); p.yaw=atan2(car.x-p.x,car.z-p.z)
	await frames(34)
	var entry:Array=G.inter.car(car)
	check("matching key offers safe entry",entry[0].t.contains(tr("Unlock and enter %s")%tr(car.d().name)),entry[0].t)
	entry[0].f.call(); await secs(1.6)
	check("unlocks without breaking glass",not car.locked and p.car==car and not car.alarm,[car.locked,car.alarm,Vector2(p.x,p.z),Vector2(car.x,car.z)])
	if p.car==car:
		G.cars.toggle(car); await frames(30); await shot("drive")
		var controls:=CTL.duplicate(); controls.thr=1.0
		var initial:=Vector2(car.x,car.z)
		for q in 35: G._step(1./30.,controls)
		var distance:=initial.distance_to(Vector2(car.x,car.z))
		check("the marked car starts and drives",car.eng and distance>.7,"%.2f metres"%distance)
		car.v=0.0; G.cars.toggle(car); G.cars.leave(car)
	var built:=0
	for route in ["wire","water","radio","fuel"]:
		var k:String=T.SERVICE[route]; var site:WObj=T.cases[route]; var unit:WObj=T.stations[k]
		place(site.x+.5,site.y+.5,site.l)
		T.unseal(site,true); T.receive(site)
		var project:Array=WorldSim.PROJECT[k]
		for it in site.cont.items.duplicate():
			if project[1].has(it.id): p.inv.add(site.cont.take(it))
		var approach:=G.nav.beside(unit,Vector2(unit.x,unit.y))
		check(k+" · action approach",approach.is_finite())
		if not approach.is_finite(): continue
		place(approach.x,approach.y,unit.l); p.lv[project[2]]=project[3]
		var options:=G.inter.obj(unit); var deliver=false
		for a in options:
			if a.on and a.t==tr("Install parts"): a.f.call(); deliver=true; break
		await secs(12)
		check(k+" · supplies meet local requirements",deliver and G.sim.restore_ready(k),G.sim.progress.get(k,{}))
		for a in G.inter.obj(unit):
			if a.on and a.t==tr("Bring back online"): a.f.call(); break
		await secs(23)
		check(k+" · restarted through object actions",G.sim.restored.has(k))
		if G.sim.restored.has(k): built+=1
	check("electricity, water and fuel available",built==4 and G.sim.grid_on() and G.sim.water_on() and G.sim.all("pump").any(func(s): return s.st.get("gas",0)>0))
	check("recovery save",G.save_game("services"))
	await app.load_game("services"); G=app.game
	check("restored utilities and car identity persist",G.sim.restored.size()==4 and G.trails.keyed_car!=null and G.cars.has_key(G.trails.keyed_car))

func t_pressure()->void:
	await start({"grace":0,"zpop":0.0,"npcs":0,"weather":0.0,"rush":100})
	clear_z(); var p:=G.player; var g:=G.g; place(114.5,143.5)
	await frames(14)
	var a:=G.zeds.spawn(123.5,143.5,0)
	a.st=Zeds.PURSUE; a.tgt=p; a.see=true; a.pt=1.0; a.yaw=-PI*.5; a.aware=1.2
	await secs(.25)
	check("warning before burst",a.runner and a.windup>0 and a.x>123.4)
	await secs(.9)
	check("runner accelerates",a.sprint_left>0 and a.x<122.0,a.x)
	var before:=a.x
	var wall:=Grid.ek(floori(a.x)-1,143,0,1)
	g.set_edge(wall,Grid.WALL); await secs(.7)
	check("line of sight or obstruction interrupts burst",a.sprint_left<=0. and before-a.x<2.3,before-a.x)
	g.set_edge(wall,Grid.NONE); clear_z(); p.crouch=true
	var slow:=G.zeds.spawn(119.5,143.5,0); slow.st=Zeds.IDLE; slow.t=90.0; slow.yaw=PI*.5
	var c:=CTL.duplicate(); c.move=Vector2(1,0)
	for q in 30: G._step(1./30.,c)
	check("quiet approach does not start a chase",slow.st==Zeds.IDLE)
	c.sprint=true
	for q in 15: G._step(1./30.,c)
	check("sprint alerts a nearby listener",not p.crouch and slow.st!=Zeds.IDLE,Zeds.NAMES[slow.st])
	clear_z(); G.cfg.rush=0.
	check("sandbox can disable bursts",not G.zeds.spawn(142,143.5,0).runner)

func t_garage()->void:
	await start({"npcs":0,"zpop":0.0,"weather":0.0})
	var vehicle=null; var station:Dictionary
	for c in G.cars.L:
		if c.type=="firetruck": vehicle=c; break
	for b in G.g.blds.slice(1):
		if b.plan=="fire": station=b; break
	check("fire bay and engine exist",vehicle!=null and station.has("garage"))
	if not vehicle or not station.has("garage"): return
	var gate:=Grid.edge_key(station.garage.x,station.garage.y,0,0)
	check("cannot drive through a closed bay",not G.cars.can_pull_out(vehicle) and G.g.blocked(gate))
	place(station.garage.x+.5,station.garage.y+1.5)
	var p:=G.player; p.yaw=PI
	await frames(12); app.ui.interact(); await frames(8)
	var all_open:=true
	for k in [gate-2,gate,gate+2]:
		if G.g.kind(k)!=Grid.GARAGE or G.g.blocked(k): all_open=false
	check("E raises all three panels",all_open)
	print("door ",station.garage," truck ",Vector2(vehicle.x,vehicle.z)," size ",vehicle.half())
	check("open truck exit",G.cars.can_pull_out(vehicle))
	vehicle.locked=false; vehicle.key=true; vehicle.fuel=10; vehicle.batt=.9
	for name in vehicle.parts: vehicle.parts[name]=.95
	p.car=vehicle; G.cars.toggle(vehicle)
	var ctl:=CTL.duplicate(); ctl.thr=1.0; var at:=Vector2(vehicle.x,vehicle.z)
	for q in 65: G._step(1./30.,ctl)
	var dist:=Vector2(vehicle.x,vehicle.z).distance_to(at)
	check("whole vehicle clears bay",dist>5.5,dist)
	vehicle.v=0.; G.cars.leave(vehicle); check("driver exits on walkable terrain",p.car==null and G.g.solid[Grid.ci(int(p.x),int(p.z))]==0)

func t_remodel()->void:
	await start({"npcs":0,"zpop":0.0})
	var p:=G.player; var g:=G.g
	G.god=true
	var x:=int(p.x); var y:=int(p.z); var k:=Grid.edge_key(x,y,p.l,0)
	var failures:=0; var seen:=0
	# Rebuild and update the backing cell before the worker is done.
	for q in 80:
		var a:=Grid.ci(x+(q%5)-2,y,1)
		g.fl[a]=10 if q%2 else 9; g.touch(a)
		g.set_edge(k,Grid.WINDOW if q%3==0 else Grid.DOOR); g.rec(k).open=q%2==1; g.refresh_edge(k)
		G.view.update(Vector3(p.x,p.y,p.z),G.in_bld,0)
		var snapshot=G.view.snapshot
		var previous:int=snapshot.fl[a] if snapshot else -1
		# A rebuild coalesced with an earlier in-flight job has no current
		# snapshot yet. The live write must still happen on every iteration.
		g.fl[a]=12; g.touch(a)
		if snapshot:
			seen+=1
			if snapshot.fl[a]!=previous: failures+=1
		await frames(1)
	var limit:=Time.get_ticks_msec()+7000
	while Time.get_ticks_msec()<limit and (G.view.pending()>0 or not g.dirty.is_empty()): await frames(1)
	check("concurrent writes isolated",seen>0 and failures==0,seen)
	var final_cell:=Grid.ci(x+2,y,1)
	var final_value:int=G.view.snapshot.fl[final_cell] if G.view.snapshot else -1
	check("last live write committed",g.fl[final_cell]==12,g.fl[final_cell])
	check("latest geometry delivered",G.view.pending()==0 and g.dirty.is_empty() and final_value==12, [final_value,G.view.pending(),g.dirty.size()])
	await frames(5)

func t_contacts()->void:
	await start({"npcs":0,"zpop":0.0})
	var p:=G.player; var g:=G.g; var n:=G.npcs.spawn(p.x,p.z,false)
	n.trust=2.; n.wait=20.; n.occ="farmer"
	var start_count:int=p.known.trails.size()
	var num:=p.count("beans")
	G.inter._learn(n)
	check("trade costs a real ration",p.count("beans")==num-1 and n.trust==10.)
	check("farmer points to seeds",p.known.trails.size()==start_count+1 and G.trails.current()=="garden")
	G.inter._learn(n); check("one exchange per survivor",p.known.trails.size()==start_count+1)
	check("conversation save",G.save_game("contact"))
	await app.load_game("contact"); G=app.game
	check("contact remembered after load",G.npcs.L[0].quest.get("traded_tip",false) and G.trails.current()=="garden")

func t_roadside()->void:
	await start({"npcs":0,"zpop":0.0})
	var g:=G.g; var p:=G.player; var ui:UI=app.ui; var T:=G.trails
	var safe:=0; var cell:=-1; var letters:=0
	for k in T.roadside:
		var c:=Grid.cell_of(k)
		if g.bld[k]==0 and G.nav.star.has_point(k): safe+=1
		if G.ground[k].items.any(func(i): return i.has("note") and i.text.begins_with("road:")): letters+=1
		if T.roadside[k]==1: cell=k
	check("eight stories, accessible from the road",safe==8 and letters==8,[safe,letters])
	if cell<0: return
	var spot:=Grid.cell_of(cell)
	place(spot.x+.5,spot.y+.5,0); var letter:Item=G.ground[cell].items[0]
	await frames(55); await shot("roadside")
	ui.note(letter); await frames(9)
	check("real address from roadside note",T.current()=="wire" and T.cases.has("wire"))
	await shot("letter")
	var count:int=p.known.trails.size(); ui.note(letter)
	check("notes do not reroll",p.known.trails.size()==count)
	await frames(5)
	var shown:=await press(tr("Show on map"))
	await frames(5)
	check("a letter opens its actual map location",shown and ui.wins.has("map") and T.current()=="wire",[shown,ui.wins.keys(),T.current()])
	for k in ui.wins.keys():
		if ui.wins.has(k): ui.shut(ui.wins[k])
	G.ground[cell].take(letter); p.give(letter); G.ground_changed(cell)
	check("roadside save",G.save_game("roadside"))
	await app.load_game("roadside"); G=app.game
	check("roadside loot and annotation persist",G.trails.roadside.size()==8 and G.trails.current()=="wire" and G.player.count("note")>=1 and not G.ground[cell].items.any(func(i): return i.has("note")))

func t_vault()->void:
	await start({"grace":0,"npcs":0,"zpop":0.0})
	clear_z(); G.god=true; place(114.5,143.5)
	var g:=G.g; var k:=Grid.ek(117,143,0,1)
	for kind in [Grid.WINDOW,Grid.LOWFENCE]:
		g.set_edge(k,kind)
		if kind==Grid.WINDOW: g.rec(k).broken=true; g.refresh_edge(k)
		var a:=G.zeds.spawn(116.74,143.5,0); a.st=Zeds.INVESTIGATE; a.t=20; a.tx=120.5; a.tz=143.5
		for q in 125:
			a.path=PackedVector3Array()
			G._step(1.0/30,CTL)
			if a.x>117: break
		check("zombie climbs low obstruction %d"%kind,a.x>117 and a.st==Zeds.DOWN,[a.x,Zeds.NAMES[a.st],a.stuck])
		clear_z()

func t_calendar()->void:
	await start({"grace":3,"seed":742,"npcs":0,"world":0,"map_size":320,"respawn":0.0})
	var z:=G.zeds; var pressure:=G.outbreak; var p:=G.player
	check("three custom preparation days",G.cfg.grace==3 and pressure.safe() and z.total()==0,pressure.caption())
	G.god=true
	for h in 72:
		p.body.hp=100; p.body.hunger=6; p.body.thirst=12; p.body.fatigue=4
		G.sim.cool=0
		for minute in (59 if h==71 else 60): G.tick_minute()
		if h==30: check("quiet period save",G.save_game("before_day4"))
	var large:=G.sim.log.filter(func(e): return "event horde" in e[1] or "event heli" in e[1] or "outage" in e[1])
	check("last minute before outbreak still clear",G.time==4319 and z.total()==0 and G.sim.grid_on() and G.sim.water_on() and large.is_empty(),[G.time,z.total(),large])
	G.tick_minute()
	var first:=z.total()
	check("day four starts gently",not pressure.safe() and first>0 and first<38 and z.L.size()<=6 and pressure.active_runners()==0,[first,z.L.size()])
	var previous:=0.0
	var record:=[]
	for day in [3,4,6,7,9,11,14,21,26,33,93,183,368,733]:
		G.time=day*1440.; pressure.update()
		print("curve age=",day," admitted=",pressure.admitted," stage=",pressure.layer," speed=",pressure.walkers," detection=",pressure.senses," force=",pressure.damage," rush=",pressure.active_runners())
		check("new arrivals increase day %d"%[day+1],pressure.admitted>previous and pressure.layer>0,pressure.admitted)
		previous=pressure.admitted; record.append([pressure.walkers,pressure.senses,pressure.damage])
	check("late dead get faster, keener and stronger",record[0][0]<record[4][0] and record[4][0]<record[-1][0] and record[0][1]<record[-1][1] and record[0][2]<record[-1][2])
	check("still growing in second year",pressure.progress>1. and pressure.progress<=1.32,pressure.progress)
	check("late population budget bounded",pressure.admitted<=ceili(pressure.total_budget*1.35))
	var n:=pressure.admitted
	G.save_game("after_day4"); await app.load_game("after_day4"); G=app.game
	G.tick_minute(); check("reloading cannot repeat an arrival",G.outbreak.admitted==n and G.outbreak.layer==4)
	await app.load_game("before_day4"); G=app.game
	check("preparation countdown survives save",G.time>=1860 and G.time<1880 and G.outbreak.safe() and G.zeds.total()==0,G.outbreak.caption())

func _beside(o:WObj)->bool:
	var p:=G.player
	for r in [1,2,3]:
		for y in range(o.y-r,o.y+r+1):
			for x in range(o.x-r,o.x+r+1):
				if not Grid.inside(x,y) or not G.nav.star.has_point(Grid.ci(x,y,o.l)): continue
				place(x+.5,y+.5,o.l)
				if p.can_touch(o): return true
	return false
func _finish_action()->void:
	for q in 350:
		if not G.player.busy(): return
		G.player._run_action(.1)
func _walkthrough(id:String)->void:
	var formula:PackedStringArray=G.workshop.book[id]
	var p:=G.player; var before:int=p.stats.crafted
	var state:=G.recipe_state(formula)
	G.craft(formula); _finish_action()
	check("make "+id,p.stats.crafted==before+1,state)
func t_workshop()->void:
	await start({"npcs":0,"zpop":0.,"weather":0.},"classic",{"occ":"unemployed"})
	G.god=true; G.paused=true
	var p:=G.player; var wk:=G.workshop; var u:UI=app.ui
	check("weapon recipes and reverse indices",wk.book.size()>=80 and "bowstring" in wk.uses.rag and "bandages" in wk.uses.rag and "grip" in wk.uses.rag and wk.uses.kitchenknife.has("spear"),wk.book.size())
	for k in Loot.bundles:
		for option in Loot.bundles[k]:
			for part in option.split(","):
				if not DB.items.has(part.get_slice("*",0)): check("bad bundle "+k+" "+part,false)
	var linen:WObj=G.g.objs.get(p.known.get("linen",-1))
	check("cloth is in a real starter fixture",linen!=null and _beside(linen),str(linen.def) if linen else "")
	if not linen: return
	var box:=G.box_of(linen)
	wk.pin("")
	u.open_box(box,tr(linen.title()),linen)
	await frames(12); await shot("ideas")
	check("relevant ideas when no recipe pinned",not wk.suggestions(box).is_empty(),wk.suggestions(box))
	wk.pin("shortbow"); u.wins.loot.refresh()
	await frames(22); await shot("loom")
	var available:=wk.shopping("shortbow")
	check("bow pin highlights raw clothing and wood",available.has("tshirt") and available.has("rag") and available.has("branch") and not available.has("cash") and not available.has("pebble"))
	check("source pins a possible location without opening it",not wk.site("scrapmetal").is_empty())
	u._collect(box); _finish_action()
	if u.wins.has("inv"): u.shut(u.wins.inv)
	var raw:=p.find(func(i): return i.id in ["tshirt","shirt","towel","jeans","trousers","shorts","dressshirt","scrubs"])
	check("take needed materials transfers clothing",raw!=null)
	if not raw: return
	var field:=_field(); place(field.x+.5,field.y+.5)
	check("intermediate step leads to actual blade",wk.next_step("shortbow",wk.snapshot(false))=="flake")
	_walkthrough("flake")
	var rope:=Item.make("rope"); p.inv.add(rope)
	var want:=wk.shopping("shortbow")
	check("rope recipe excludes surplus cloth",not want.has("rag") and not want.has("tshirt") and wk.next_step("shortbow",wk.snapshot(false))=="stringrope",want)
	p.remove(rope); _walkthrough("rags")
	check("cloth suffices for string",p.count("rag")>=3)
	u.bench.reverse("rag"); check("uses prioritizes the next step of the pinned project",u.bench.selected=="bowstring",u.bench.selected); await frames(10); await shot("uses"); u.shut(u.wins.craft)
	_walkthrough("bowstring")
	G.inter._gather(field.x,field.y,true); _finish_action()
	check("deliberate wood gathering",p.count("branch")>=1 and p.count("twigs")>0)
	u.bench.show("shortbow"); await frames(14); await shot("craft"); u.shut(u.wins.craft)
	_walkthrough("shortbow")
	check("bow auto tracks ammunition",wk.goal()=="arrows")
	_walkthrough("arrows")
	check("crafted loadout ready",p.count("shortbow")==1 and p.count("arrow")==4 and wk.goal()=="")
	var bag:=Item.make("schoolbag"); bag.box.add(Item.make("beans")); p.inv.add(bag)
	var clean:=Item.make("waterbottle"); clean.water=1.
	var badwater:=Item.make("waterbottle"); badwater.water=1.; badwater.taint=1.
	p.inv.add(badwater); p.inv.add(clean)
	var salad:PackedStringArray=wk.book.salad
	p.inv.add(Item.make("tomato")); p.inv.add(Item.make("carrot"))
	check("no overlapping vegetable double counting",wk.plan(salad).short==1)
	p.inv.add(Item.make("carrot")); _walkthrough("salad")
	check("consumed distinct ingredients",p.count("carrot")==0 and p.count("tomato")==0)
	var pack:PackedStringArray=wk.book.pack
	check("loaded pack cannot be destroyed by upgrade",wk.plan(pack).needs[0].own==0)
	var water:PackedStringArray=wk.book.rice
	var alloc:=wk.plan(water)
	for debit in alloc.take:
		if debit[1] is Item and debit[1].cat()=="water": check("never drink tainted water for a recipe",debit[1].taint<.26)
	var floorbox:=ItemBox.new("ground",200); var planks:=Item.make("plank",7)
	floorbox.add(planks); floorbox.add(Item.make("photo"))
	var cell:=Grid.ci(field.x,field.y)
	G.ground[cell]=floorbox; wk.pin("spear")
	u.open_box(floorbox,"Crate")
	u._collect(floorbox); _finish_action()
	check("a single plank is taken and unrelated loot stays",planks.n==6 and floorbox.count("photo")==1 and p.count("plank")==1,[planks.n,p.count("plank")])
	u.shut(u.wins.inv)
	G.craft(wk.book.spear); p._run_action(.1)
	var one:=p.find(func(i): return i.id=="plank")
	if one: p.remove(one)
	place(field.x+4.5,field.y+4.5); _finish_action()
	check("leaving the shelf before finishing cancels crafting",p.count("spear")==0 and planks.n==6)
	var pick:=ItemBox.new("shelf",40.)
	var empty:=Item.make("waterbottle"); pick.add(empty); pick.add(Item.make("twigs",5))
	check("ignores dirty and empty bottles",not wk.usable(badwater) and not wk.usable(empty) and wk.usable(clean))
	var info:=wk.plan(wk.book.arrows,{"items":[[pick,Item.make("plank"),false],[pick,Item.make("twigs"),false]],"taps":[],"bench":false,"stove":false})
	check("carving prioritizes twigs",info.take[0][1].id=="twigs")
	G.save_game("goals"); await app.load_game("goals"); G=app.game
	check("pin and loadout persist",G.workshop.goal()=="spear" and G.player.count("arrow")==4 and G.player.count("shortbow")==1)

func t_archery()->void:
	await start({"npcs":0,"weather":0.,"zpop":0.,"grace":0})
	clear_z(); G.god=true; G.paused=true
	var p:=G.player; var a:=open_spot(); var ctl:=CTL.duplicate()
	place(a.x,a.y); p.yaw=PI*.5
	p.aim_at=Vector3(a.x+6,0,a.y); ctl.aim=true
	var bow:=Item.make("shortbow"); p.equip(bow)
	p.give(Item.make("arrow",6)); p.give(Item.make("broadhead",3))
	p.attack()
	check("cannot release before drawing",p.stats.shots==0 and p.count("arrow")==6)
	for i in 42: p.tick(1./30.,ctl)
	check("full draw",p.draw_strength>.99 and p.bow_range(bow)>13,p.draw_strength)
	var z:=G.zeds.spawn(a.x+5,a.y,0); z.hp=180.; z.aware=.31
	var other:=G.zeds.spawn(a.x+7,a.y,0); other.hp=175.
	var far:=G.zeds.spawn(a.x-14,a.y,0)
	p.attack()
	check("shaft is consumed on release, no instantaneous damage",p.flights.size()==1 and p.count("arrow")==5 and z.hp==180.)
	p._arrow_tick(.06); check("arrow travels in world space",p.flights.size()==1 and p.flights[0].dist>1.)
	p._arrow_tick(.35)
	check("first target hit, second untouched",z.hp<180 and other.hp==175. and p.flights.is_empty(),z.hp)
	check("shot stays quiet and wears bow",far.st==Zeds.IDLE and bow.cond<1.)
	var hp:=z.hp
	var wall:=Grid.ek(int(a.x)+2,int(a.y),0,1)
	G.g.set_edge(wall,Grid.DOOR); var door:=G.g.rec(wall); door.open=false; G.g.refresh_edge(wall)
	for i in 51: p.tick(1./30.,ctl)
	p.attack(); p._arrow_tick(.7)
	check("closed door blocks fast arrow",z.hp==hp and p.count("arrow")==4)
	door.open=true; G.g.refresh_edge(wall); p.reload()
	check("change to steel arrows",p.arrow_id()=="broadhead")
	for i in 42: p.tick(1./30.,ctl)
	p.attack(); p._arrow_tick(.4)
	check("steel arrow penetrates open doorway",p.count("broadhead")==2 and z.hp<hp,[z.hp,hp])
	var block_cell:=Grid.ci(int(a.x)+3,int(a.y))
	var prev:=G.g.solid[block_cell]; G.g.solid[block_cell]=2
	hp=z.hp
	for delta in [.016,.70]:
		p.give(Item.make("broadhead"))
		for i in 50: p.tick(1./30.,ctl)
		p.attack()
		for step in 62: p._arrow_tick(delta)
		check("high cabinet stops arrow at tick "+str(delta),z.hp==hp and p.flights.is_empty(),[z.hp,hp])
	G.g.solid[block_cell]=prev
	clear_z()
	G.rng.seed=71
	for j in 4:
		for i in 46: p.tick(1./30.,ctl)
		p.attack(); p._arrow_tick(.6)
	var recovered:=0
	for b in G.ground.values(): recovered+=b.count("arrow")+b.count("broadhead")
	check("recoverable arrows, no duplicates",recovered>0 and recovered<=int(p.stats.shots),[recovered,p.stats.shots])
	p.equip(Item.make("spear")); var angle:=p.arc_cos()
	var narrow:=G.zeds.spawn(p.x+1.,p.z+.95,0); var front:=G.zeds.spawn(p.x+2.1,p.z,0)
	var list:=p._targets(p.melee_reach(),angle)
	check("spear favors a distant inline target",list.size()==1 and list[0][1]==front)
	p.equip(Item.make("club"))
	var arc:=p._targets(p.melee_reach(),p.arc_cos())
	check("club covers the flank but not spear distance",arc.size()==1 and arc[0][1]==narrow)
	p.equip(Item.make("flake")); p.crouch=true; clear_z()
	var sneak:=G.zeds.spawn(p.x+.9,p.z,0); sneak.hp=140.
	p._land(); check("ambush with a knife",sneak.hp<112.,sneak.hp)

func t_atlas()->void:
	TranslationServer.set_locale(arg("lang","zh"))
	app.to_menu(); await frames(14)
	check("menu reaches counties",await press(tr("New game")))
	for i in [1,2,3,4,0]:
		if app.menu.selected_world!=i: check("select "+str(i),await press(tr(WorldGen.Atlas.LABELS[i])))
		await frames(8); await shot("plan"+str(i))
		var panel_:Control=app.menu.root.get_child(0)
		check("county menu fits "+str(i),panel_.position.x>=0 and panel_.position.y>=0,panel_.get_global_rect())
	check("scenario button",await press(tr("Classic Apocalypse")))
	check("selected classic world",app.menu.cfg.world==0 and app.menu.cfg.grace==1)
func t_county()->void:
	var before:=Time.get_ticks_msec()
	await start({"npcs":1})
	G.god=true; G.paused=true
	var p:=G.player; var g:=G.g; var gen:=G.gen
	print("county ",gen.label()," world=",gen.world," seed=",G.cfg.seed," startup_ms=",Time.get_ticks_msec()-before)
	check("double axes and four times area",Grid.N==409600 and g.terr.size()>=Grid.N and G.zeds.RW==40 and G.sound_heat.size()==1600)
	check("six districts",gen.regions().size()==6 and gen.districts.size()==6,gen.districts)
	check("all restoration stations",G.trails.stations.size()==4,G.trails.stations.keys())
	check("all caches and a working lead",G.trails.cases.size()==12 and G.trails.cases.has("porch") and G.trails.keyed_car!=null,G.trails.cases.keys())
	var s:=Grid.ci(int(p.x),int(p.z),p.l)
	var occupied:=0
	for car in G.cars.L:
		for tile in car.occ:
			if G.nav.star.has_point(tile): occupied+=1
	check("parked vehicles excluded before play",occupied==0,occupied)
	var relocated:=G.arrival(Vector2(550.,300.) if gen.world==3 else Vector2(320.,315.),Vector2(p.x,p.z))
	check("water respawn has a navigable fallback",relocated!=Vector2.ZERO and G.nav.star.has_point(Grid.ci(int(relocated.x),int(relocated.y))),relocated)
	var joined:=PackedByteArray(); joined.resize(Grid.N*Grid.LV)
	var frontier:=PackedInt32Array(); frontier.resize(joined.size())
	var tail:=1; var head:=0; frontier[0]=s; joined[s]=1
	while head<tail:
		var cell:=frontier[head]; head+=1
		for edge in G.nav.star.get_point_connections(cell):
			if joined[edge]: continue
			joined[edge]=1; frontier[tail]=edge; tail+=1
	var failures:=[]; var rooms:=0; var plans:={}
	var seen:=0
	for b in g.blds.slice(1):
		plans[b.plan]=plans.get(b.plan,0)+1
		for rn in b.rooms:
			var room:Dictionary=g.rooms[rn]
			if room.t=="stair": continue
			rooms+=1
			var found:=false
			for c in room.cells:
				if joined[c]: found=true; break
			if not found: failures.append([b.id,b.plan,room.t,room.l,b.x,b.y])
	for v in g.terr:
		if v==30: seen+=1
	print("buildings ",g.blds.size()-1," rooms ",rooms," reachable cells ",tail," of ",G.nav.star.get_point_count()," water ",seen," bridge segments ",gen.bridges.size()," cars ",G.cars.L.size()," trees ",G.view.gen_trees.size()," layout ",hash(plans)," plans ",plans)
	check("at least 100 buildings",g.blds.size()>100)
	check("every room reachable with doors operable",failures.is_empty(),failures.slice(0,14))
	var lost:=[]
	for item in G.trails.stations.values()+G.trails.cases.values():
		# A 2x2 machine can have an isolated tile behind it and a clear front.
		# Test the whole perimeter using the same physical reach per cell.
		var id:=G.approach(item)
		if id>=0 and not joined[id]:
			id=G.approach(item,s)
			print("other side of ",item.def," reachable tile ",id)
		if id<0 or not joined[id]: lost.append([item.def,item.x,item.y,item.l])
	check("all objectives in reachable rooms",lost.is_empty(),lost)
	for mode in range(1,5):
		G._spawn_point(mode)
		var pos:=Grid.ci(int(p.x),int(p.z),p.l)
		check("accessible start "+str(mode),joined[pos]==1,[p.x,p.z])
	place(float(s%Grid.W)+.5,float((s%Grid.N)/Grid.W)+.5)
	var panel:UI=app.ui
	panel.open("map"); panel.chart._switch(3); await frames(14)
	check("all districts on chart",panel.chart.rows.size()==6)
	await shot("county")
	var goal:="zone/2" if gen.world==2 else "zone/3"
	panel.chart._choose(goal); await frames(5)
	G.trails.road.update(G.trails.target(goal))
	print("district road path ",G.trails.road.line," length ",G.trails.road.length)
	panel.chart._all(); await frames(6); await shot("route"); panel.shut(panel.wins.map)
	check("district marker functional",G.trails.current()==goal and G.trails.target(goal).is_finite(),G.trails.target(goal))
	var packed:=G.pack()
	var data_size:=var_to_bytes(packed).size()
	for key in ["heat","player","objs","cfg"]:
		var sample:=packed.duplicate(); sample.erase(key)
		check("reject missing "+key,Grid.saved_size(sample)==0)
	var wrong:=packed.duplicate(); wrong.grid=packed.grid.duplicate(); wrong.grid.fl=null
	check("reject missing floor grid",Grid.saved_size(wrong)==0)
	check("correct dimensions on intact payload",Grid.saved_size(packed)==640)
	packed.clear(); wrong.clear()
	check("fits join snapshot",data_size<63000000,data_size)
	var map_id:=gen.world; var houses:=g.blds.size()
	G.save_game("county"); await app.load_game("county"); G=app.game
	check("restore large county and route",Grid.W==640 and G.gen.world==map_id and houses==G.g.blds.size() and G.trails.current()==goal and G.gen.districts.size()==6)
	if G==null: return
	check("grace time restored",G.zeds.total()==0 and G.outbreak.safe())

func t_growth()->void:
	await start({"npcs":0,"respawn":0.,"weather":0.})
	var z:=G.zeds; var p:=G.player; var curve:=G.outbreak; var pos:=[Vector2(p.x,p.z)]
	G.god=true; G.paused=true
	var previous:=0; var negative:=false; var first:=0; var late:=0
	for hour in range(1,24*18+1):
		G.time=hour*60.
		curve.update()
		for q in 6: z.migrate()
		z.stream(pos)
		if hour==curve.preparation*24-1: check("last hour of preparation",z.total()==0)
		if hour==curve.preparation*24: first=z.L.size(); check("first reports on schedule",curve.active==1 and z.total()>0)
		if hour%24==0:
			var total:=z.total(); var runners:=0
			for a in z.L:
				if a.runner and (a.sd%100)<100.*curve.rush_fraction: runners+=1
			print("DAY ",1+hour/24," nearby=",z.L.size()," total=",total," runners=",runners," phase=",curve.layer," growth=",curve.admitted-previous)
			if total!=curve.admitted or z.L.size()>G.cfg.zmax or total<previous: negative=true
			previous=curve.admitted
			if hour>=240: late=maxi(late,z.L.size())
	check("actual late district busier than first",late>first and first>=0 and first<=8 and late<int(G.cfg.zmax),[first,late])
	check("population conserved for 18 days",not negative,[z.total(),curve.admitted])
	var distinct:=0
	for i in G.gen.regions().size():
		var pt:=G.gen.district_point(i)
		z.stream([pt])
		print("region ",G.gen.region_name(i)," local ",z.L.size())
		if z.L.size()>0: distinct+=1
	check("outside districts populated",distinct>=5,distinct)

func t_training()->void:
	await start({"world":0,"zpop":0.,"npcs":0,"weather":0.})
	G.paused=true; var p:=G.player; var ui:UI=app.ui; var wk:=G.workshop
	var pt:=Vector2(116.5,143.5)
	place(pt.x-3,pt.y)
	p.give(Item.make("branch")); p.give(Item.make("twigs",2)); p.give(Item.make("rag",2))
	ui.bgroup="Farming"; ui.open("build"); await frames(4)
	check("alternative wood material renders in blueprints",ui.wins.has("build") and "build/trap" in wk.uses.branch)
	ui.shut(ui.wins.build)
	wk.pin("build/range"); ui.bench.show("build/range")
	await frames(8); await shot("range_recipe")
	G.craft(wk.book["build/range"])
	check("recipe transfers to build mode",not ui.wins.has("craft") and G.build and G.build.target=="archery_target")
	var a:=G.aim_build(Vector3(pt.x,0,pt.y))
	if not a[0]: check("site available",false); return
	G.do_build(a); _finish_action(); G.build=null; G.nav.flush()
	var target:WObj=a[1]
	check("built using branch alternative",p.count("branch")==0 and p.count("twigs")==0 and p.count("rag")==0 and target in G.sim.all("bullseye") and wk.goal()=="")
	place(pt.x-7.,pt.y)
	p.equip(Item.make("shortbow")); p.give(Item.make("arrow",9)); p.yaw=PI*.5; p.aim=true
	p.hot[0]="shortbow"; p.aim_at=target.pos(); ui.aiming=true; G.stage.size_m=10.; G.stage.want=10.; G.stage.target=Vector3(p.x,0,p.z)
	var ctl:=CTL.duplicate(); ctl.aim=true
	for i in 96:
		ui.pointer=G.stage.to_screen(target.pos()+Vector3.UP*1.17)
		p.tick(1./60.,ctl); await get_tree().process_frame
	ui.pointer=G.stage.to_screen(target.pos()+Vector3.UP*1.17); p.aim_at=ui.targeting.solve(ui.pointer)
	check("aim solves elevated target",ui.targeting.bull==target,p.aim_at)
	await shot("range")
	G.stage.want=6.; G.stage.size_m=6.
	for q in [0,1]:
		G.stage.yaw=PI*.25+q*PI*.5; G.stage.want_yaw=G.stage.yaw
		await frames(14); await shot("stance"+str(q))
	G.stage.yaw=PI*.25; G.stage.want_yaw=G.stage.yaw; G.stage.want=10.; G.stage.size_m=10.
	await frames(6)
	var xp:float=p.xp.firearms
	for q in 7:
		p.aim_at=target.pos()
		for j in 50: p.tick(1./30.,ctl)
		p.attack(); p._arrow_tick(.6)
		if q==0: await frames(3); await shot("range_hit")
		if q==5: xp=p.xp.firearms
	check("six rewarded hits and seventh uncredited",p.known.get("hits",0)==7 and p.known.practice==6 and xp>0 and p.xp.firearms==xp,[p.known.get("hits",0),xp])
	var count:=0
	for cell in G.ground:
		var c:=Grid.cell_of(cell)
		if absf(c.x-pt.x)<2. and absf(c.y-pt.y)<2.: count+=G.ground[cell].count("arrow")
	check("all seven arrows near base",count==7,count)
	check("range distance tracked",p.known.get("best_range",0.)>=6.95)
	G.save_game("range"); await app.load_game("range"); G=app.game
	check("target, score and practice limit persist",G.sim.all("bullseye").size()>=1 and G.player.known.get("hits",0)==7 and G.player.known.get("practice",0)==6)

func t_climate()->void:
	await start({"world":4,"season":3,"weather":0.,"zpop":0.,"npcs":0,"zspeed":1.7,"rush":0.})
	var sim:=G.sim; var p:=G.player
	var fogs:=0
	for i in 101:
		sim._weather()
		if sim.fog>0 or sim.rain>0: fogs+=1
	check("weather disabled suppresses natural storms and fog",fogs==0)
	sim.rain=.61; sim.gr=.61; sim.left=600.; sim.type="rain"; sim.tnoise=-5.
	sim.minute()
	check("freezing rain becomes snow in forecast",sim.temp<1. and sim.type=="snow" and "Snow" in sim.forecast,[sim.temp,sim.type])
	var frost:=sim.wetting()
	sim.tnoise=35.; sim.minute()
	check("thaw forecast and rain agree",sim.temp>=1. and sim.type=="rain" and sim.wetting()>frost*5.,[frost,sim.wetting()])
	var wet:=Body.new(); var dry:=Body.new(); var cold:=Body.new()
	for i in 210:
		wet.tick(1.,-11.,1.35,.0,.61,.44,1.,false,false)
		dry.tick(1.,-11.,1.35,.0,frost,.44,1.,false,false)
		cold.tick(1.,-11.,.15,.0,frost,.0,1.,false,false)
	check("parkas repel dry powder while rain soaks fabric",dry.wet<10. and wet.wet>88. and dry.temp>wet.temp+1.,[dry.wet,wet.wet,dry.temp,wet.temp])
	check("cold still matters without winter equipment",cold.temp<35. and dry.temp>36.,[cold.temp,dry.temp])
	G.time=144.*60.; G.outbreak.update()
	var actor:=G.zeds.spawn(p.x,p.z,0)
	var old:=G.outbreak.walkers
	G.time+=60.; G.outbreak.update()
	check("high walk speed does not bypass zero sprint rate",not actor.fast and not actor.runner and G.outbreak.active_runners()==0. and G.outbreak.walkers-old<.01)
	var point:=G.gen.district_point(0)
	var fallback:=G.arrival(Vector2(315,186),point)
	check("durable land fallback",fallback!=Vector2.ZERO and G.g.walkable(int(fallback.x),int(fallback.y),0))

func t_population()->void:
	var area:=int(arg("world","5"))
	var size_:=140 if area==5 else 64
	await start({"grace":3,"npcs":size_,"world":area,"origin":int(arg("origin","1")),"seed":37},"classic",{"occ":"police","traits":["athletic","strong","archer","quickhands","sew"]})
	var p:=G.player; var fm:=G.outbreak
	var near:=0; var close:=0
	for n in G.npcs.L:
		if p.reaches(n.x,n.z,0,2.2): close+=1
		if Vector2(p.x-n.x,p.z-n.z).length()<42: near+=1
	check("residents in town",G.npcs.L.size()==size_ and near>=8 and close>=1,[G.npcs.L.size(),near,close])
	check("specialties applied",p.level("strength")==6 and p.level("fitness")==7 and p.level("tailoring")==2 and p.level("firearms")==5 and p.body.f("bow")>.1)
	check("quiet morning",fm.last_report==0 and G.zeds.total()==0)
	await frames(80); await shot("neighbors")
	if area==5:
		check("chosen starting region",G.gen.local_world(p.x,p.z)==G.cfg.origin,G.cfg.origin)
		check("connected county",Grid.W==1600 and G.gen.regions().size()==24 and G.g.blds.size()>570,G.g.blds.size()-1)
		var road:=G.trails.road
		for i in [0,6,12,18]:
			var dest:=G.gen.district_point(i)
			road.update(dest)
			check("road to district "+str(i),not road.line.is_empty() or road.length<64.,road.length)
		app.ui.open("map"); app.ui.chart._switch(3); app.ui.chart._choose("zone/7"); app.ui.chart._all()
		await frames(7); await shot("connected"); app.ui.shut(app.ui.wins.map)
		var start_tile:=Grid.ci(int(p.x),int(p.z))
		var seen:=PackedByteArray(); seen.resize(Grid.N*Grid.LV)
		var todo:=PackedInt32Array(); todo.resize(seen.size())
		todo[0]=start_tile; seen[start_tile]=1; var i:=0; var end:=1
		while i<end:
			var tile:=todo[i]; i+=1
			for nxt in G.nav.star.get_point_connections(tile):
				if not seen[nxt]: seen[nxt]=1; todo[end]=nxt; end+=1
		var bad:=[]
		for b in G.g.blds.slice(1):
			if not b.rooms.any(func(r): return Array(G.g.rooms[r].cells).any(func(c): return seen[c]>0)): bad.append(b.id)
		check("all towns physically connected",bad.is_empty(),[end,bad.slice(0,12)])
	G.paused=true
	G.time=54.*60.; fm.update()
	check("local reports without outbreak",fm.last_report==5 and G.zeds.total()==0,[fm.last_report,fm.location(5)])
	app.ui.open("map"); app.ui.chart.news(); await frames(8); await shot("news"); app.ui.shut(app.ui.wins.map)
	G.time=72.*60.; fm.update()
	check("one focus",fm.active==1 and G.zeds.total()>0,[fm.active,G.zeds.total()])
	G.time=102.*60.; fm.update()
	check("spreading",fm.active>1 and fm.active<fm.origins.size(),fm.active)
	app.ui.open("map"); app.ui.chart.news(); await frames(6); await shot("spread"); app.ui.shut(app.ui.wins.map)
	var news:=fm.location(fm.last_report); var before:=fm.last_report
	check("save county",G.save_game("county051"))
	await app.load_game("county051"); G=app.game
	check("restore reports and people",G and G.outbreak.last_report==before and G.outbreak.location(before)==news and G.npcs.L.size()==size_)
func t_traits()->void:
	app.to_menu(); await frames(6); app.menu.presets(); await frames(6); await shot("counties")
	app.menu._pick(DB.table("presets")[0]); app.menu.character(); await frames(8)
	var menu:Menu=app.menu
	check("traits available",app.people().t.size()==52,app.people().t.size())
	for k in ["strong","athletic","graceful","keen","organized","thickskin","brave"]: menu._trait(k)
	await frames(5)
	check("over budget",find_btn(app,tr("Begin")).disabled)
	check("free toggle",await press(tr("Free selection")))
	check("no points restriction",not find_btn(app,tr("Begin")).disabled)
	menu._page(1); await frames(5); await shot("perks")
	menu._trait("archer"); menu._trait("hike"); menu._trait("weak"); menu._page(3); await frames(8); await shot("chosen")
	check("opposites swap","weak" in menu.ch.traits and not "strong" in menu.ch.traits)
	check("creator fits",menu.root.get_child(0).position.x>=0 and menu.root.get_child(0).position.y>=0)

func t_gates()->void:
	await start({"npcs":0,"weather":0.,"world":0},"classic",{"occ":"unemployed"})
	G.paused=true; var p:=G.player
	place(114.5,143.5); var k:=Grid.ek(115,143,0,1)
	var g:=G.g; g.set_edge(k,Grid.DOOR); var r:=g.rec(k); g.refresh_edge(k)
	var attempt:=func(): G.pass_door(p.x,p.z,0,Vector2.RIGHT)
	check("default one day",G.cfg.grace==1 and G.outbreak.safe())
	r.lock=true; attempt.call(); check("locked door stays closed",not r.open)
	r.lock=false; r.plank=1; attempt.call(); check("barricade stays closed",not r.open)
	r.plank=0; var tile:=Grid.ci(115,143); g.solid[tile]=1
	attempt.call(); check("occupied landing",not r.open)
	g.solid[tile]=0
	var n:=G.npcs.spawn(115.5,143.5,false)
	attempt.call(); check("civilian blocks opening",not r.open)
	n.x=140.5
	G.zeds.spawn(116.5,143.5,0)
	attempt.call(); check("hostile blocks opening",not r.open)
	clear_z(); G.pass_door(p.x,p.z,0,Vector2.DOWN); check("parallel movement ignored",not r.open)
	G.zeds.spawn(p.x-1.,p.z,0); attempt.call(); clear_z(); check("clear door opens",r.open and not g.blocked(k))
	G.toggle_door(k); attempt.call(); check("manual close respected",not r.open)
	G.real+=2.; attempt.call()
	var c:=CTL.duplicate(); c.move=Vector2.RIGHT
	for j in 14: p.tick(.03,c)
	check("crossed doorway",p.x>115.,p.x)
	await tap(KEY_CAPSLOCK); check("quiet toggle",p.quiet_walk); await tap(KEY_CAPSLOCK)
	await tap(KEY_CTRL); check("ctrl toggle",p.crouch); await tap(KEY_CTRL)
	G.paused=false; await frames(20); await click(G.stage.to_screen(Vector3(p.x+1,0,p.z)),2); G.paused=true
	check("right tap shoves",p.shove>0 and not app.ui.popup.visible)
	p.shove=0.; p.vx=0.; p.vz=0.
	G.time=1440.; G.outbreak.update(); clear_z()
	var kills:=G.zeds.kills; var punches:=0
	for enemy in 5:
		var z:=G.zeds.spawn(p.x+.85,p.z,0); z.aware=1.; z.tgt=p; z.st=Zeds.PURSUE
		for frame in 180:
			if z not in G.zeds.L: break
			p.yaw=atan2(z.x-p.x,z.z-p.z); p.aim_at=Vector3(z.x,0,z.z)
			if p.cd<=0: p.attack(); punches+=1
			G._step(.033,CTL)
	check("five real unarmed kills",G.zeds.kills-kills==5 and not p.dead and punches<=17,[punches,G.zeds.kills-kills,p.body.hp])
	G.time=1440.*13; G.outbreak.update()
	check("first fortnight still gentle",G.outbreak.toughness>.26 and G.outbreak.toughness<.40,G.outbreak.toughness)
	G.time=1440.*366; G.outbreak.update()
	check("one year toughness",is_equal_approx(G.outbreak.toughness,1.14),G.outbreak.toughness)
func t_afteryear()->void:
	await start({"world":1,"npcs":64,"age_days":365,"start":5})
	var p:=G.player
	check("industrial start",G.g.blds[G.safe_bld].plan=="factory")
	check("starting season retained",G.sim.season()==int(G.cfg.season))
	check("year later",G.sim.day()>=365 and G.player.stats.born>=365*1440 and not G.outbreak.safe())
	check("utilities down",not G.sim.grid_on() and not G.sim.water_on())
	check("weathered world",G.sim.over>.9 and G.npcs.L.size()<20 and G.zeds.total()>0,[G.sim.over,G.npcs.L.size(),G.zeds.total()])
	await frames(25); await shot("factory")
	G.save_game("aged"); await app.load_game("aged"); G=app.game
	check("elapsed age retained",G and G.cfg.age_days==365 and not G.sim.grid_on())

func t_outskirts()->void:
	await start({"world":5,"seed":37,"start":5,"npcs":0,"age_days":365,"season":3})
	G.paused=true
	var p:=G.player; var g:=G.g
	check("expanded world",Grid.W==1600 and Grid.N==2560000)
	check("winter remains winter",G.sim.season()==3 and G.sim.snow>.4)
	var dry:=0
	for i in range(1,Grid.W-1):
		for v in [Vector2i(i,1),Vector2i(i,Grid.W-2),Vector2i(1,i),Vector2i(Grid.W-2,i)]:
			if g.walkable(v.x,v.y,0): dry+=1
	check("no walkable hard perimeter",dry==0,dry)
	var banks:=G.sim.all("bank")
	check("working industrial sites",banks.size()>=4 and G.sim.all("solar").size()>=4,banks.size())
	if banks.is_empty(): return
	var bank:WObj=banks[0]
	var before:=G.sim.bank_capacity(bank)
	_beside(bank)
	p.give(Item.make("carbattery"))
	var acts:=G.inter.obj(bank)
	for act in acts:
		if act.t==tr("Replace battery · %d%%")%roundi(bank.st.health_cell*100.):
			act.f.call(); _finish_action(); break
	check("car battery restores lost bank capacity",before<30. and G.sim.bank_capacity(bank)==30. and p.count("carbattery")==0,[before,G.sim.bank_capacity(bank)])
	G.stage.target=Vector3(p.x,0,p.z); G.stage.want=8.; G.stage.size_m=8.
	await frames(88); await shot("power")
	var tree:Array=G.view.gen_trees[0]
	for t in G.view.gen_trees:
		if t[0]!=3 and not g.at.has(Grid.ci(int(t[1]),int(t[2]))) and g.walkable(int(t[1])-1,int(t[2]),0): tree=t; break
	var start:=float(tree[1])-.55; var across:=G.nav.move(start,tree[2]+.45,0,.17,0.,.20,true)
	check("walk past trunk edge",across.x>start+.1)
	var stopped:=G.nav.move(tree[1]-.37,tree[2],0,.15,0.,.20,true)
	check("trunk still solid",stopped.x<=tree[1]-.30)
func t_lenses()->void:
	await start({"world":0,"npcs":20,"seed":43})
	var p:=G.player; var st:=G.stage; var loc:=Vector2(p.x,p.z)
	p.equip(Item.make("rifle"))
	await frames(28); await shot("iso")
	await tap(KEY_F2); await frames(18); await shot("thirdroom")
	check("third person same world",st.immersive==1 and st.cam.projection==Camera3D.PROJECTION_PERSPECTIVE and loc.distance_to(Vector2(p.x,p.z))<.2)
	await tap(KEY_F2); await frames(14); await shot("firstroom")
	check("high resolution 3d",st.vp.size.y>=1080 and st.material==null and p.hum.mi.material_override.next_pass==null,st.vp.size)
	check("held rifle",st.immersive==2 and not p.hum.visible and st.gun_node.visible)
	place(114.5,143.5); st.yaw=-PI*.5; await frames(80); app.ui._wx("clear"); await frames(8); await shot("firstroad")
	check("clear foreground",st.env.fog_depth_begin>=39.,st.env.fog_depth_begin)
	var sun:=st.sun.basis.z
	st.yaw=atan2(-sun.x,-sun.z); st.elevation=asin(sun.y)-.16
	await frames(8); await shot("sun")
	st.yaw=-PI*.5; st.elevation=-.16
	app.ui._wx("fog"); await frames(8); await shot("fogroad")
	check("actual fog",st.env.fog_depth_begin<3.,st.env.fog_depth_begin)
	app.ui._wx("clear"); await frames(5)
	var rifle:Item=p.eq.primary
	p.hot=["rifle","beans","hammer","",""]; app.ui.hot_index=0; app.ui._wheel(-1)
	check("scroll selects food without eating",p.count("beans")==1 and app.ui.hot_index==1)
	app.ui._wheel(-1); check("scroll equips hammer",p.eq.primary.id=="hammer")
	app.ui._wheel(-1); check("scroll wraps through empty slots",p.eq.primary==rifle)
	var before:=st.orbit; app.ui._wheel(1,true)
	check("modified zoom keeps slot",st.orbit<before and app.ui.hot_index==0)
	await tap(KEY_F2); await frames(20); await shot("return")
	check("isometric postprocessing restored",st.material==st.post and st.cam.projection==Camera3D.PROJECTION_ORTHOGONAL)
	check("no fixed highlight after F2",p.hum.mi.material_override.next_pass==null)
	check("returns to isometric",st.immersive==0 and p.hum.visible and st.cam.projection==Camera3D.PROJECTION_ORTHOGONAL)
	await tap(KEY_F2); await frames(30); await shot("thirdroad")
	var c=G.cars.L[0]
	G.cars.unpark(c); c.x=114.5; c.z=143.5; c.yaw=PI*.5; c.vis.position=Vector3(c.x,0,c.z); c.vis.rotation.y=c.yaw
	p.car=c; c.drv=0; await frames(40); await shot("drive3")
	await tap(KEY_F2); await frames(10); await shot("drive1")
	check("driver view",not c.vis.visible and st.immersive==2)
	await tap(KEY_F2); await frames(5); check("car restored",c.vis.visible and st.immersive==0)
func t_camp()->void:
	await start({"world":1,"npcs":64,"seed":7})
	var t:=G.trails
	check("inhabited camps",not t.camps.is_empty(),t.camps.size())
	if t.camps.is_empty(): return
	G.paused=true
	var key:String=t.camps.keys()[0]; var o:WObj=t.camps[key]
	check("can visit camp",_beside(o))
	var p:=G.player
	G.stage.target=Vector3(p.x,0,p.z)
	t.pin(key); await frames(70); await shot("camp")
	app.ui.open("map"); app.ui.chart._switch(2); await frames(6); await shot("campmap"); app.ui.shut(app.ui.wins.map)
	G.inter._aid(o,0); check("water accepted",o.st.relief==1)
	p.give(Item.make("beans",2)); p.give(Item.make("battery",2))
	G.inter._aid(o,1); G.inter._aid(o,2)
	check("supplies restore relay",o.st.relief==3 and p.count("radio")==1)
	G.inter._aid(o,2); check("reward once",p.count("radio")==1)
	G.save_game("aid"); await app.load_game("aid"); G=app.game
	check("camp progress persists",G.trails.camps[key].st.relief==3)
	var previous:=G.npcs.L.size()
	for day in [0,7,30,90,180,365]:
		G.time=(day+1)*1440.; G.outbreak._recalculate()
		var goal:=G.npcs.population_goal()
		check("waning population "+str(day),goal<=previous and goal>0,goal)
		previous=goal
	for q in 12: G.npcs.hourly()
	check("evacuations with resident protection",G.npcs.L.size()<64 and G.npcs.L.any(func(n):return n.quest.has("camp")),G.npcs.L.size())

func t_birthplace()->void:
	var area:=int(arg("world","5"))
	var id:=int(arg("site",str(int(arg("seed","7"))%4+1)))
	var story:Array=WorldGen.Atlas.SITES[id]
	if DisplayServer.get_name()!="headless":
		TranslationServer.set_locale("zh"); app.to_menu(); await frames(6)
		app.menu.selected_world=area; app.menu.presets(); await frames(5)
		for w in [0,1,2,3,4,5]:
			app.menu._world(w); await frames(5)
			check("map label "+str(w),await press(tr(WorldGen.Atlas.SITES[w%4+1][0])))
			await frames(4); await shot("map"+str(w))
		app.menu._world(area); await frames(5)
		check("random reset",await press(tr("Random"))); await frames(5)
		var marker:=find_btn(app,tr(story[0]))
		var preview=marker.get_parent()
		await click(preview.global_position+preview.points[id-1]); await frames(6)
		check("pin click",app.menu.selected_site==id)
		check("site button",await press(tr(story[0]))); await frames(6)
		await shot("map_pick")
		check("preset",await press(tr("Classic Apocalypse"))); await frames(6)
		check("menu selection",app.menu.cfg.get("spawn_site",0)==id)
		await shot("locations")
		check("to character",await press(tr("Create character")))
		check("retained",app.menu.cfg.spawn_site==id)
	await start({"world":area,"spawn_site":id,"npcs":0,"zpop":0.0,"start":4})
	var p:=G.player
	if id>=5:
		var here:=Vector2(p.x,p.z)
		check("outdoors",G.start_bld==-1 and G.g.bld[Grid.ci(int(p.x),int(p.z))]==0 and G.trails.target("start")==here,here)
		var pack:WObj=G.trails.cases.porch
		var items:=G.box_of(pack).items.map(func(it): return it.id)
		check("survival supplies",("tarp" if id==5 else "fishingrod") in items and here.distance_to(G.trails.target("porch"))<=6,items)
		var nearest:=INF
		for b in G.g.blds.slice(1): nearest=minf(nearest,here.distance_to(Vector2(b.x+b.w*.5,b.y+b.h*.5)))
		check("remote",nearest>35,nearest)
		if id==6:
			var shore:=INF
			for x in range(int(p.x)-20,int(p.x)+21):
				for y in range(int(p.z)-20,int(p.z)+21):
					if G.g.terr[Grid.ci(x,y)]==30: shore=minf(shore,here.distance_to(Vector2(x,y)))
			check("near water",shore<16,shore)
		var goal:=G.trails.target(story[2])
		var route:=G.nav.star.get_id_path(Grid.ci(int(p.x),int(p.z)),G.nav.near_free(int(goal.x),int(goal.y),0))
		check("way out",not route.is_empty(),route.size())
	else: check("starting building",G.start_bld>0 and G.g.blds[G.start_bld].plan==story[1])
	await frames(8); await shot("opening")
	for key in ["porch",story[2],story[3]]:
		var o:WObj=G.trails.cases[key]
		check("lead "+key,G.trails.current()==key,G.trails.current())
		check("story text",G.trails.hint(key).contains(tr(story[6+["porch",story[2],story[3]].find(key)])))
		place(o.x+.5,o.y+.5,o.l); G.trails.unseal(o,false); G.trails.receive(o)
		check("received "+key,p.known.has("found/"+key))
	check("ending",G.trails.hint(story[3]).contains(tr(story[9])))
	for i in range(1,5):
		G.cfg.spawn_site=i; G._spawn_point(4)
		var bid:=G.g.bld[Grid.ci(int(p.x),int(p.z))]
		check("spawn "+str(i),bid>0 and bid==G.safe_bld and G.g.blds[bid].plan==WorldGen.Atlas.SITES[i][1] and G.nav.star.has_point(Grid.ci(int(p.x),int(p.z))),Vector2(p.x,p.z))
		if area==5: check("district",G.gen.local_world(p.x,p.z)==WorldGen.Atlas.BLOCKS[i-1])

func t_alpine()->void:
	TranslationServer.set_locale("zh")
	var site:=int(arg("site","5"))
	await start({"spawn_site":site,"world":int(arg("world","4")),"npcs":0,"zpop":0.0})
	await frames(24)
	var p:=G.player; var g:=G.g
	var base:=Vector2(p.x,p.z)
	var shelter:WObj
	for obj in g.objs.values():
		if obj.def=="tent" and base.distance_to(Vector2(obj.x,obj.y))<5: shelter=obj
	check("tent in reach",shelter!=null and p.can_touch(shelter) and shelter.has("sleep"),base)
	if not shelter: return
	check("tent grounded",absf(shelter.pos().y-p.y)<.15,p.y)
	await shot("camp")
	check("no fixed highlight",p.hum.mi.material_override.next_pass==null)
	if site==5:
		app.ui.open("map"); await frames(10); await shot("contours"); app.ui.shut(app.ui.wins["map"])
	p.body.fatigue=60; G.sleep(shelter)
	check("sleep",G.sleeping and p.body.asleep and G.sleep_obj==shelter)
	G.wake("",""); await frames(15)
	if site==5:
		var top:=Vector2(590,263)+Vector2(G.gen.margin())
		var height:=g.altitude(top.x,top.y)
		var peak:=0.; var at:=Vector2.ZERO
		for j in Grid.RDEPTH:
			for i in Grid.RWIDTH:
				var elevation:=g.ridge[j*Grid.RWIDTH+i]
				if elevation>peak: peak=elevation; at=Vector2(i+524,j+148)
		print("peak ",peak," at ",at)
		check("snow summit",height>20 and p.y>=9,height)
		var ascent:=top+Vector2(0,25)
		place(ascent.x,ascent.y)
		var before:=p.y; var ctl:=CTL.duplicate(); ctl.move=Vector2.UP
		for frame in 70: p.tick(1./30.,ctl)
		check("walk uphill",p.y>before+1 and p.z<ascent.y-4,[before,p.y,p.z])
		p.vx=0; p.vz=0
		await frames(15)
		var feet:=Vector3(p.x,p.y,p.z)
		var projected:=G.stage.ground_at(G.stage.to_screen(feet),p.y)
		check("slope cursor",projected.distance_to(feet)<.03,projected.distance_to(feet))
		await shot("slope")
		place(base.x,base.y)
		var path:=G.nav.star.get_id_path(Grid.ci(int(p.x),int(p.z)),Grid.ci(int(top.x),int(top.y)))
		check("connected ascent",path.size()>30,path.size())
		var step:=0.; var last:=p.y
		for tile in path:
			var c:=Grid.cell_of(tile)
			place(c.x+.5,c.y+.5)
			step=maxf(step,absf(last-p.y)); last=p.y
		check("continuous climb",step<1.2 and p.y>20,step)
		await frames(26); await shot("summit")
		G.stage.cycle_view(p); G.stage.yaw=PI*.98; G.stage.elevation=-.34; await frames(22); await shot("vista")
		G.stage.cycle_view(p); await frames(15); await shot("first")
		G.stage.cycle_view(p); await frames(8)
		check("camera above ground",G.stage.cam.position.y>p.y)
		place(base.x,base.y); await frames(8)
	var y:=p.y
	if G.gen.world!=5:
		check("saved camp",G.save_game("alpine"))
		await app.load_game("alpine"); G=app.game; await frames(8)
		check("camp reload",G.g.objs.has(shelter.id) and absf(G.g.objs[shelter.id].pos().y-y)<.15 and absf(G.player.y-y)<.15,G.player.y)

func t_stick()->void:
	TranslationServer.set_locale("zh"); app.to_menu(); await frames(5); app.menu.presets()
	app.menu._pick(DB.table("presets")[0]); app.menu.character(); await frames(6)
	check("job points",await press(tr("Deputy")+"    "+tr("%d trait points")%13))
	await frames(5); await shot("points")
	await start({"world":0,"npcs":0,"zpop":0.0},"classic",{"occ":"unemployed"})
	var p:=G.player; place(114.5,143.5); await frames(18); G.paused=true
	var at:=G.stage.to_screen(Vector3(p.x,p.y,p.z))
	for dir in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		await mouse(at+dir*145.)
		var ctl:=G.controls()
		check("stick input",ctl.face.is_finite() and ctl.face.length()>.8,ctl.face)
		for q in 30: p.tick(.025,ctl)
		var screen:=(G.stage.to_screen(Vector3(p.x+sin(p.yaw),p.y,p.z+cos(p.yaw)))-at).normalized()
		check("turn",screen.dot(dir)>.99,screen)
	await mouse(at+Vector2(2,2))
	var old:=p.yaw
	p.tick(.04,G.controls()); check("dead zone",is_equal_approx(p.yaw,old))
	await mouse(at+Vector2.RIGHT*155.)
	var forward:Vector2=G.controls().face.normalized()
	var right:=Vector2(-forward.y,forward.x)
	for binding in [[KEY_W,forward],[KEY_D,right],[KEY_S,-forward],[KEY_A,-right],[KEY_UP,forward],[KEY_RIGHT,right],[KEY_LEFT,-right],[KEY_DOWN,-forward]]:
		place(114.5,143.5); p.vx=0; p.vz=0
		key(binding[0]); await frames(2)
		var reverse:bool=binding[0] in [KEY_S,KEY_DOWN]
		var expected:Vector2=forward if reverse else binding[1]
		var peak:=0.
		for q in 44:
			var prev:=p.yaw
			p.tick(.02,G.controls())
			peak=maxf(peak,absf(angle_difference(prev,p.yaw))/.02)
		check("steer "+str(binding[0]),Vector2(p.vx,p.vz).normalized().dot(binding[1])>.995 and Vector2(sin(p.yaw),cos(p.yaw)).dot(expected)>.995 and peak<6.21,[p.vx,p.vz,peak])
		if reverse:
			check("slow retreat",p.moving>1.7 and p.moving<1.85 and p.hum.rate<0,p.moving)
			key(KEY_SHIFT); await frames(2)
			for q in 8: p.tick(.02,G.controls())
			check("continuous reverse while turning",p.moving>1.5 and p.moving<2.5,p.moving)
			for q in 40: p.tick(.02,G.controls())
			check("reverse run",p.moving>5.4 and p.moving<5.95 and Vector2(sin(p.yaw),cos(p.yaw)).dot(-forward)>.99,p.moving)
			p.body.stamina=4.
			for q in 44: p.tick(.02,G.controls()); p.body.stamina=4.
			check("exhausted retreat",p.moving<1.85 and p.hum.rate<0,p.moving)
			p.body.stamina=100.
			for q in 12: p.tick(.02,G.controls())
			check("no forced turn after recovery",p.hum.rate<0 and p.moving<1.85)
			key(KEY_SHIFT,false)
		key(binding[0],false); await frames(2)
		var released:=p.yaw
		for q in 18: p.tick(.02,G.controls())
		check("no snap on release",absf(angle_difference(released,p.yaw))<.001)
	place(114.5,143.5)
	key(KEY_W); key(KEY_D); await frames(2)
	for q in 44: p.tick(.02,G.controls())
	check("diagonal turn",Vector2(p.vx,p.vz).normalized().dot((forward+right).normalized())>.99 and p.moving<=Player.WALK_SPEED+.01)
	key(KEY_D,false); await mouse(at+Vector2.LEFT*155.)
	for q in 44: p.tick(.02,G.controls())
	check("steer while holding W",Vector2(p.vx,p.vz).normalized().dot(-forward)>.99)
	key(KEY_W,false); await frames(2)
	place(114.5,143.5); await mouse(at+Vector2.RIGHT*155.)
	var strafe:=G.controls(); strafe.move=-forward; strafe.aim=true
	p.aim_at=Vector3(p.x+forward.x*20,p.y,p.z+forward.y*20)
	for q in 24: p.tick(.02,strafe)
	check("aim backpedal",Vector2(sin(p.yaw),cos(p.yaw)).dot(strafe.move)<-.99 and Vector2(p.vx,p.vz).normalized().dot(-forward)>.99)
	strafe.move=right
	for q in 20: p.tick(.02,strafe)
	check("aim sidestep",absf(Vector2(sin(p.yaw),cos(p.yaw)).dot(right))<.12 and Vector2(p.vx,p.vz).normalized().dot(right)>.99)
	p.aim=false
	place(114.5,143.5); p.vx=0; p.vz=0; G.paused=false; await frames(9)
	var z:=G.zeds.spawn(p.x+.96,p.z,0); var hp:float=z.hp
	await click(G.stage.to_screen(Vector3(p.x+2.,p.y,p.z)),2); G.paused=true
	check("distinct shove",p.hum.over=="push" and z.hp==hp,[p.hum.over,p.shove])
	for q in 12: p.tick(.016,CTL)
	check("contact",z.hp<hp,[z.hp,hp])
	var pose:=Lib.row("push",.18)
	for hand in [9,13]:
		var wrist:Vector3=Lib.bone(pose,hand)*Lib.humans.joints[hand]
		check("upright hand",wrist.y>1.1 and wrist.z>.38,wrist)
	var head:Vector3=Lib.bone(pose,5)*Lib.humans.joints[5]
	check("upright head",head.y>1.48,head)
	G.stage.want=8.; G.stage.size_m=8.
	await frames(3); await shot("push")
	for q in 42: p.tick(.02,CTL)
	check("recovery",p.hum.over=="" and p.hum.ow<.02)
	p.attack(); check("punch",p.hum.over in ["punch","jab"],p.hum.over)
	for i in 3: app.ui.switch_camera(); await frames(4)
	check("view returns",G.stage.immersive==0 and not p.hum.mi.material_override.next_pass)
	G.stage.want=18.; await tap(KEY_CTRL); check("tap crouch",p.crouch)
	key(KEY_CTRL); await frames(2); await click(at,MOUSE_BUTTON_WHEEL_UP); key(KEY_CTRL,false); await frames(4)
	check("ctrl scroll zoom keeps crouch",p.crouch and G.stage.want<18.,G.stage.want)
	await tap(KEY_CTRL); check("stand",not p.crouch)
	key(KEY_CTRL); await frames(2)
	for i in 2:
		var e:=InputEventMouseButton.new(); e.button_index=MOUSE_BUTTON_WHEEL_DOWN; e.pressed=true; e.ctrl_pressed=true; e.position=at*get_window().content_scale_factor
		Input.parse_input_event(e); await frames(3)
	key(KEY_CTRL,false); await frames(3)
	check("repeated scroll keeps stand",not p.crouch and G.stage.want>18.,G.stage.want)
	var mix:=G.sfx
	mix.bird_delay=.1; mix._birds(.15,true)
	check("bird burst",mix.bird_left>2 and mix.bird_left<5 and not mix.beds.birds_loop[0].stream.loop)
	for i in 600: mix._birds(.1,true)
	check("no repeating birds",mix.bird_left==0 and mix.bird_delay>0 and not mix.beds.birds_loop[0].playing)
	mix.birds_enabled=false; mix.bird_delay=0.; mix._birds(.1,true)
	check("mute birds",mix.bird_left==0)
	mix.birds_enabled=true
	for j in 200: mix._score(.1,0,0,0,0,0)
	check("calm",mix.score_level==0 and mix.beds.mus_calm[1]>.3)
	for j in 50: mix._score(.1,1,0,0,0,0)
	check("dread",mix.score_level==1 and mix.beds.mus_dread[1]>.25)
	for j in 30: mix._score(.1,1,1,1,0,0)
	check("danger",mix.score_level==2 and mix.beds.mus_danger[1]>.32)
	for j in 20: mix._score(.1,0,0,0,0,0)
	check("linger",mix.score_level==2)
	for j in 50: mix._score(.1,0,0,0,0,0)
	check("cooldown",mix.score_level==1)
	for j in 170: mix._score(.1,0,0,0,0,0)
	check("return to calm",mix.score_level==0 and mix.beds.mus_calm[1]>.3)
	mix.impact_time=-99.; var slot:=mix.pi
	mix.at("flesh",p.x,p.z,p.l,-4.)
	check("soft impact",mix.pool[slot].volume_db<=-13.,mix.pool[slot].volume_db)
	var after:=mix.pi; mix.at("flesh",p.x,p.z,p.l,-4.)
	check("no stacked hits",mix.pi==after)
	check("bus attenuation",AudioServer.get_bus_volume_db(0)<=-4.49,AudioServer.get_bus_volume_db(0))

func t_updates()->void:
	var updater=preload("res://src/core/updater.gd").new()
	app.updater=updater; app.add_child(updater)
	TranslationServer.set_locale("zh"); app.to_menu(); await frames(6)
	check("mirror default",updater.preferred and updater.enabled)
	var now:=int(Time.get_unix_time_from_system())
	Keys.set_opt("last_update_check",now-86300)
	updater.automatic()
	check("no repeat on startup",not updater.busy and not updater.due())
	Keys.set_opt("last_update_check",now-86401)
	check("due after one day",updater.due())
	updater.configure(false,true)
	check("manual still available",not updater.due() and not find_btn(app,tr("Check for updates")).disabled)
	check("numeric versions",updater.version_number("0.10.1")>updater.version_number("0.9.9") and updater.version_number("../2")<0)
	check("bad manifest",updater.parse("garbage").is_empty())
	check("official fallback",updater.payload_urls("0.5.8",true)[1]==updater.payload_urls("0.5.8",false)[0])
	await shot("menu"); app.menu.settings(); await frames(6); await shot("settings")
	if arg("network","0")=="1":
		await updater.check()
		check("live signed check",updater.status=="Up to date",updater.status)
		var remote:=await updater.fetch(updater.MANIFESTS[1])
		if not remote.is_empty():
			var raw:String=remote[0].get_string_from_utf8()
			var info:Dictionary=updater.parse(raw)
			check("signature valid",not info.is_empty())
			if not info.is_empty():
				check("tamper rejected",updater.parse(raw.replace(info.version,"9.9.9")).is_empty())
				check("wrong payload rejected",not updater.valid("res://data/zh.txt",info))

func t_occlusion()->void:
	await start({"world":0,"weather":0.,"zpop":0.,"npcs":0})
	var p:=G.player; var st:=G.stage
	place(114.5,143.5); st.want=8.; st.size_m=8.; G.paused=true
	await frames(24)
	var wall:=MeshInstance3D.new(); var mesh:=BoxMesh.new(); mesh.size=Vector3(2.6,2.8,.09)
	wall.mesh=mesh; wall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint:=StandardMaterial3D.new(); paint.albedo_color=Color("364748"); wall.material_override=paint
	st.vp.add_child(wall)
	for mode in ["iso","third","return"]:
		wall.visible=false
		if mode=="third": app.ui.switch_camera(); st.yaw=PI; st.elevation=-.14
		if mode=="return": app.ui.switch_camera(); await frames(3); check("first person body hidden",not p.hum.visible); app.ui.switch_camera()
		await frames(12)
		G.set_process(false)
		var cam:=st.cam; var center:=Vector3(p.x,p.y+.88,p.z)
		var cover:=center.direction_to(cam.position) if mode=="third" else cam.basis.z
		var rect:=Rect2i(Vector2i(st.to_screen(center))-Vector2i(95,155),Vector2i(190,310))
		for state in ["clear","half","full"]:
			wall.visible=state!="clear"
			wall.basis=cam.basis
			wall.position=center+cover*1.5-cam.basis.y*(1.4 if state=="half" else 0.)
			p.hum.mi.material_overlay=null; await frames(4)
			var before:=await _grab()
			p.hum.mi.material_overlay=p.hum.occlusion; await frames(4)
			var after:=await _grab()
			var upper:=_diff(before,after,Rect2i(rect.position,Vector2i(190,125)))
			var change:=_diff(before,after,rect)
			check(mode+" "+state,change<.20 if state=="clear" else (change>.5 and (state!="half" or upper<.25)),[change,upper])
			await shot(mode+"_"+state)
		wall.visible=false
		var tree:=MeshInstance3D.new(); tree.mesh=Plants.tree(2,0); st.vp.add_child(tree)
		tree.position=Vector3(p.x,p.y,p.z)+Vector3(cover.x,0,cover.z).normalized()*1.65
		p.hum.mi.material_overlay=null; await frames(4)
		var plain:=await _grab()
		p.hum.mi.material_overlay=p.hum.occlusion; await frames(4)
		var tree_delta:=_diff(plain,await _grab(),rect)
		check(mode+" tree cover",tree_delta>.2,tree_delta)
		await shot(mode+"_tree"); tree.queue_free()
		G.set_process(true)
	wall.queue_free()

func _capture_loading()->void:
	for i in 400:
		await frames(1)
		if app.loading and is_instance_valid(app.load_bar) and app.load_bar.value>=20:
			await shot("loading"); return
func t_wayfinder()->void:
	TranslationServer.set_locale("zh")
	_capture_loading()
	await start({"world":0,"npcs":0,"zpop":0.},"classic",{"occ":"unemployed"})
	var p:=G.player; place(114.5,143.5); G.paused=true; await frames(24)
	check("new clock",G.cfg.day_len==25. and is_equal_approx(G.rate_min(),1440./1500.))
	app.ui.open("map"); await frames(6)
	var chart=app.ui.chart
	chart._all(); await frames(4)
	await click(chart.canvas.global_position+chart.point(Vector2(236,220)))
	await frames(4); app.ui.hud_t=1.; app.ui.shut(app.ui.wins.map); await frames(3)
	var hud=app.ui.field
	check("map click to edge",G.trails.current()=="waypoint" and hud.guide_edge and hud.guide_point.is_finite(),hud.guide_point)
	await shot("guide")
	p.known.waypoint=Vector2(p.x+4,p.z-3); G.trails.pin("waypoint"); app.ui._direction(); await frames(6)
	check("marker in scene",not hud.guide_edge and hud.guide_point.is_finite(),hud.guide_point)
	await shot("close")
	app.ui.switch_camera(); await frames(6)
	var back:=G.stage.cam.basis.z
	p.known.waypoint=Vector2(p.x+back.x*55,p.z+back.z*55); app.ui._direction(); await frames(6)
	check("behind camera",hud.guide_edge and hud.guide_point.y>app.ui.size.y*.5,hud.guide_point)
	await shot("behind")
	G.trails.pin(""); app.ui._direction(); await frames(5)
	check("marker clears",not hud.guide_point.is_finite())
	app.ui.switch_camera(); app.ui.switch_camera()
	var car=G.cars.add("car1",114.5,143.5,0,.9)
	car.key=false; car.hot=false; car.locked=false; car.eng=false; car.fuel=12.; car.batt=.9; car.parts.engine=.9; car.parts.battery=.9
	p.car=car; await tap(KEY_T); await frames(6)
	check("ignition guidance",app.ui.wins.has("car") and find_btn(app,tr("Hotwire")).disabled)
	await shot("locked")
	p.occ="burglar"; app.ui.wins.car.refresh(); await frames(7); await shot("ready")
	check("hotwire starts",await press(tr("Hotwire")))
	for q in 400: p.tick(.04,CTL)
	check("ignition ready",car.hot and G.cars.can_start(car)=="")
	G.cars.toggle(car); check("engine running",car.eng)

func t_streamcheck()->void:
	TranslationServer.set_locale("zh")
	var before:=Time.get_ticks_msec()
	await start({"world":5,"spawn_site":4,"npcs":140,"seed":7})
	var elapsed:=Time.get_ticks_msec()-before
	var p:=G.player
	var first:=G.gen.pending.size()
	print("PLAYABLE ",elapsed," ms. Pending ",first," of 2500. Nav ",G.nav.ready_cells.size()," objects ",G.g.objs.size())
	check("near first",first>2000 and not G.gen.pending.has(Vector2i(int(p.x)/32,int(p.z)/32)))
	var old:=G.start_bld
	var at:=Vector2(p.x,p.z)
	var id:int=G.trails.cases.porch.id
	var o:WObj=G.g.objs[id]; o.st.locked=false
	G.trails.pin("waypoint"); p.known.waypoint=Vector2(222,589)
	await frames(28); await shot("compact")
	check("filling",G.gen.pending.size()<first,G.gen.pending.size())
	check("save during streaming",G.save_game("early"))
	await app.load_game("early"); G=app.game; p=G.player
	check("resume queue",G.gen.pending.size()>0 and G.gen.pending.size()<first and G.start_bld==old,G.gen.pending.size())
	check("preserve changes",not G.g.objs[id].st.locked and G.trails.current()=="waypoint")
	var far:=Vector2i(G.gen.order[0])
	var count:=G.g.objs.size()
	var tree_count:=G.gen.trees.size()
	var samples:=PackedInt32Array()
	while not G.gen.pending.is_empty():
		var now:=Time.get_ticks_usec(); G.stream_nearby(); G.nav.flush(); samples.append(Time.get_ticks_usec()-now)
		if G.detail_task>=0: OS.delay_msec(2)
	samples.sort()
	print("FILL us p50=",samples[samples.size()/2]," p95=",samples[int(samples.size()*.95)]," max=",samples[-1]," batches=",samples.size())
	check("far populated",G.g.objs.size()>count+3000 and G.gen.trees.size()>tree_count+1000 and not G.gen.pending.has(far),[G.g.objs.size(),G.gen.trees.size()])
	check("no overwrite",G.g.objs.has(id) and not G.g.objs[id].st.locked and at.distance_to(Vector2(p.x,p.z))<1.)
	check("world index",G.view.gen_trees.size()==G.gen.trees.size() and G.trails.stations.size()==4 and G.trails.cases.size()==12,[G.view.gen_trees.size(),G.gen.trees.size(),G.trails.stations.keys()])

func t_helpcheck()->void:
	TranslationServer.set_locale("zh")
	await start({"world":0,"kit":0,"npcs":0,"zpop":0.},"classic",{"occ":"unemployed"})
	G.paused=true
	var p:=G.player
	place(114.5,143.5); p.yaw=0.
	var fire:=G.g.add_obj("campfire",114,144,0,0,true)
	fire.st.fuel=0.
	await frames(32)
	check("fire instructions",app.ui.best_act().t==tr("Add fuel") and str(app.ui.best_act().get("hint","")).contains(tr("Add fuel, then use matches or a lighter.")),app.ui.best_act().get("hint",""))
	await shot("fire")
	fire.st.fuel=10.; check("show ignition next",app.ui.best_act().t==tr("Light it"))
	G.g.remove_obj(fire)
	var crate:=G.g.add_obj("crate",114,144,0,0,true); crate.st.locked=true
	app.ui.hud_t=0.; await frames(6)
	check("tool hint",str(app.ui.best_act().get("hint","")).contains(tr("Needs a crowbar")),app.ui.best_act().get("hint",""))
	await shot("crate")
	G.g.remove_obj(crate)
	var door:=Grid.edge_key(114,143,0,0); G.g.set_edge(door,Grid.DOOR); G.g.rec(door).lock=true; G.g.refresh_edge(door)
	check("door hint",str(app.ui.best_act().get("hint","")).contains(tr("Needs a crowbar")),app.ui.best_act().get("hint",""))
	p.body.wound("l_arm",30,.2)
	app.ui.open("health"); await frames(8); await shot("health")
	check("smaller HUD",app.ui.field.vitals.scale.x<.9 and app.ui.hotb.scale.x<.9)

func t_motion()->void:
	await start({"world":0,"npcs":0,"zpop":0.,"weather":0.})
	var p:=G.player; G.paused=true; place(114.5,143.5); p.yaw=0.; await frames(16)
	check("no unsolicited route",not G.trails.manual_target() and not app.ui.field.tracker.visible)
	p.known.waypoint=Vector2(245.,205.); G.trails.pin("waypoint",true)
	G.trails.pin("vehicle"); app.ui._direction(); await frames(4)
	check("manual endpoint preserved",app.ui.field.guide_target==p.known.waypoint)
	G.trails.pin("")
	var input:=CTL.duplicate(); input.guided=true; input.forward=Vector2.DOWN; input.back=true; input.move=Vector2.UP
	p.vz=3.; p.tick(.016,input); check("immediate retreat",p.vz<-.1,p.vz)
	p.yaw=PI; p.tick(.016,input); check("retreat while facing away",p.vz<-.1,p.vz)
	p.swing_t=.3; p.tick(.016,input); check("retreat during swing",p.vz<-.1,p.vz)
	p.swing_t=-1.; p.vx=0.; p.vz=0.; p.yaw=0.; G.paused=false
	await tap(KEY_SPACE); G.paused=true; check("space jumps",p.jump_time>0 and p.shove<=0)
	for i in 12: p.tick(.018,CTL)
	check("airborne",p.lift>.3,p.lift); await frames(4); await shot("jump")
	for i in 44: p.tick(.02,CTL)
	check("land",p.lift==0 and p.jump_time==0)
	place(114.5,143.5); p.yaw=0.; var fence:=Grid.edge_key(114,143,0,0); G.g.set_edge(fence,Grid.LOWFENCE)
	G.paused=false; p.jump(); G.paused=true
	for i in 42: p.tick(.02,CTL)
	check("vault",p.z>144. and p.lift==0.,p.z)
	G.g.set_edge(fence,Grid.WALL); place(114.5,143.5); p.yaw=0.
	G.paused=false; p.jump(); G.paused=true; var mv:=CTL.duplicate(); mv.move=Vector2.DOWN
	for i in 45: p.tick(.02,mv)
	check("solid wall",p.z<144.)
	G.g.set_edge(fence,Grid.NONE)
	for q in G.cars.L.duplicate():
		if absf(q.z-143.5)<7: G.cars.unpark(q); G.cars.L.erase(q); q.vis.queue_free()
	var c=G.cars.add("car1",92,144.5,PI*.5,.9); c.key=true; c.locked=false; c.fuel=30; c.batt=1; c.parts={"engine":.9,"battery":.9,"tires":.9,"brakes":.9}
	p.car=c; p.rider=false; G.cars.toggle(c)
	for i in 30: G._step(.033,CTL); G.sfx.tick(.033)
	check("idle engine audible",c.eng and G.sfx.beds.engine_loop[0].playing and G.sfx.beds.engine_loop[1]>.3)
	var drive:=CTL.duplicate(); drive.thr=1.
	var peak:=0.
	for i in 90:
		G._step(1./30.,drive); G.sfx.tick(1./30.); peak=maxf(peak,absf(c.ride_y))
		if i in [29,59,89]: print("CAR ",i+1," ",c.speed_kmh()," km/h")
		if i==29: check("beats sprint by one second",c.v>5.7,c.v)
	check("suspension",peak>.002 and peak<.065,peak)
	check("drive layers",G.sfx.beds.engine_hi_loop[0].playing and G.sfx.beds.asphalt_loop[0].playing)
	var cap:=AudioEffectCapture.new(); var bus:=AudioServer.get_bus_index("Sfx")
	AudioServer.add_bus_effect(bus,cap)
	await get_tree().create_timer(.28).timeout
	var peak_audio:=0.
	for sample in cap.get_buffer(cap.get_frames_available()): peak_audio=maxf(peak_audio,maxf(absf(sample.x),absf(sample.y)))
	AudioServer.remove_bus_effect(bus,AudioServer.get_bus_effect_count(bus)-1)
	check("drive audio output",peak_audio>.001,peak_audio)
	check("handbrake",Keys.name_of("shove")!="" and p.jump_time==0)
	for name_ in ["alarm_loop","house_alarm_loop","starter","gravel_loop"]: check("sound "+name_,G.sfx.bank.has(name_))

func t_console()->void:
	TranslationServer.set_locale("zh"); await start({"world":0,"npcs":4,"weather":0.})
	await frames(15); await tap(KEY_F3); await frames(10)
	check("F3 console",app.ui.wins.has("debug") and G.paused)
	var panel=app.ui.console
	if not panel: return
	check("every item",panel.results.item_count==DB.items.size(),panel.results.item_count)
	for key in ["suture","propane","shells","ammo308","stew","animalfeed"]: check("kit "+key,DB.items.has(key))
	await shot("items")
	panel.query.text="撬棍"; panel.filter_items("撬棍"); panel.quantity.value=2
	var before:=G.player.count("crowbar"); check("button",await press("放入背包"))
	check("receive by name",G.player.count("crowbar")==before+2)
	for i in [2,3,4,5,6,1]:
		panel.jump_tab(i); await frames(5); await shot("tab"+str(i))
	check("jump day",await press("第 365 天"))
	check("day and threat",int(G.sim.day())==364 and G.outbreak.layer>=4,G.outbreak.layer)
	var tm:=G.time; await panel.simulate(60)
	check("minute stepping",G.time==tm+60)
	panel.jump_tab(0); await frames(6); await tap(KEY_F3)
	check("close while typing",not app.ui.wins.has("debug") and not G.paused)
func t_line()->void:
	TranslationServer.set_locale("zh"); await start({"world":0,"npcs":0,"weather":0.,"zpop":0.})
	G.paused=true; place(114.5,143.5)
	var g:=G.g; var p:=G.player; var sim:=G.sim
	var mill:=g.add_obj("linebench",114,144,0,0,true); mill.st.own=true
	var bakery:=g.add_obj("linebench",117,144,0,0,true); bakery.st.own=true
	var bin:=g.add_obj("linebin",116,144,0,0,true); bin.st.own=true
	var wk:=WorldSim.Industry
	check("build recipes",G.workshop.book.has("build/linebench") and G.workshop.book.has("build/linebin"))
	for i in 3: G.box_of(mill).add(Item.make("wheat"))
	check("manual batch",wk.batch(G,mill) and G.box_of(mill).count("flour")==1)
	for k in ["wire","electronics","screws","scrapmetal","sheetmetal","enginepart"]:
		for i in 8: p.give(Item.make(k))
	check("motor",wk.upgrade(G,mill) and wk.tier(mill)==2)
	check("automation",wk.upgrade(G,mill) and wk.tier(mill)==3)
	bakery.st.tier=3; bakery.st.line_job=1; mill.st.on=true; bakery.st.on=true
	var box:=G.box_of(bin)
	for i in 6: box.add(Item.make("wheat"))
	sim.power_day=-1; sim.out_till=10000
	for q in 20: wk.minute(G)
	check("no power preserves stock",box.count("wheat")==6)
	sim.power_day=1000; sim.out_till=-1
	for q in 30: wk.minute(G)
	check("shared warehouse chain",box.count("bread")==4 and box.count("wheat")==0,[box.count("bread"),box.count("wheat")])
	G.ui.pointer=Vector2(260,155); wk.panel(G,mill); await frames(8); await shot("industry"); G.ui.popup.hide()
	var coop:=g.add_obj("coop",110,143,0,0,true); coop.st={"own":true,"hens":4,"health":85.}
	p.give(Item.make("animalfeed")); G.inter._feed(coop); check("feed",coop.st.ration>0)
	G.time=0.; sim.temp=21.
	for i in 80: sim._animals()
	check("lay eggs",G.box_of(coop).count("eggs")>0,G.box_of(coop).count("eggs"))
	G.inter._eggs(coop); check("collect eggs",p.count("eggs")>0 and G.box_of(coop).count("eggs")==0)
	var plot:=g.add_obj("planter",113,143,0,0,true); plot.st={"own":true,"moist":70.}
	p.give(Item.make("seed_wheat")); G.inter._sow(plot,"wheat")
	for h in 198: plot.st.moist=60.; sim._farm()
	check("wheat grows",plot.st.stage>=4.,plot.st.stage)
	G.inter._harvest(plot); check("harvest",p.stats.harvest>0 and not plot.st.has("crop"))
	check("save production",G.save_game("line_test"))
	await app.load_game("line_test"); G=app.game
	check("restored chain",G.g.objs[mill.id].st.tier==3 and G.box_of(G.g.objs[bin.id]).count("bread")==4)
func t_village()->void:
	await start({"npcs":32,"world":1,"seed":37,"weather":0.})
	G.paused=true; var system:=G.npcs
	check("settlements",system.hubs.size()>=2,system.hubs.size())
	if system.hubs.is_empty(): return
	var hub:WObj=system.hubs[0]; var stock:=G.box_of(hub)
	stock.add(Item.make("plank",2)); stock.add(Item.make("nails",6))
	check("build barrier",system._fortify(hub,stock) and stock.count("plank")>=1)
	var a:=system.spawn(114.5,143.5,false); var b:=system.spawn(115.5,143.5,false)
	if not a or not b: check("spawn",false); return
	for npc in system.L:
		if npc!=a and npc!=b: npc.quest.peace=G.time+1440.*50
	var spot:=G.free_near(G.player.x+1,G.player.z+1)
	a.x=spot.x; a.z=spot.y; b.x=a.x+.7; b.z=a.z
	a.hunger=95; a.greed=1.; a.inv.items.clear(); b.inv.items.clear(); b.inv.add(Item.make("beans"))
	var calm:=system.vigilance(a)
	check("no raids during grace",not system._dispute(a))
	G.cfg.initial_people=90; G.time=1440.*35; G.outbreak.update()
	check("more guarded",system.vigilance(a)>calm)
	for q in 100:
		if system._dispute(a): break
	check("challenge",a.quest.get("rival",-1)==b.id,a.quest)
	if a.quest.get("rival",-1)==b.id:
		for q in 3:
			a.wait=0.; b.wait=0.; a.cd=0.; b.cd=0.; system._dispute(a); system._dispute(b)
		check("fight back",a.hp<100 and b.hp<100,[a.hp,b.hp])
		check("resource transfer",a.inv.count("beans")==1 and b.inv.count("beans")==0)
	var first:=system.L.filter(func(n): return n.quest.has("camp")).size()
	for hour in 30: system._settle_hour()
	var arrived:=system.L.filter(func(n): return n.quest.has("camp")).size()
	check("migration",arrived>first,[first,arrived])
	check("guards",system.L.any(func(n): return n.quest.get("watch",false)))
