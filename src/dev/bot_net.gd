extends "res://src/dev/bot2.gd"
## Two copies of the game play together: --test=mphost and --test=mpjoin on one computer. Chat lines are the barriers.
var N:Net
func go(t:String)->void: N.chat("#"+t)
func until(c:Callable,sec:=12.0)->bool:
	var e:=Time.get_ticks_msec()+int(sec*1000)
	while Time.get_ticks_msec()<e:
		if c.call(): return true
		await get_tree().process_frame
	return false
func step_(t:String,sec:=45.0)->bool: return await until(func(): return N.last_ch=="#"+t,sec)
func mate(): return N.mates.values()[0] if N.mates.size()>0 else null
func door()->int:
	for k in range(0,Grid.N*2): if G.g.kind(k)==Grid.DOOR and G.g.edges.has(k) and not G.g.rec(k).lock: return k
	return -1
func pick(def:String)->WObj:
	var ids:=G.g.objs.keys(); ids.sort()
	for i in ids: if G.g.objs[i].def==def: return G.g.objs[i]
	return null
func free_car(): # one with open road in front
	for c in G.cars.L: var f:=Vector2(sin(c.yaw),cos(c.yaw)); var a=Vector2(c.x,c.z)+f*(c.half().z+.6); var b=a+f*7; if c.d().get("trunk",0) and G.cars.can_pull_out(c) and G.nav.clear(a.x,a.y,b.x,b.y,0): return c
func world_sum()->String: return str(hash([G.g.en,G.g.ew,G.g.fl,G.g.objs.size()]))
func t_mphost()->void:
	N=app.net; await start({"grace":0,"zpop":0.0,"npcs":2,"weather":0.0}); clear_z(); G.god=true; var p:=G.player; p.pname="Ann"; place(120,143.5); app.open_room(); check("room opens",N.online() and not N.client())
	check("friend arrives",await until(func(): return mate()!=null and mate().ready,60)); if mate()==null: return
	check("friend's look is known",await until(func(): return mate().look.size()==5)); go(world_sum()); await step_("walk"); check("friend is where they stand",await until(func(): return Vector2(mate().x-124,mate().z-143.5).length()<.4),"%.1f %.1f"%[mate().x,mate().z]); await frames(20); await shot("host_sees")
	go("walked"); await step_("door"); check("friend's door opens here",await until(func(): return G.g.rec(door()).open)); var fr:=pick("fridge"); go("doored"); await step_("fridge"); check("friend's items arrive in the fridge",await until(func(): return G.box_of(fr).count("goldbar" if DB.items.has("goldbar") else "beans")>=7),G.box_of(fr).count("beans"))
	G.box_of(fr).items.clear(); N._chk("o%d"%fr.id); go("emptied"); await step_("built"); var i:=Grid.ci(126,146); var k:=Grid.ek(127,146,0,1); check("friend's wall, floor and crate stand here",await until(func(): return G.g.kind(k)==Grid.WALL and G.g.fl[i]==10 and G.g.objs_at(126,147,0).any(func(o): return o.def=="crate"))); check("dropped items lie here",await until(func(): return G.ground.values().any(func(b): return b.count("rope")>0)))
	var a:=G.zeds.spawn(126.2,143.5,0); a.hp=30; a.st=Zeds.IDLE; a.t=99; go("zombie"); await step_("killed"); check("friend's kill counts here",await until(func(): return not a in G.zeds.L)); check("host is not credited",G.zeds.kills==0,G.zeds.kills)
	var b:=G.zeds.spawn(mate().x+1.5,mate().z,0); b.aware=1.2; b.hp=9999; p.x=100; go("chase"); check("the dead hunt the friend",await until(func(): return b.tgt==mate() and b.st in [Zeds.PURSUE,Zeds.ATTACK],8)); await step_("bitten"); G.zeds.L.erase(b)
	var c=free_car(); c.fuel=20; c.batt=1; c.key=true; c.locked=false; for q in c.parts: c.parts[q]=.9
	var x0:=Vector2(c.x,c.z); go("car"); await step_("drove"); check("friend's car moved here, even from a tight spot",await until(func(): return Vector2(c.x,c.z).distance_to(x0)>1.0),"%.1f m"%Vector2(c.x,c.z).distance_to(x0)); check("and is free again",await until(func(): return c.drv==-1))
	G.sim.type="rain"; G.sim.cloud=.9; go("weather"); await step_("slept?"); var t0:=G.time; clear_z(); for z in G.zeds.L: z.x=300
	G.zeds.L.clear(); p.body.fatigue=70; G.sleep(null); print("host rest: ",G.sleeping," threat ",G.threat," dead nearby ",G.zeds.L.size()," pain ",p.body.pain()); await frames(60); check("one sleeper does not skip the night",G.time-t0<10,G.time-t0); go("sleep"); check("the night passes when all sleep",await until(func(): return G.time-t0>60,20),"%.0f min"%(G.time-t0)); if G.sleeping: G.wake("","")
	await until(func(): return N.last_ch!="#slept?",20); go("awake"); check("friend leaves cleanly",await until(func(): return mate()==null,20)); check("their character is kept",G.guests.has("Bea") and str(G.guests.get("Bea",{})).contains("axe")); check("and comes back",await until(func(): return mate()!=null and mate().ready,40)); await step_("done",30); check("save includes the friend",G.save_game("mptest") and G.pack().guests.has("Bea"))
	for q in ["mptest.fcs","mptest.fcs.meta"]: DirAccess.remove_absolute("user://saves/"+q)
	N.stop(); await frames(20)
func enter()->bool:
	app.join_game("127.0.0.1",{"name":"Bea","fem":true,"head":"casual","skin":Color("d2a988"),"hair":Color("8a3f22"),"occ":"farmer","traits":[]}); var ok_:=await until(func(): return N.state=="on",40); G=app.game; return ok_
func t_mpjoin()->void:
	N=app.net; await get_tree().create_timer(6).timeout; for q in 6:
		if await enter(): break
	check("joins the room",N.state=="on" and N.client()); var p:=G.player; check("own character, not the host's",p.pname=="Bea" and p.hum.female and p.count("seed_potato")>0); var w:=world_sum(); await until(func(): return N.last_ch.begins_with("#"),20); check("same world on both sides",N.last_ch=="#"+w); G.god=true; clear_z()
	place(124,143.5); await frames(30); check("host is visible",mate()!=null and mate().hum.visible and Vector2(mate().x-120,mate().z-143.5).length()<.5); await frames(20); await shot("friend_sees"); go("walk"); await step_("walked")
	var k:=door(); var dc:=Grid.cell_of(k>>1); place(dc.x+.5,dc.y+.5,dc.z); G.g.rec(k).open=false; G.toggle_door(k); go("door"); await step_("doored"); var fr:=pick("fridge"); place(fr.x+.5,fr.y+1.5)
	for q in 7: G.box_of(fr).items.append(Item.make("beans"))
	await frames(40); go("fridge"); await step_("emptied"); check("host's changes to the fridge arrive",await until(func(): return G.box_of(fr).items.is_empty()))
	place(124,143.5); await frames(30); G.g.set_edge(Grid.ek(127,146,0,1),Grid.WALL,{"open":false,"lock":false,"hp":300.0,"max":300.0,"plank":0,"curtain":0,"broken":false,"mat":1,"own":true}); G.g.fl[Grid.ci(126,146)]=10; G.g.touch(Grid.ci(126,146)); var cr:=G.g.add_obj("crate",126,147,0,0); check("new things get their own numbers",cr.id>10000000); G.drop(Item.make("rope"),125,144,0); await frames(60); go("built"); await step_("zombie")
	check("sees the host's zombie",await until(func(): return G.zeds.L.size()>0)); var a:=G.zeds.L[0]; G.zeds.hit(a,500,1,0,.5,p); check("kill is credited",G.zeds.kills==1); go("killed"); check("the body is here too",await until(func(): return G.zeds.corpses.size()>0)); await step_("chase"); G.god=false; p.body.panic=0; check("gets attacked",await until(func(): return p.body.panic>5,15),p.body.panic); G.god=true; p.body=Body.new(); go("bitten"); await step_("car")
	var c=free_car(); check("car state arrived",await until(func(): return c.key and c.fuel>15)); place(c.x+1.6,c.z); p.car=c; for q in 8: if not c.eng: G.cars.toggle(c)
	var kk:=CTL.duplicate(); kk.thr=1.0; var x0:=Vector2(c.x,c.z)
	for s in [1.0,-1.0]:
		kk.thr=s
		for q in 45:
			G._step(1.0/30.0,kk)
			if q%15==2:
				print("   v %.2f at %.2f %.2f occ %d drv %d type %s"%[c.v,c.x,c.z,c.occ.size(),c.drv,c.type])
				for e in G.cars.corners(c): if not G.nav.clear(c.x,c.z,e.x,e.y,0): print("      blocked ",e)
			await get_tree().process_frame
		if Vector2(c.x,c.z).distance_to(x0)>1.5: break
	print("   engine ",c.eng," fuel ",c.fuel); print("   drove %.1f m"%Vector2(c.x,c.z).distance_to(x0)); G.cars.leave(c); await frames(20); go("drove"); await step_("weather"); check("weather and clock follow the host",await until(func(): return G.sim.type=="rain" and absf(G.time-N.htime)<4),"%s %.1f"%[G.sim.type,G.time-N.htime]); go("slept?"); await step_("sleep"); p.body.fatigue=70; var t0:=G.time; G.sleep(null); print("guest rest: ",G.sleeping," threat ",G.threat," dead nearby ",G.zeds.L.size()," pain ",p.body.pain()); check("time jumps here as well",await until(func(): return G.time-t0>50,20),"%.0f min"%(G.time-t0)); if G.sleeping: G.wake("","")
	go("up"); await step_("awake"); p.inv.add(Item.make("axe")); await frames(10); app.to_menu(); await get_tree().create_timer(1.5).timeout; check("leaves to the menu",N.state=="off" and app.game==null); check("rejoins",await enter()); check("with the same belongings",G.player.count("axe")>0); go("done"); await get_tree().create_timer(4).timeout
# ---- second round: three people, one name twice, death, a passenger, the host closing the room ----
func t_mphost2()->void:
	N=app.net; await start({"grace":0,"zpop":0.0,"npcs":1,"weather":0.0,"infect":0}); clear_z(); G.god=true; var p:=G.player; p.pname="Ann"; app.open_room(); check("two friends arrive",await until(func(): return N.mates.size()==2 and N.mates.values().all(func(m): return m.ready),75)); await frames(60)
	var c=free_car(); c.fuel=20; c.batt=1; c.key=true; c.locked=false
	for q in c.parts: c.parts[q]=.9
	await frames(60); place(c.x+1.6,c.z); p.car=c; await frames(20); go("ride"); check("friend sits in the car",await until(func(): return N.mates.values().any(func(m): return m.car==c.id and m.rider),20)); var x0:=Vector2(c.x,c.z); c.eng=true; var kk:=CTL.duplicate()
	for s in [1.0,-1.0]:
		kk.thr=s
		for q in 60: G._step(1.0/30.0,kk); await get_tree().process_frame
		if Vector2(c.x,c.z).distance_to(x0)>2: break
	kk.thr=0.0; kk.brake=true
	for q in 60: G._step(1.0/30.0,kk)
	check("the passenger travels along",Vector2(c.x,c.z).distance_to(x0)>1 and await until(func(): return N.mates.values().any(func(m): return Vector2(m.x-c.x,m.z-c.z).length()<1.5),5),"%.1f m"%Vector2(c.x,c.z).distance_to(x0)); G.cars.leave(c); await frames(20); go("stop"); await step_("dead"); check("a dead friend leaves a body with their things",await until(func(): return G.zeds.corpses.any(func(b): return b.box.name=="Bea" and b.box.items.size()>0))); check("and is not kept as alive",not G.guests.has("Bea")); check("then plays on as someone new",await until(func(): return N.mates.values().all(func(m): return not m.dead),20)); await frames(40)
	N.peer.set_target_peer(0); N.peer.put_packet(PackedByteArray([1,9,9,9,9,4,4])); N.peer.put_packet(PackedByteArray([0,1,2])); await frames(30); check("garbage packets are ignored",N.mates.size()==2); go("bye"); await get_tree().create_timer(1.0).timeout; N.stop(); await frames(30); check("alone again, still playing",app.game!=null and not G.online() and G.player.alive())
func sheet2(n:String)->Dictionary: return {"name":n,"fem":true,"head":"casual","skin":Color("d2a988"),"hair":Color("8a3f22"),"occ":"farmer","traits":[]}
func t_mpjoin2()->void: # Bea
	N=app.net; N.look_for_rooms()
	var found:=await until(func(): return N.rooms.values().any(func(r): return r[1]==Net.PORT and r[0]=="Ann"),40)
	check("finds the room on the network",found,N.rooms.values()); N.stop_looking()
	if not found: return
	for q in 6:
		if await enter(): break
	if not N.online() or app.game==null: check("guest online",false); return
	var p:=G.player
	if not await step_("ride") or not N.online() or app.game==null: check("driver ready",false); return
	var c=null
	for q in G.cars.L: if q.drv==0: c=q
	check("sees who drives",c!=null)
	if c: place(c.x+1.7,c.z); await frames(10); var A:=G.inter.car(c); check("is offered a ride",A.size()==1 and A[0].on); A[0].f.call()
	var ge:=WObj.new(); ge.id=G.g.next_obj; G.g.next_obj+=1; ge.def="generator"; ge.x=126; ge.y=143; ge.st={"own":true,"fuel":7.5,"on":false}; G.g.put(ge)
	if not await step_("stop") or not N.online() or app.game==null: check("driver stopped",false); return
	if p.car: G.cars.leave(p.car)
	check("gets out",p.car==null); G.god=false; p.body.cause="test"; p.body.hp=0; G.die(); await frames(20); go("dead"); await frames(90); check("can start over",app.ui.over!=null); app.ui._again(); await frames(30); check("fresh and alive",G.player.alive() and G.player.body.hp>50 and G.player.inv.items.size()>0 and app.ui.over==null); G.god=true
	await step_("bye"); check("returns to the menu when the host closes",await until(func(): return N.state=="off" and app.game==null and app.menu!=null,15))
func t_mpjoin3()->void: # first tries the name that is taken
	N=app.net; await get_tree().create_timer(9).timeout; app.join_game("127.0.0.1",sheet2("Ann")); check("a taken name is refused",await until(func(): return N.state=="off",20)); await frames(20)
	for q in 6: app.join_game("127.0.0.1",sheet2("Cy")); if await until(func(): return N.state=="on",30): break
	G=app.game; G.god=true; var gen=null; check("third player sees both",await until(func(): return N.mates.size()==2 and N.mates.values().all(func(m): return m.look.size()==5),30)); await until(func(): return new_gen()!=null,30); gen=new_gen(); check("things a friend places keep their state",gen!=null and is_equal_approx(float(gen.st.get("fuel",0)),7.5)); await step_("bye",60); check("room closes for everyone",await until(func(): return N.state=="off",15))
func new_gen():
	for o in G.g.objs.values(): if o.def=="generator" and o.id>10000000: return o
	return null
func inside(c:Control)->bool: return c!=null and Rect2(Vector2(-1,-1),get_viewport().get_visible_rect().size+Vector2(2,2)).encloses(c.get_global_rect())
func t_mpui()->void: # the way a player gets there: by clicking
	N=app.net; TranslationServer.set_locale("en"); app.to_menu(); await frames(5); check("menu: Multiplayer",await press("Multiplayer")); await frames(5); check("page fits the screen",inside(app.menu.root.get_child(-1)),app.menu.root.get_child(-1).get_global_rect())
	check("empty address is refused",await press("Join") and app.menu.mode=="" and N.state=="off"); check("host with a new game",await press("With a new game") and await press("Classic") and await press("Create character") and await press("Begin")); check("room opens by itself",await until(func(): return N.online(),40)); G=app.game; await frames(30)
	await tap(KEY_ESCAPE); await frames(5); var w=app.ui.wins.get("pause"); check("Esc does not stop time in a room",w!=null and not G.paused); check("pause window fits",inside(w),w.get_global_rect() if w else null); check("address is shown",Net.addresses().size()>0,Net.addresses().size())
	check("room can be closed",await press("Close the room") and N.state=="off" and app.game!=null); await frames(5); check("and opened again",await press("Open to friends") and N.online()); await frames(5); await tap(KEY_ESCAPE); await tap(KEY_ENTER); await frames(4); check("Enter opens chat",app.ui.typing()); for c in "hi": var e:=InputEventKey.new(); e.keycode=c.to_upper().unicode_at(0) as Key; e.unicode=c.unicode_at(0); e.pressed=true; Input.parse_input_event(e); await frames(2)
	key(KEY_ENTER); await frames(5); check("and sends",not app.ui.typing()); await tap(KEY_ESCAPE); await frames(5); check("save and quit closes the room",await press("Save and quit to menu") and N.state=="off" and app.game==null); await frames(5)
	check("latest save can be hosted",await press("Multiplayer") and await press("With my latest save")); check("room opens from a save",await until(func(): return N.online(),40)); for s in Menu.saves(): if s[1].get_value("m","name","")=="Alex Moran": DirAccess.remove_absolute(Game.save_path(s[0])); DirAccess.remove_absolute(Game.save_path(s[0])+".meta")

func t_invites()->void:
	N=app.net; var count:=0
	for v in ["127.0.0.1","192.168.2.6","10.88.42.1","100.96.58.62","172.16.0.7","203.0.113.4"]:
		for port in [1,27015,27019,65535]:
			var text:=Net.Invite.code(v,port)
			if Net.Invite.endpoint(text.to_lower())=="%s:%d"%[v,port] and Net.Invite.decode(text.left(-1)+("2" if text.right(1)!="2" else "3"))=="": count+=1
	check("24 round trips and 24 mistyped codes",count==24,count)
	check("bad addresses stay local",Net.Invite.endpoint("FC-OOPS-NOPE-1234").is_empty() and Net.Invite.endpoint("192.168.1.8:0").is_empty() and Net.Invite.endpoint("127.0.0.1:99999").is_empty() and Net.Invite.endpoint("").is_empty())
	print("Network classes only: ",Net.Invite.adapters().map(func(a): return a[1]))
	app.to_menu(); await frames(20); await shot("title")
	app.menu.multi(); await frames(12); await shot("lobby")
	check("lobby fits",inside(app.menu.root.get_child(-1)),app.menu.root.get_child(-1).get_global_rect())
	app.menu._guide(); await frames(8); await shot("network_guide")
	check("guide fits",inside(app.menu.root.get_child(-1)))
	app.menu.multi(); await frames(6); app.menu._to("FC-OOPS-NOPE-1234"); await frames(6)
	check("bad code returns to lobby",N.state=="off" and not app.menu.join_error.is_empty())
	app.menu._to("127.0.0.1:27878"); await frames(5); var gen:=N.epoch
	N.stop(); app.menu.multi(); N._fail("stale",gen); await frames(5)
	check("old connection callbacks ignored",N.state=="off" and app.menu.join_error!="stale")
	app.net.stop_looking()
	await start({"zpop":0.0,"npcs":0}); var total:=G.g.edge_changed.get_connections().size()
	for i in 3:
		var e:=N.host(G,27119+i); check("custom port used",e=="" and N.active_port==27119+i)
		if i==0:
			ui_invite_fixture(); await frames(8); await shot("invites"); check("invite picker fits",inside(app.ui.wins.invite)); app.ui.shut(app.ui.wins.invite)
		N.stop()
	check("repeated hosting releases connections",G.g.edge_changed.get_connections().size()==total and N.wan=="" and N.rooms.is_empty() and N.peer==null)

func ui_invite_fixture()->void:
	# Documentation addresses only. Never put a real network address in a screenshot.
	N.host_addresses=[["192.168.1.20","Local network",0],["100.96.58.62","Tailscale",2]]
	app.ui.invite()
func t_codehost()->void:
	N=app.net; await start({"zpop":0.0,"npcs":0}); G.player.pname="River"; G.god=true
	check("host alternate port",N.host(G,27914)=="")
	check("joins by code",await until(func(): return mate()!=null and mate().ready,40))
	if mate()==null: return
	check("duplicate name becomes distinct",mate().name=="River 2",mate().name)
	var profile:String=mate().save_key
	var box:WObj=G.trails.cases.porch
	check("guest opens actual supply site",await until(func(): return not box.st.locked,30))
	check("one screwdriver leaves the case",await until(func(): return box.cont.count("screwdriver")==0,18))
	await step_("first")
	check("guest saved first inventory",await until(func(): return mate()==null and G.guests.has(profile),25))
	check("reconnected profile",await until(func(): return mate()!=null and mate().ready and mate().save_key==profile,35))
	await step_("second"); go("done")
	await get_tree().create_timer(.75).timeout; N.stop()
func t_codejoin()->void:
	N=app.net; app.to_menu(); app.menu.multi()
	var expected:=func(r): return r[1]==27914
	check("discover host on loopback",await until(func(): return N.rooms.values().any(expected),30))
	if not N.rooms.values().any(expected): return
	var r:Array=N.rooms.values().filter(expected)[0]; check("discovery advertises real port",r[1]==27914)
	var code:=Net.Invite.code(r[5],r[1]); app.menu.room_name.text="River"; app.menu._to(code)
	check("paste joins without creator",await until(func(): return N.online(),35))
	if not N.online(): return
	G=app.game; G.god=true
	check("agreed on display name",G.player.pname=="River 2" and N.me=="River 2")
	var o:WObj=G.trails.cases.porch
	place(o.x+.5,o.y+.5,o.l); await get_tree().create_timer(.6).timeout
	G.trails.begin(o,true)
	check("network seal opens",await until(func(): return not o.st.locked and app.ui.wins.has("loot"),16))
	var tool:Item=null
	for i in o.cont.items:
		if i.id=="screwdriver": tool=i; break
	if tool:
		N.withdraw(o,tool,false); N.withdraw(o,tool,false)
	check("duplicate requests award one item",await until(func(): return N.waiting_claims.is_empty() and G.player.count("screwdriver")==1 and o.cont.count("screwdriver")==0,9))
	G.player.known.notes.append([150,140,"River",1])
	G.player.inv.add(Item.make("axe")); go("first"); await frames(20); app.to_menu()
	await get_tree().create_timer(1.2).timeout
	app.menu.multi(); app.menu.room_name.text="Lake"; app.menu._to(code)
	check("paste reconnect",await until(func(): return N.online(),35))
	if not N.online(): return
	G=app.game
	check("profile survives nickname change",G.player.pname=="Lake" and G.player.count("axe")>=1)
	check("private notes survive reconnection",G.player.known.notes.any(func(m): return m[2]=="River"))
	check("claimed supplies remain claimed",G.player.count("screwdriver")==1 and G.trails.cases.porch.cont.count("screwdriver")==0)
	go("second"); await step_("done")
	check("host exit cleans up",await until(func(): return N.state=="off" and app.game==null,12))

func t_largehost()->void:
	N=app.net
	var unified:=arg("world","1")=="5"
	await start({"world":5 if unified else 1,"zpop":.5,"npcs":180 if unified else 0,"seed":54,"weather":0.,"grace":3})
	G.god=true; G.player.pname="Host"
	var point:=G.free_near(1000.,1420.) if unified else G.free_near(501.,512.); place(point.x,point.y)
	var box:WObj=G.trails.cases.porch; G.trails.unseal(box,true)
	box.cont.items.clear(); box.cont.add(Item.make("nails",16))
	G.time=4300.; G.outbreak.update()
	check("host world extent",Grid.W==(1600 if unified else 640) and G.player.x>400. and G.player.z>400.,point)
	check("start large room",N.host(G,27921)=="")
	if not await until(func(): return mate()!=null and mate().ready,120):
		check("guest joined",false); return
	check("guest positioned near far corner",await until(func(): return mate().x>400. and mate().z>400.,9),[mate().x,mate().z])
	G.time=4320.; G.outbreak.update()
	G.zeds.nid=71003
	var far:=G.zeds.spawn(point.x+5.4,point.y+1.2,0)
	far.st=Zeds.IDLE; far.t=360.
	go("far")
	check("large actor id and far coordinates received",await step_("largeok",16))
	check("one nail removed through host",await until(func(): return box.cont.count("nails")==15,18),box.cont.count("nails"))
	check("guest inventory arrives on host",await until(func(): return G.guests.has(mate().save_key) and G.guests[mate().save_key].known.get("recipe","")=="nailbat",9))
	go("done"); await get_tree().create_timer(1.0).timeout; N.stop()
func t_largejoin()->void:
	var unified:=arg("world","1")=="5"
	N=app.net; app.to_menu(); app.menu.multi()
	var correct:=func(r): return r[1]==27921
	if not await until(func(): return N.rooms.values().any(correct),120):
		check("large room listing",false); return
	var room:Array=N.rooms.values().filter(correct)[0]
	app.menu._to(Net.Invite.code(room[5],room[1]))
	check("guest receives large snapshot",await until(func(): return N.online(),95))
	if not N.online(): return
	G=app.game; G.god=true
	check("dimensions and districts match host",Grid.W==(1600 if unified else 640) and G.cfg.world==(5 if unified else 1) and G.gen.districts.size()==(24 if unified else 6))
	if unified: check("residents and bulletin arrive",G.npcs.L.size()==180 and G.outbreak.last_report>=7,[G.npcs.L.size(),G.outbreak.last_report])
	check("guest starts beyond classic map",G.player.x>(780 if unified else 400) and G.player.z>(1350 if unified else 400),[G.player.x,G.player.z])
	await step_("far",30.)
	check("extended enemy id and coordinates",await until(func(): return G.zeds.L.any(func(a): return a.id==71003 and a.x>(780 if unified else 400) and a.z>(1350 if unified else 400)),12.))
	check("global outbreak clock",await until(func(): return G.time>=4320 and not G.outbreak.safe(),9.),[G.time,G.outbreak.layer])
	go("largeok")
	var box:WObj=G.trails.cases.porch
	place(box.x+.5,box.y+.5,box.l)
	var p:=G.player
	# A quick guest may roll carpenter and start with twenty nails. Record it,
	# then arrange the same one-short fixture for every profession.
	print("guest profession ",p.occ," kit nails ",p.count("nails"))
	for bag in p.carried():
		for it in bag.items.duplicate():
			if it.id=="nails": bag.take(it)
	p.give(Item.make("nails",9)); p.give(Item.make("ballbat")); p.give(Item.make("hammer"))
	G.workshop.pin("nailbat")
	await get_tree().create_timer(.8).timeout
	var count0:=p.count("nails")
	check("nine nails before withdrawal",count0==9,count0)
	app.ui.open_box(box.cont,G.trails.title("porch"),box)
	check("recipe shopping asks for one nail",G.workshop.shopping("nailbat",box.cont).get("nails",0)==1)
	app.ui._collect(box.cont)
	check("exact host split",await until(func(): return p.count("nails")==count0+1 and box.cont.count("nails")==15,12.),[p.count("nails"),box.cont.count("nails")])
	N.save_me(); check("server acknowledges",await step_("done",20))
	check("room exits cleanly",await until(func(): return N.state=="off" and app.game==null,10.))

func t_wshost()->void:
	N=app.net; await start({"world":int(arg("world","0")),"npcs":8,"zpop":0.})
	var error:=N.host(G,27015,true)
	check("loopback room",error=="" and N.web_room and N.test_local,error)
	if error!="": return
	N.access="00112233445566778899aabbccddeeff"
	print("HOST LISTENING")
	check("WebSocket world ready",await until(func(): return mate()!=null and mate().ready,60.))
	if mate()!=null:
		check("guest chat",await step_("arrived",15.))
		check("host RTT live",await until(func(): return N.latency().worst>0,7),N.latency().text)
		await frames(20); await shot("host_ping")
		var label:Label=app.ui.field.phase
		check("countdown uncut",not label.clip_text and label.size.x>=label.get_combined_minimum_size().x-.5,[label.text,label.size.x])
		G.sim.type="storm"; G.sim.temp=-17.; app.ui.hud_t=0.; await frames(6)
		check("weather separate",label.get_global_rect().end.x<=app.ui.weather.get_global_rect().position.x and app.ui.weather.get_global_rect().end.x<=app.ui.size.x)
		await shot("host_cold")
		check("spawn by host",Vector2(G.player.x-mate().x,G.player.z-mate().z).length()<5 and mate().l==G.player.l,[G.player.x,G.player.z,mate().x,mate().z])
		app.ui.open("map"); app.ui.chart._centre(); await frames(12); await shot("teammates"); app.ui.shut(app.ui.wins.map)
		go("confirmed"); await get_tree().create_timer(1.4).timeout
	N.stop()
func t_wsjoin()->void:
	N=app.net; await get_tree().create_timer(float(arg("delay","6"))).timeout
	var link:="ws://127.0.0.1:27017#00112233445566778899aabbccddeeff"
	var probe:=await N.probe(link)
	check("live room test",probe.begins_with("房间已连接"),probe)
	if not probe.begins_with("房间已连接"): return
	app.join_game(link,{"name":"Bea","fem":true,"head":"casual","skin":Color("d2a988"),"hair":Color("8a3f22"),"occ":"farmer","traits":[]})
	var ok_:=await until(func(): return N.state=="on",50.)
	check("guest received world",ok_,N.state)
	if ok_:
		go("arrived")
		check("guest RTT live",await until(func(): return N.latency().worst>0,7),N.latency().text)
		check("host chat",await step_("confirmed",15.))
		var actual:int=N.mates[0].ping
		N.mates[0].ping=360; check("limit inclusive",not N.latency().late)
		N.mates[0].ping=361; check("warn above limit",N.latency().late)
		N.mates[0].ping=actual
	N.stop()
func t_remoteui()->void:
	TranslationServer.set_locale("zh"); app.to_menu(); await frames(4); app.menu.multi(); await frames(7)
	await shot("multi")
	check("remote guide",await press("网络检测与安装")); await frames(6)
	await shot("guide")
	var status:String=app.net.funnel.detect()
	check("network status",status!="",status)
	check("link parser",Net.Invite.endpoint("wss://example.test.ts.net:8443#00112233445566778899aabbccddeeff")!="")
	check("no public exposure",not app.net.funnel.active())

func t_beds()->void:
	TranslationServer.set_locale("zh")
	await start({"world":0,"npcs":0,"weather":0.,"zpop":0.})
	G.paused=true
	var p:=G.player; var bed:=obj("bed_single")
	check("sleep site",bed!=null and _beside(bed))
	if not bed: return
	var id:=bed.id
	G.threat=0; p.body.fatigue=60; G.sleep(bed)
	check("sleep registers",G.sleeping and G.rest_site()==bed and p.known.rest_site==bed.id)
	G.wake("",""); await frames(8)
	app.ui.open("map"); app.ui.chart._switch(2); await frames(6)
	check("map entry",app.ui.chart.rows.has("rest"))
	await shot("bed_map"); app.ui.shut(app.ui.wins.map)
	check("save bed",G.save_game("bedtrial"))
	await app.load_game("bedtrial"); G=app.game; G.paused=true; p=G.player; bed=G.g.objs[id]
	check("load bed",G.rest_site()==bed)
	place(114.5,143.5)
	G.die(); await frames(5)
	check("single player respawn",find_btn(app,tr("Respawn at bed"))!=null)
	app.ui._again(); await frames(6)
	check("respawn at bed",not G.over and G.player.can_touch(bed,3.3) and G.rest_site()==bed and G.nav.star.has_point(Grid.ci(int(G.player.x),int(G.player.z),G.player.l)),[G.player.x,G.player.z])
	G.g.remove_obj(bed)
	check("removed bed invalid",G.rest_site()==null)
	G.respawn(Net.sheet(G.player)); check("fallback walkable",G.nav.star.has_point(Grid.ci(int(G.player.x),int(G.player.z),0)))
	G.cfg.permadeath=1
	var tent:=obj("tent")
	if tent and _beside(tent): G.set_rest(tent)
	check("permadeath respected",not G.player.known.has("rest_site"))
