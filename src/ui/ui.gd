class_name UI extends Control
## In-game interface and input: HUD, windows, context menus, build cursor, debug overlay.
const MOOD:={"hunger":["Peckish","Hungry","Very Hungry","Starving"],"fed":["Well Fed","","",""],"thirst":["Slightly Thirsty","Thirsty","Parched","Dying of Thirst"],"tired":["Drowsy","Tired","Very Tired","Ridiculously Tired"],"exhausted":["Moderate Exertion","High Exertion","Excessive Exertion","Exhausted"],"bleeding":["Minor Bleeding","Bleeding","Severe Bleeding","Massive Blood Loss"],"pain":["Minor Pain","Pain","Severe Pain","Agony"],"sick":["Queasy","Nauseous","Sick","Fever"],"cold":["Chilly","Cold","Freezing","Hypothermic"],"hot":["Warm","Hot","Overheating","Heatstroke"],"wet":["Damp","Wet","Soaked","Drenched"],"panic":["Slight Panic","Panic","Strong Panic","Extreme Panic"],"stress":["Anxious","Agitated","Stressed","Nervous Wreck"],"bored":["Getting Bored","Bored","Very Bored","Extremely Bored"],"sad":["Feeling Down","Sad","Depressed","Hopeless"],"hurt":["Discomfort","Injured","Serious Injuries","Critical Injuries"],"dirty":["Grimy","Dirty","Filthy","Putrid"]}
const TIP:={"hunger":"Eat something. Wounds heal slowly when hungry.","fed":"Healing quickly.","thirst":"Drink water. Dehydration kills in hours.","tired":"Sleep in a bed. Everything takes longer.","exhausted":"Rest to recover stamina. Weak swings, slow legs.","bleeding":"Bandage your wounds in the Health panel.","pain":"Slower and clumsier. Painkillers help.","sick":"Rest and antibiotics. Infected wounds or bad food cause this.","cold":"Find shelter, dry off, wear warmer clothes, or stand by a fire.","hot":"Take off layers, drink, find shade.","wet":"Wet clothes stop insulating.","panic":"You see less and miss more.","stress":"Read, rest, or smoke. Hurts morale.","bored":"Go outside, read, talk to someone.","sad":"Good food, company and comfort lift morale.","hurt":"Your body needs time, food and clean dressings.","dirty":"Dirt infects wounds. Wash with water and soap."}
var G:Game
var app
var pointer:=Vector2.ZERO
var pointer_live:=false
func facing_input()->Vector2:
	if not pointer_live or G.stage.immersive or not wins.is_empty() or popup.visible or app.menu or G.build or G.sleeping or typing(): return Vector2.INF
	var hovered:=get_viewport().gui_get_hovered_control()
	if (hovered and hovered!=self) or not Rect2(Vector2.ZERO,size).has_point(pointer): return Vector2.INF
	var p:=G.player
	# Origin stays fixed while the follow camera catches up to a moving player.
	var anchor:=Vector3(p.x,p.y,p.z) if aiming else G.stage.target
	var stick:=pointer-G.stage.to_screen(anchor)
	if stick.length()<clampf(size.y*.027,14.,32.): return Vector2.ZERO
	# Project using the camera's horizontal axes, independent of ground slope.
	var right:=G.stage.cam.basis.x
	var dir:=right*stick.x+right.cross(Vector3.UP)*stick.y/maxf(.2,sin(G.stage.pitch))
	return Vector2(dir.x,dir.z).normalized()*clampf(stick.length()/(size.y*.18),.25,1.)
var pointer_held:=false
var nearby_signature:=""
var hot_index:=-1
var ctrl_held:=false
var ctrl_chord:=false
var aiming:=false; var rmb:=-1.0
var wins:={}
var sel:Item=null
var loot_box:ItemBox=null; var loot_name:=""; var loot_obj=null
var hud:=Control.new(); var layer:=Control.new(); var msgs:=VBoxContainer.new(); var moods:=VBoxContainer.new(); var clock:Label; var weather:Label; var prog:ProgressBar; var progl:Label; var hotb:=HBoxContainer.new(); var hint:Label; var dash:Label; var spd:=HBoxContainer.new(); var popup:PopupMenu; var popf:=[]
var black:ColorRect; var over:Control; var dbg:=false; var dbgl:Label; var draw_dbg:=Control.new()
const Bench=preload("res://src/ui/workbench.gd")
var bench:Bench
var wanted:={}
var bubs:=[]; var t_ref:=0.0; var hover=null; var hov_t:=0.0; var search:=""; var catf:=""; var cgroup:="Weapons"; var ctext:=""; var bgroup:="Structure"; var ghost_a:=[]; var chart; var tips:={}; var trade=null; var hud_t:=0.0; var density:=false; var mood_sig:="-"; var hot_sig:=""; var hotl:Label
func setup(g:Game,a)->UI:
	G=g; app=a; bench=Bench.new(self); set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter=MOUSE_FILTER_IGNORE; theme=Kit.init_theme(); texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	for c in [draw_dbg,hud,layer]: c.set_anchors_and_offsets_preset(PRESET_FULL_RECT); c.mouse_filter=MOUSE_FILTER_IGNORE; add_child(c)
	resized.connect(_layout_changed); draw_dbg.draw.connect(_draw_debug); _hud(); _cues(); popup=PopupMenu.new(); popup.theme=theme; popup.id_pressed.connect(func(i): if popf[i].is_valid(): popf[i].call()); add_child(popup); return self
func _layout_changed()->void:
	if not G or not G.player: return
	for name_ in wins:
		var w:Win=wins[name_]
		if name_ in ["inv","loot"]:
			w.position=Vector2(98 if name_=="inv" else size.x-410,138)
			w.refresh()
		else: w._fit.call_deferred()
func typing()->bool: var f:=get_viewport().gui_get_focus_owner(); return f is LineEdit
# ---- HUD ------------------------------------------------------------------------------------------------------------
var field
var targeting
func _hud()->void:
	targeting=preload("res://src/ui/aim.gd").new(); hud.add_child(targeting); targeting.start(G,self)
	field=preload("res://src/ui/field_hud.gd").new(); hud.add_child(field); field.mount(self)
	moods.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT); moods.grow_horizontal=GROW_DIRECTION_BEGIN; moods.offset_top=300; moods.offset_right=-16; moods.add_theme_constant_override("separation",4); hud.add_child(moods)
	msgs.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT); msgs.grow_vertical=GROW_DIRECTION_BEGIN; msgs.offset_left=16; msgs.offset_bottom=-22; msgs.mouse_filter=MOUSE_FILTER_IGNORE; hud.add_child(msgs)
	hotb.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM); hotb.grow_horizontal=GROW_DIRECTION_BOTH; hotb.grow_vertical=GROW_DIRECTION_BEGIN; hotb.offset_bottom=-10; hotb.add_theme_constant_override("separation",5); hud.add_child(hotb)
	field.compact(hotb,Vector2(.5,1)); field.compact(msgs,Vector2.DOWN); field.compact(moods,Vector2.RIGHT)
	prog=ProgressBar.new(); prog.show_percentage=false; prog.custom_minimum_size=Vector2(190,10); progl=Kit.label("",13); _ol(progl); progl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; var pv:=Kit.vbox([progl,prog],2); pv.name="prog"; pv.set_anchors_and_offsets_preset(PRESET_CENTER); pv.grow_horizontal=GROW_DIRECTION_BOTH; pv.offset_top=70; pv.mouse_filter=MOUSE_FILTER_IGNORE; hud.add_child(pv)
	hint=Kit.label("",13,Color("fff0c0")); _ol(hint); hint.mouse_filter=MOUSE_FILTER_IGNORE; hud.add_child(hint)
	dash=Kit.label("",15,Color("d8d0b0")); var dp:=PanelContainer.new(); dp.name="dash"; dp.add_child(dash); dp.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM); dp.grow_horizontal=GROW_DIRECTION_BOTH; dp.grow_vertical=GROW_DIRECTION_BEGIN; dp.offset_bottom=-78; hud.add_child(dp)
	dbgl=Kit.label("",11,Color("a8d0a0")); dbgl.position=Vector2(62,10); dbgl.add_theme_color_override("font_shadow_color",Color.BLACK); dbgl.mouse_filter=MOUSE_FILTER_IGNORE; hud.add_child(dbgl)
	black=ColorRect.new(); black.color=Color(0,0,0,0); black.set_anchors_and_offsets_preset(PRESET_FULL_RECT); black.mouse_filter=MOUSE_FILTER_IGNORE; add_child(black)
func _ol(l:Label)->void: l.add_theme_color_override("font_outline_color",Color(0,0,0,.95)); l.add_theme_constant_override("outline_size",5)
func message(t:String,k:="")->void:
	var l:=Kit.label(t,14,{"good":Color("b4dc88"),"bad":Color("ff8a74"),"warn":Color("ffcf70"),"radio":Color("a8dcf0")}.get(k,Color("f4f0e4"))); _ol(l); l.mouse_filter=MOUSE_FILTER_IGNORE; l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x=clampf(size.x*.30,300,420); msgs.add_child(l)
	if msgs.get_child_count()>4: msgs.get_child(0).free()
	var tw:=create_tween(); tw.tween_interval(6.5 if k!="radio" else 11.0); tw.tween_property(l,"modulate:a",0.0,1.2); tw.tween_callback(l.queue_free)
func bubble(n,t:String)->void:
	var l:=Kit.label(t,14,Color("fff8dc")); _ol(l); l.mouse_filter=MOUSE_FILTER_IGNORE; hud.add_child(l); bubs.append([l,n,G.real+4.5])
func set_speed(s:int)->void:
	if G.over: return
	if G.online(): message(tr("Time runs the same for everyone in a room."),"warn"); return
	if s==0: G.paused=not G.paused
	else: G.paused=false; G.speed=s
func sleep_fade(on:bool)->void: create_tween().tween_property(black,"color:a",.90 if on else 0.0,1.0)
func _process(dt:float)->void:
	if G==null or G.player==null: return
	var p:=G.player; hud_t-=dt
	if rmb>=0:
		rmb+=dt
		if rmb>.16 and G.build==null: aiming=true
	if G.stage.immersive:
		var grab:=wins.is_empty() and app.menu==null and not popup.visible and not G.paused and not G.over and get_window().has_focus()
		if not app._placed(): Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if grab else Input.MOUSE_MODE_VISIBLE
		if grab: pointer=size*.5
	var m:=pointer; p.aim_at=targeting.solve(m) if aiming or p.swing_t>=0 else G.stage.ground_at(m,p.y)
	if G.stage.immersive:
		p.aim_at=Vector3(p.x,p.y,p.z)-G.stage.cam.basis.z*20.
	targeting.tick()
	if rmb>=0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT): aiming=false; rmb=-1
	if hud_t<=0:
		hud_t=.12; _hud_slow(m); _keybar(); cue=best_act(); cuek.text=Keys.name_of("interact")
		if not cue.is_empty():
			var extra:=str(cue.get("hint",""))
			if cuet.text!=cue.t or cue_detail.text!=extra:
				cuet.text=cue.t; cue_detail.text=extra; cue_detail.visible=extra!=""; cuep.reset_size()
	_cue_tick()
	var pv:Control=hud.get_node("prog"); pv.visible=p.act!=null
	if p.act: prog.max_value=p.act.len; prog.value=p.act.t; progl.text=p.act.label
	for b in bubs.duplicate():
		if G.real>b[2] or not b[1].alive() or not is_instance_valid(b[1].hum): b[0].queue_free(); bubs.erase(b); continue
		b[0].position=G.stage.to_screen(Vector3(b[1].x,b[1].y+2.25,b[1].z))-Vector2(b[0].size.x*.5,62 if cuep.visible else 12); b[0].visible=b[1].hum.fade<.6 and wins.is_empty()
	if G.build: _ghost()
	elif G.view_fx.ghost.visible: G.view_fx.ghost.visible=false
	if dbg or density: draw_dbg.queue_redraw()
	if G.sleeping: progl.text=tr("Sleeping...") if not G.online() or G.net.all_asleep() else tr("Resting. The night passes once everyone is asleep."); pv.visible=true; prog.max_value=100; prog.value=100-p.body.fatigue
func _hud_slow(m:Vector2)->void:
	var p:=G.player; var s:=G.sim; var h:=s.hour(); var w:=p.tool("watch")!=null or p.inv.count("watch")>0
	field.update_field(G)
	if chart and wins.has("map"): chart.refresh()
	_direction()
	var minutes:=posmod(floori(G.time)+480,1440)
	clock.text="%02d:%02d"%[minutes/60,minutes%60] if w else tr("Night" if h<5 or h>=21 else ("Dawn" if h<7.5 else ("Morning" if h<11.5 else ("Midday" if h<14 else ("Afternoon" if h<18 else "Evening")))))
	weather.text="%s %d°C"%[tr(s.type.capitalize()),roundi(s.temp)]
	weather.tooltip_text=s.date()+(" " if s.grid_on() else tr("   power out"))
	weather.mouse_filter=MOUSE_FILTER_STOP
	var md:=p.body.moodles(); var ms:=str(md); var same:=ms==mood_sig; mood_sig=ms
	if not same: for c in moods.get_children(): c.queue_free()
	for e in ([] if same else md):
		var col:Color=Color("6f9a5a") if e[2] else [Color("b09a4c"),Color("bd7a38"),Color("b85232"),Color("a82a24")][e[1]-1]; var x:=PanelContainer.new(); var st:=StyleBoxFlat.new(); st.bg_color=col.darkened(.35); st.border_color=col.lightened(.15); st.set_border_width_all(2); st.set_corner_radius_all(5); st.set_content_margin_all(5); x.add_theme_stylebox_override("panel",st); var t:=TextureRect.new(); t.texture=Kit.glyph(e[0],Color("f4ecd4")); t.custom_minimum_size=Vector2(19,19); t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; t.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST; x.add_child(t); x.tooltip_text=tr(MOOD[e[0]][e[1]-1])+"\n"+tr(TIP[e[0]]); x.size_flags_horizontal=SIZE_SHRINK_END; moods.add_child(x)
	var w2:Item=p.eq.get("primary"); var gt:=(w2.title()+(("\n%d / %d  (%d)"%[w2.ammo,int(w2.g("mag")),p.count(w2.g("ammo"))]) if w2.cat()=="gun" else "\n%d%%"%int(w2.cond*100))) if w2 else tr("Bare hands")
	if w2 and w2.has("bow"):
		var arrow:=p.arrow_id()
		gt=w2.title()+"\n"+tr(DB.items[arrow].name)+" ×"+str(p.count(arrow))
	var hs:=str([hot_index,p.hot,p.eq.get("primary"),p.eq.get("light"),p.hot.map(func(q): return q!="" and p.find(func(i): return i.id==q)!=null),TranslationServer.get_locale()]); var hsame:=hs==hot_sig; hot_sig=hs
	if not hsame: for c in hotb.get_children(): hotb.remove_child(c); c.queue_free()
	for i in (0 if hsame else 5):
		var z:=DropZone.new(); z.custom_minimum_size=Vector2(40,40); var it:=p.find(func(q): return q.id==p.hot[i]) if p.hot[i]!="" else null
		z.on_drop=func(q:Item,_b): p.hot[i]=q.id; z.on_click=_hot_click.bind(i)
		z.tooltip_text=(it.title()+" · " if it else "")+tr("Drag an item here. Press %d to use it.")%(i+1)
		var equipped:bool=it!=null and it in p.eq.values()
		var style:=Kit.box(Color("413628ed") if equipped else Color("101d20ea"),Kit.CYAN if i==hot_index else (Kit.AMBER if equipped else Kit.LINE),6,2 if equipped or i==hot_index else 1)
		z.add_theme_stylebox_override("panel",style)
		var o:=Control.new(); o.mouse_filter=MOUSE_FILTER_IGNORE; z.add_child(o); var n:=Kit.label(str(i+1),10,Kit.DIM); n.position=Vector2(-5,-8); o.add_child(n)
		if p.hot[i]!="": var t:=TextureRect.new(); t.texture=Kit.icons.get(p.hot[i]); t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; t.size=Vector2(27,27); t.position=Vector2(-1,-1); t.modulate.a=1.0 if it else .3; t.mouse_filter=MOUSE_FILTER_IGNORE; o.add_child(t)
		hotb.add_child(z)
	if not hsame:
		hotl=Kit.label("",11); hotl.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; hotl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		hotl.clip_text=true; hotl.custom_minimum_size.x=84
		var paper:=Kit.surface(Color("101d20ea"),6); paper.add_child(hotl); hotb.add_child(paper)
	hotl.text=gt
	var dp:Control=hud.get_node("dash"); dp.visible=p.car!=null
	dp.offset_bottom=-16 if G.stage.immersive else -78
	if p.car: var c=p.car; dash.text="%s     %d km/h     %s %d%%     %s %d%%     %s %d%%   %s%s"%[tr(c.d().name),int(c.speed_kmh()),tr("Fuel"),int(c.fuel/float(c.d().tank)*100),tr("Engine"),int(c.parts.engine*100),tr("Battery"),int(c.batt*100),tr("[running]") if c.eng else tr("[off]"),tr("  [lights]") if c.lamp else ""]
	t_ref-=.12
	if not pointer_held and not get_viewport().gui_is_dragging() and not typing():
		if G.ui_dirty and t_ref<=0:
			G.ui_dirty=false; t_ref=.2
			for n in ["inv","loot","craft","health","car","trade","skills","settle"]:
				if wins.has(n): wins[n].refresh()
		elif wins.has("loot"): _near_check()
	msgs.visible=not (wins.has("inv") or wins.has("map"))
	hotb.visible=not (G.stage.immersive and p.car) and not wins.has("map") and not wins.has("pause")
	moods.visible=not wins.has("map")
	bar.visible=wins.is_empty()
	field.tracker.visible=field.tracker.visible and not wins.has("loot")
	_hover(m)
	if dbg: _debug_text()
# ---- picking ----------------------------------------------------------------------------------------------------------
func _pick(m:Vector2)->Dictionary:
	var out:={"objs":[],"edges":[],"cars":[],"npcs":[],"bodies":[],"items":null,"cell":null}; var l:=G.player.l; var g:=G.g; var seen:={}
	if G.stage.immersive:
		var eye:=G.stage.cam.position; var forward:=-G.stage.cam.basis.z
		var feet:=Vector2(G.player.x,G.player.z)
		for step in range(1,141):
			var point:=eye+forward*(.10*step)
			var flat:=Vector2(point.x,point.z)
			if (flat-feet).dot(Vector2(forward.x,forward.z))<.05: continue
			var px:=int(point.x); var py:=int(point.z)
			if not Grid.inside(px,py) or point.y<g.ground_y(point.x,point.z,l)-.12: break
			if not g.reach(feet.x,feet.y,point.x,point.z,l): break
			for o in g.objs_at(px,py,l):
				if point.y<g.ground_y(point.x,point.z,l)+maxf(.4,float(o.g("h",1))) and G.view.nodes.has(o.id) and G.view.nodes[o.id].visible:
					out.objs.append(o); seen[o]=true
			if not out.objs.is_empty():
				out.cell=Vector2i(px,py); return out
	for h in [1.7,1.1,.5,.0]:
		var w:=G.stage.ground_at(m,l*3.0+h,h); var x:=int(w.x); var y:=int(w.z)
		if not Grid.inside(x,y): continue
		for o in g.objs_at(x,y,l): if not seen.has(o) and (h<=.1 or float(o.g("h",1))>=h*.8 or (float(o.g("h",1))==0 and h<.8)) and G.view.nodes.has(o.id) and G.view.nodes[o.id].visible: seen[o]=true; out.objs.append(o)
		if h<1.2: for e in [[w.z-y,2],[y+1-w.z,0],[w.x-x,3],[x+1-w.x,1]]: if e[0]<.24: var k:=Grid.edge_key(x,y,l,e[1]); if not seen.has(k) and (g.kind(k) in [2,3,4,5,7,8] or (g.kind(k)==1 and g.edges.has(k))): seen[k]=true; out.edges.append(k)
		for c in G.cars.L: if not c in out.cars and h<1.2: var d:=Vector2(w.x-c.x,w.z-c.z); if absf(d.x*sin(c.yaw)+d.y*cos(c.yaw))<c.half().z+.2 and absf(d.x*cos(c.yaw)-d.y*sin(c.yaw))<c.half().x+.2 and l==0: out.cars.append(c)
		for n in G.npcs.L: if not n in out.npcs and n.l==l and Vector2(n.x-w.x,n.z-w.z).length()<.45 and n.fade<.5: out.npcs.append(n)
		if h<.6:
			for c in G.zeds.corpses: if c.l==l and not c in out.bodies and Vector2(c.x-w.x,c.z-w.z).length()<.95 and out.bodies.size()<3: out.bodies.append(c)
		if h==.0:
			out.cell=Vector2i(x,y)
			var tile:=Grid.ci(x,y,l)
			if G.gnodes.has(tile) and G.gnodes[tile].visible and g.los(G.player.x,G.player.z,x+.5,y+.5,l): out.items=G.ground.get(tile)
	return out
func _hover(m:Vector2)->void:
	if hover!=null and is_instance_valid(hover): var f:Vector4=hover.get_meta("fx",Vector4()); f.z=0; f.x=Lib.getp(hover,"fx").x if Lib.getp(hover,"fx")!=null else 0.0; Lib.par(hover,"fx",f)
	hover=null; hint.text=""
	if G.stage.immersive or aiming or G.build or get_viewport().gui_get_hovered_control()!=null and get_viewport().gui_get_hovered_control()!=self: return
	var k:=_pick(m); var t:=""
	if k.npcs.size()>0: t=k.npcs[0].name
	elif k.cars.size()>0: t=tr(k.cars[0].d().name)
	elif k.objs.size()>0:
		var o:WObj=k.objs[0]; t=tr(o.title()); var n=G.view.nodes.get(o.id); if n and n.has_node("m"): hover=n.get_node("m"); var f=Lib.getp(hover,"fx"); if f!=null: f.z=1.0; Lib.par(hover,"fx",f)
	elif k.bodies.size()>0: t=tr(k.bodies[0].box.name)
	elif k.items: t=", ".join(k.items.items.slice(0,3).map(func(i): return i.title()))
	hint.text=t; hint.position=m+Vector2(16,14)
func menu(acts:Array,title:="")->void:
	popup.clear(); popf.clear(); popup.reset_size()
	if title!="": popup.add_separator(title); popf.append(Callable())
	_menu_add(acts); popup.position=Vector2i(pointer)+Vector2i(2,2); popup.popup()
func _menu_add(acts:Array)->void:
	for a in acts:
		var i:=popf.size(); popup.add_item(a.t,i); popf.append(a.f); popup.set_item_disabled(popup.item_count-1,not a.on)
		if a.why!="" and not a.on: popup.set_item_tooltip(popup.item_count-1,a.why); popup.set_item_text(popup.item_count-1,"%s  — %s"%[a.t,a.why])
func world_menu(m:Vector2)->void:
	var k:=_pick(m); popup.clear(); popf.clear(); popup.reset_size(); var sec:=func(t:String,a:Array): if a.size()>0: popup.add_separator(t); popf.append(Callable()); _menu_add(a)
	for n in k.npcs: sec.call(n.name,G.inter.npc(n))
	for c in k.cars: sec.call(tr(c.d().name),G.inter.car(c))
	for o in k.objs.slice(0,3): sec.call(tr(o.title()),G.inter.obj(o))
	for e in k.edges.slice(0,2): sec.call(tr({1:"Wall",2:"Door",3:"Window",4:"Fence",5:"Low Fence",7:"Roller Door",8:"Gate"}[G.g.kind(e)]),G.inter.edge(e))
	for c in k.bodies.slice(0,1): sec.call(tr(c.box.name),G.inter.corpse(c))
	if k.cell!=null:
		if k.items: var cc:Vector2i=k.cell; var bx:ItemBox=k.items; sec.call(tr("On the ground"),[G.inter.a(tr("Pick up items"),func(): G.player.goto_do(cc.x+.5,cc.y+.5,G.player.l,1.3,func(): open_box(bx,tr("Ground"))))])
		if k.objs.is_empty() and k.cars.is_empty(): var cc:Vector2i=k.cell; var A:=G.inter.ground(cc.x,cc.y) if G.player.l==0 else []; A.append(G.inter.a(tr("Walk here"),func(): G.player.goto_do(cc.x+.5,cc.y+.5,G.player.l,.4,func(): pass))); sec.call(tr("Ground"),A)
	if popup.item_count==0: return
	popup.position=Vector2i(m)+Vector2i(2,2); popup.popup()
## What the interact key would do right now: {f, t, at}. The key and the on-screen prompt both use this.
func action_hint(options:Array)->String:
	var other:=""
	for action in options:
		if not action.on and action.why!="" and action.t!=tr("Dismantle"): return action.t+" · "+action.why
		if action.on and other=="" and action!=options[0] and action.t!=tr("Pick up and move"): other=action.t
	if other!="": return tr("%s on target · %s")%[Keys.name_of("scene"),other]
	return ""
func best_act()->Dictionary:
	var p:=G.player; var up:=Vector3(p.x,p.y+2.1,p.z)
	if p.car: return {"f":func(): G.cars.leave(p.car); G.sfx.at("door_close",p.x,p.z,0,-4),"t":tr("Get out"),"at":up}
	var f:=Vector2(sin(p.yaw),cos(p.yaw)); var best:={}; var bs:=-9.0; var x:=int(p.x); var y:=int(p.z)
	for nearby in G.trails.cases.values():
		if nearby.st.locked and p.can_touch(nearby):
			var available:Array=G.trails.options(nearby)
			return {"hint":tr(G.trails.DETAILS[nearby.st.risk]),"f":available[0].f,"t":available[0].t+" · "+G.trails.title(nearby.st.trail),"at":nearby.pos()+Vector3.UP*.9}
	for d in 4:
		var k:=Grid.edge_key(x,y,p.l,d); var kd:=G.g.kind(k)
		if kd in [2,3,5,7,8]:
			if kd in [2,7,8] and G.g.rec(k).broken: continue
			var s:=f.dot(Vector2(Grid.DX[d],Grid.DY[d]))*1.4-Vector2(x+.5+Grid.DX[d]*.5-p.x,y+.5+Grid.DY[d]*.5-p.z).length()*.5+(.2 if kd!=3 else -.1)
			if s>bs and s>.15:
				bs=s; var dr:bool=kd in [2,7,8]; var nm:=tr({2:"Door",3:"Window",5:"Low Fence",7:"Roller Door",8:"Gate"}[kd])
				var rec:=G.g.rec(k)
				var blocked:bool=int(rec.plank)>0 or (rec.lock and not rec.open and not rec.broken)
				var action:=tr("Close") if dr and rec.open else (tr("Open") if dr else (tr("Climb through") if kd==3 else tr("Climb over")))
				if blocked: action=tr("Barricaded.") if int(rec.plank)>0 else tr("Locked")
				elif not dr and not G.clear_landing(k):
					blocked=true; action=tr("Inspect")
				var call_edge:=func():
					if blocked: menu(G.inter.edge(k),nm)
					elif dr: G.toggle_door(k)
					else: G.climb(k)
				best={"hint":action_hint(G.inter.edge(k)) if blocked else tr("%s on target · More actions")%Keys.name_of("scene"),"f":call_edge,"t":action+" · "+nm,"at":Vector3(x+.5+Grid.DX[d]*.5,p.y+1.5,y+.5+Grid.DY[d]*.5)}
	for yy in range(y-1,y+2): for xx in range(x-1,x+2): for o in G.g.objs_at(xx,yy,p.l):
		var v:=Vector2(xx+.5-p.x,yy+.5-p.z); var s:=f.dot(v.normalized())*1.2-v.length()*.45+(.25 if o.has("cont") else -.3)
		if s>bs and s>.1 and p.reaches(xx+.5,yy+.5,p.l,1.72):
			var actions:=G.inter.obj(o)
			var A:=actions.filter(func(a): return a.on and a.t!=tr("Pick up and move"))
			var extra:=action_hint(actions)
			if A.is_empty() and extra=="": continue
			if A.is_empty() and not best.is_empty(): continue
			if o.has("cont") and not o.st.get("locked",false) and not (o.has("sleep") or o.has("fire") or o.has("water") or o.has("well") or o.has("gen") or o.st.has("camp")):
				extra=tr("Search here · Right-click an item for uses")
			elif o.has("fire") and not o.st.get("lit",false):
				var empty:=float(o.st.get("fuel",0))<=0.
				var wanted_action:=tr("Add fuel" if empty else "Light it")
				A=actions.filter(func(action): return action.on and action.t==wanted_action)
				extra=tr("Add fuel, then use matches or a lighter.") if empty else tr("Use matches or a lighter to light the fire.")
				if A.is_empty(): A=[{"t":wanted_action,"f":menu.bind(actions,tr(o.title()))}]
			elif o.has("sleep") and p.body.fatigue<=18 and p.body.hp>=75:
				extra=tr("Not tired · Use %s on the bed to rest.")%Keys.name_of("scene")
			if o.has("coop"):
				A=[{"t":tr("Manage hens"),"f":menu.bind(actions,tr(o.title()))}]
				extra=tr("Hens %d · Eggs %d · Feed %d")%[o.st.get("hens",0),G.box_of(o).count("eggs"),int(ceilf(o.st.get("ration",0.)))]
			elif o.has("farm"):
				A=[{"t":tr("Tend plot"),"f":menu.bind(actions,tr(o.title()))}]
				extra=tr("Growth %d%% · Moisture %d%%")%[mini(100,int(o.st.get("stage",0.)*25)),int(o.st.get("moist",40.))] if o.st.has("crop") else tr("Bring seeds and water to plant.")
			elif o.st.has("camp"):
				A=[{"t":tr("Visit settlement"),"f":menu.bind(actions,tr(o.title()))}]
				extra=tr("Residents %d · Defences %d/8")%[o.st.get("residents",0),o.st.get("fortified",0)]
			elif o.has("machine"):
				var reason:=WorldSim.Industry.issue(G,o)
				extra=WorldSim.Industry.recipe(G,WorldSim.Industry.job(o))+" · "+(reason if reason!="" else tr("Running line" if o.st.get("on",false) else "Ready to make"))
			elif o.has("depot"): extra=tr("Tier 3 stations within 8 m share these supplies.")
			bs=s if not A.is_empty() else -.1
			best={"f":A[0].f if not A.is_empty() else menu.bind(actions,tr(o.title())),"t":A[0].t if not A.is_empty() else tr("Inspect")+" · "+tr(o.title()),"hint":extra,"at":o.pos()+Vector3(0,maxf(.7,float(o.g("h",1)))+.25,0)}
	for c in G.zeds.corpses: if c.l==p.l: var v:=Vector2(c.x-p.x,c.z-p.z); if v.length()<1.5 and G.g.reach(p.x,p.z,c.x,c.z,p.l): var s:=.35-v.length()*.3; if s>bs: bs=s; best={"f":func(): G.open_corpse(c),"t":tr("Search body"),"at":Vector3(c.x,c.l*3.0+.6,c.z)}
	for iy in range(y-1,y+2):
		for ix in range(x-1,x+2):
			var gi:=Grid.ci(ix,iy,p.l)
			if not G.ground.has(gi) or not p.reaches(ix+.5,iy+.5,p.l,1.65): continue
			var delta:=Vector2(ix+.5-p.x,iy+.5-p.z)
			var rank:=1.34 if delta.length()<.65 else .94-delta.length()*.28+.30*f.dot(delta.normalized())
			if rank<bs: continue
			bs=rank; var text:=G.trails.pile_label(gi)
			best={"f":open_box.bind(G.ground[gi],text),"t":text if G.trails.roadside.has(gi) else tr("Pick up items"),"at":Vector3(ix+.5,p.y+.55,iy+.5)}
	if p.l==0:
		for c in G.cars.L:
			var v:=Vector2(c.x-p.x,c.z-p.z)
			if v.length()<c.half().z+1.2 and f.dot(v.normalized())>.3 and bs<.7 and G.g.reach(p.x,p.z,c.x,c.z,p.l):
				if c.locked and not G.cars.has_key(c):
					best={"hint":tr("Inspect the vehicle for entry options"),"f":func(): menu(G.inter.car(c),tr(c.d().name)),"t":tr("%s (locked)")%tr(c.d().name),"at":Vector3(c.x,1.9,c.z)}; bs=.7
				else:
					for a in G.inter.car(c):
						if a.on: best={"hint":tr("In the driver’s seat · %s for ignition")%Keys.name_of("engine"),"f":a.f,"t":a.t,"at":Vector3(c.x,1.9,c.z)}; bs=.7; break
	for n in G.npcs.L: if p.reaches(n.x,n.z,n.l,2.2) and bs<.55: best={"f":func(): menu(G.inter.npc(n),n.name),"t":tr("Talk")+" · "+n.name,"at":Vector3(n.x,n.y+2.0,n.z)}
	return best
func interact()->void:
	if G.player.jump_time>0.: return
	var b:=best_act()
	if G.player.busy() and not G.player.car: message(tr("Finish the current action first."),"warn"); return
	if not b.is_empty(): b.f.call()
	else: message(tr("Move closer and face the target, or point and press %s.")%Keys.name_of("scene"),"radio")
# ---- key prompts ----------------------------------------------------------------------------------------------------
var cue_detail:Label
var cue:={}; var cuep:PanelContainer; var cuek:Label; var cuet:Label; var bar:=VBoxContainer.new(); var bar_sig:=""
static func cap(t:String)->PanelContainer: # a little keyboard key
	var c:=PanelContainer.new(); var st:=StyleBoxFlat.new(); st.bg_color=Color("e8e0c8"); st.border_color=Color("8a8068"); st.border_width_bottom=3; st.set_corner_radius_all(3); st.content_margin_left=6; st.content_margin_right=6; st.content_margin_top=0; st.content_margin_bottom=2; c.add_theme_stylebox_override("panel",st)
	var l:=Kit.heavy(t,12,Color("1c1a16")); l.name="k"; c.add_child(l); c.mouse_filter=MOUSE_FILTER_IGNORE; l.mouse_filter=MOUSE_FILTER_IGNORE; c.size_flags_vertical=SIZE_SHRINK_CENTER; return c
func _cues()->void:
	cuep=PanelContainer.new(); var st:=StyleBoxFlat.new(); st.bg_color=Color("0d191def"); st.border_color=Kit.AMBER; st.border_width_left=3; st.set_corner_radius_all(3); st.set_content_margin_all(7); cuep.add_theme_stylebox_override("panel",st); var c:=cap("E"); cuek=c.get_node("k"); cuet=Kit.label("",13,Color("fff4d0")); cuet.mouse_filter=MOUSE_FILTER_IGNORE
	cue_detail=Kit.label("",12,Kit.DIM); cue_detail.mouse_filter=MOUSE_FILTER_IGNORE
	var lines:=Kit.vbox([cuet,cue_detail],1); lines.mouse_filter=MOUSE_FILTER_IGNORE
	var h:=Kit.hbox([c,lines],6); h.mouse_filter=MOUSE_FILTER_IGNORE; cuep.add_child(h); cuep.mouse_filter=MOUSE_FILTER_IGNORE; cuep.visible=false; hud.add_child(cuep)
	bar.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT); bar.grow_horizontal=GROW_DIRECTION_BEGIN; bar.grow_vertical=GROW_DIRECTION_BEGIN; bar.offset_right=-12; bar.offset_bottom=-12; bar.mouse_filter=MOUSE_FILTER_IGNORE; bar.add_theme_constant_override("separation",3); hud.add_child(bar); field.compact(bar,Vector2.ONE)
func _keybar()->void:
	var p:=G.player; var L:=[]; var gun:bool=p.eq.get("primary")!=null and p.eq.primary.cat()=="gun"; var LM:=tr("Left click"); var RM:=tr("Right click"); var HR:=tr("Hold right")
	if int(Keys.opt("keybar",1))==1:
		if G.build: L=[[LM,tr("Place")],[Keys.name_of("rot_l")+" "+Keys.name_of("rot_r"),tr("Rotate")],[RM,tr("Cancel")]]
		elif p.car: L=[[Keys.name_of("up")+" "+Keys.name_of("down"),tr("Accelerate / reverse")],[Keys.name_of("left")+" "+Keys.name_of("right"),tr("Steer")],[Keys.name_of("engine"),tr("No key · Hotwire") if not p.rider and not p.car.eng and G.cars.needs_key(p.car) else tr("Start / stop engine")],[Keys.name_of("shove"),tr("Handbrake")],[Keys.name_of("light"),tr("Headlights")],[Keys.name_of("horn"),tr("Horn")],[Keys.name_of("interact"),tr("Get out")]]
		elif gun and p.eq.primary.has("bow"):
			L=[[HR,tr("Draw bow")],[LM,tr("Release arrow")],[Keys.name_of("reload"),tr("Switch arrows")]]
		elif aiming:
			L=[[LM,tr("Shoot") if gun else tr("Attack")],[Keys.name_of("reload") if gun else Keys.name_of("shove"),tr("Reload") if gun else tr("Jump")]]
		elif G.threat>0 or G.threat_close>0:
			L=[[HR,tr("Aim")],[LM,tr("Shoot") if gun else tr("Attack")],[RM,tr("Shove")],[Keys.name_of("run"),tr("Sprint")]]
		elif G.real<32:
			L=[[Keys.name_of("up")+Keys.name_of("left")+Keys.name_of("down")+Keys.name_of("right"),tr("Move")],[Keys.name_of("run"),tr("Hold to run")],[Keys.name_of("interact"),tr("Interact")],[Keys.name_of("scene"),tr("All actions")]]
		else:
			L=[[Keys.name_of("crouch"),tr("Stand up") if p.crouch else tr("Crouch")],[Keys.name_of("scene"),tr("All actions")],[Keys.name_of("help"),tr("Survival Guide")]]
	if not p.car and not G.build:
			if G.aperture()>=0: L.push_front([Keys.name_of("peek"),tr("Hold to look inside")])
			elif aiming or p.crouch: L.append([Keys.name_of("horn"),tr("Toss a lure") if p.has_lure() else tr("Gather pebbles")])
	if not wins.is_empty(): L=[]
	var sig:=str(L); if sig==bar_sig: return
	bar_sig=sig; for c in bar.get_children(): bar.remove_child(c); c.queue_free()
	for e in L: var t:=Kit.label(e[1],12,Color("e6e0cc")); _ol(t); t.mouse_filter=MOUSE_FILTER_IGNORE; var h:=Kit.hbox([t,cap(e[0])]); h.alignment=BoxContainer.ALIGNMENT_END; h.mouse_filter=MOUSE_FILTER_IGNORE; bar.add_child(h)
func _cue_tick()->void: # follows the target every frame
	cuep.visible=not cue.is_empty() and G.inspection<0 and not aiming and G.build==null and not G.player.busy() and not G.sleeping and not G.over and wins.is_empty() and app.menu==null
	if cuep.visible:
		if G.stage.immersive:
			cuep.position=(size-Vector2(cuep.size.x,0))*.5+Vector2(0,56); return
		var screen:=G.stage.to_screen(cue.at)
		var player:=G.player
		var centre:=G.stage.to_screen(Vector3(player.x,player.y+1.9,player.z))
		if absf(screen.x-centre.x)<cuep.size.x*.5+22: screen.y=minf(screen.y,centre.y-14)
		cuep.position=(screen-Vector2(cuep.size.x*.5,cuep.size.y)).round().clamp(Vector2(86,8),size-cuep.size-Vector2(8,60))
func _hot_click(b:int,i:int)->void:
	if b==MOUSE_BUTTON_LEFT: use_hot(i)
	else: G.player.hot[i]=""
func use_hot(i:int)->void:
	hot_index=i
	var p:=G.player; if p.hot[i]=="": return
	var it:=p.find(func(q): return q.id==p.hot[i])
	if it==null: return
	if p.busy(): return
	if it.cat() in ["melee","gun"] or it.has("dur"): p.unequip("primary") if p.eq.get("primary")==it else p.equip(it,"primary")
	elif it.cat()=="light":
		if p.eq.get("light")!=it: p.equip(it,"light")
		else: it.on=not it.on; p._lights()
	if it.cat() in ["food","water","med","book","note"]:
		var acts:=G.inter.item(it)
		if not acts.is_empty() and acts[0].on: acts[0].f.call()
		elif not acts.is_empty(): message(acts[0].why,"warn")
func _unhandled_input(e:InputEvent)->void:
	if G==null or G.player==null or G.over: return
	var p:=G.player
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP and e.pressed: _wheel(1,e.ctrl_pressed)
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN and e.pressed: _wheel(-1,e.ctrl_pressed)
		if e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
			get_viewport().gui_release_focus()
			if G.build: _place()
			elif G.paused: pass
			else:
				var w:Vector3=p.aim_at if G.stage.immersive else targeting.solve(e.position); p.aim_at=w
				if not aiming: p.yaw=atan2(w.x-p.x,w.z-p.z)
			if not G.build and not G.paused: p.attack()
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if e.pressed:
				if G.build:
					if G.build.has("obj"): G.say(tr("Put it down first."),"warn")
					else: G.build=null
					rmb=-1
				else: rmb=0.0
			else:
				if rmb>=0 and rmb<=.16 and not G.paused and p.car==null:
					var dest:Vector3=p.aim_at if G.stage.immersive else targeting.solve(e.position)
					p.yaw=atan2(dest.x-p.x,dest.z-p.z); p.push()
				rmb=-1; aiming=false
func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		pointer_live=false; ctrl_held=false; pointer_held=false; rmb=-1.0; aiming=false
func _input(e:InputEvent)->void:
	if e is InputEventKey and e.pressed and not e.echo and e.is_action("debug") and wins.has("debug"):
		_dbg_toggle(); get_viewport().set_input_as_handled(); return
	if e is InputEventKey and not e.pressed and e.physical_keycode==KEY_CTRL and ctrl_held:
		ctrl_held=false
		if not ctrl_chord and G and G.player and not G.over and not G.sleeping and not typing() and wins.is_empty() and app.menu==null and not popup.visible: G.player.crouch=not G.player.crouch
	if ctrl_held and ((e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed and e.physical_keycode!=KEY_CTRL)): ctrl_chord=true
	if e is InputEventMouse:
		if G and G.stage and G.stage.immersive and e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			G.stage.yaw-=e.relative.x*.003
			G.stage.elevation=clampf(G.stage.elevation-e.relative.y*.003,-1.15,.78)
		if e is InputEventMouseMotion: pointer_live=G!=null and G.stage!=null and not G.stage.immersive and wins.is_empty() and app.menu==null and not popup.visible
		pointer=e.position
		if e is InputEventMouseButton:
			if e.button_index==MOUSE_BUTTON_LEFT: pointer_held=e.pressed
			if e.button_index==MOUSE_BUTTON_RIGHT and not e.pressed and aiming: aiming=false; rmb=-1.0
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE and typing(): get_viewport().gui_release_focus(); get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.pressed and not e.echo and G!=null and G.player!=null and not G.over and app.menu==null and not typing() and not popup.visible and _key(e): get_viewport().set_input_as_handled()
func switch_camera()->void:
	if not wins.is_empty() or G.over or G.sleeping: return
	var p:=G.player
	G.stage.cycle_view(p)
	pointer_live=false
	if not G.stage.immersive: Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	message(tr(["Isometric","Third person","First person"][G.stage.immersive])+"  ·  F2","radio")
func _key(e:InputEventKey)->bool:
	var p:=G.player
	if e.keycode==KEY_F2 and wins.is_empty():
		switch_camera()
		return true
	if G.online() and e.keycode in [KEY_ENTER,KEY_KP_ENTER]: _chat(); return true
	if true:
		for a in ["inv","health","skills","craft","build","settle","map","help"]: if e.is_action(a): toggle(a); return true
		if e.is_action("scene"):
			if not G.build:
				if G.stage.immersive and not app._placed(): Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
				world_menu(size*.5 if G.stage.immersive else pointer)
		elif e.is_action("quiet"): p.quiet_walk=not p.quiet_walk
		elif e.is_action("interact"): interact()
		elif e.is_action("shove") and p.car==null and wins.is_empty(): p.jump()
		elif e.is_action("crouch"):
			if e.physical_keycode==KEY_CTRL: ctrl_held=true; ctrl_chord=false
			else: p.crouch=not p.crouch
		elif e.is_action("reload"): p.reload()
		elif e.is_action("light"): _torch()
		elif e.is_action("rot_l"): _turn(1)
		elif e.is_action("rot_r"): _turn(-1)
		elif e.is_action("engine") and p.car: G.cars.toggle(p.car)
		elif e.is_action("horn"):
			if p.car: G.sfx.at("horn",p.x,p.z,0,6); G.noise(p.x,p.z,0,52,"horn")
			elif not G.paused and not G.build and wins.is_empty(): p.distract(G.stage.ground_at(pointer,p.y))
		elif e.is_action("cancel"): _esc()
		elif e.is_action("pause_t"): set_speed(0)
		elif e.is_action("faster"): set_speed({1:3,3:10,10:1}[G.speed])
		elif e.is_action("debug"): _dbg_toggle()
		elif e.is_action("quicksave"): message(tr("Game saved.") if G.save_game(G.slot) else tr("Saving failed."),"good")
		else:
			for i in 5: if e.is_action("hot%d"%(i+1)): use_hot(i); return true
			return false
	return true
func _chat()->void:
	var e:=LineEdit.new(); e.placeholder_text=tr("Say something, Enter to send"); e.max_length=200; e.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM); e.grow_horizontal=GROW_DIRECTION_BOTH; e.grow_vertical=GROW_DIRECTION_BEGIN; e.offset_bottom=-76; e.custom_minimum_size.x=460; add_child(e); e.grab_focus.call_deferred()
	e.text_submitted.connect(_said.bind(e)); e.focus_exited.connect(e.queue_free); e.gui_input.connect(func(k): if k is InputEventKey and k.pressed and k.keycode==KEY_ESCAPE: e.queue_free())
func _said(t:String,e:LineEdit)->void:
	if G.online(): G.net.chat(t)
	e.queue_free()
func _dbg_toggle()->void:
	if G.client(): message(tr("Only the host can use the debug tools."),"warn"); return
	if wins.has("debug"): shut(wins.debug); return
	open("debug")
	if not G.online() and not G.paused: G.paused=true; wins.debug.set_meta("unpause",true)
func _esc()->void:
	if G.sleeping: G.wake(tr("You wake up."),""); return
	if G.build and not G.build.has("obj"): G.build=null; return
	if G.player.busy() or G.player.auto: G.player.cancel(); return
	for n in range(wins.size()-1,-1,-1):
		var key:String=wins.keys()[n]
		if key=="loot" and wins.has("inv"): key="inv"
		if key!="pause": shut(wins[key]); return
	toggle("pause")
func _wheel(d:int,zoom:=false)->void:
	if ctrl_held: ctrl_chord=true; zoom=true
	if G.build and not zoom: _spin(d)
	elif not zoom:
		var p:=G.player
		if not wins.is_empty() or p.busy() or p.car or G.paused or G.sleeping: return
		var start:=hot_index
		if start<0 and p.eq.get("primary"): start=p.hot.find(p.eq.primary.id)
		if start<0 and d>0: start=0
		for step in range(1,6):
			var index:=posmod(start-d*step,5)
			var id:String=p.hot[index]
			if id=="": continue
			var it:=p.find(func(item): return item.id==id)
			if not it: continue
			hot_index=index; hud_t=0.
			if it.cat() in ["gun","melee","tool"] and p.eq.get("primary")!=it: p.equip(it,"primary")
			return
	elif G.stage.immersive: G.stage.orbit=clampf(G.stage.orbit-d*.4,1.5,6.)
	else: G.stage.want=clampf(G.stage.want*pow(1.105,-d),8.0,34.0)
func _turn(d:int)->void:
	if G.build: _spin(d)
	else: G.stage.want_yaw+=PI*.5*d
func _torch()->void:
	var p:=G.player
	if p.car: p.car.lamp=not p.car.lamp and p.car.batt>.02; G.sfx.ui("switch"); return
	var i:Item=p.eq.get("light"); if i==null: i=p.find(func(q): return q.cat()=="light" and q.has("lum") and q.charge>0); if i: p.equip(i,"light"); i.on=false
	if i==null: G.say(tr("You have no light."),"warn"); return
	i.on=not i.on; G.sfx.ui("switch"); p._lights()
# ---- building -----------------------------------------------------------------------------------------------------------
func build_mode()->void: if wins.has("inv"): shut(wins.inv)
func _spin(d:int)->void: G.build.rot=posmod(int(G.build.rot)+d,4)
func _ghost()->void:
	var a:=G.aim_build(G.player.aim_at); ghost_a=a; var gh:=G.view_fx.ghost; gh.visible=true; var b:Dictionary=G.build; var ok:bool=a[0]
	var key:=str(b.kind)+str(b.target)
	if gh.get_meta("k","")!=key:
		gh.set_meta("k",key)
		if b.kind=="obj" and DB.objects[b.target].model!="-": gh.mesh=Lib.mesh(DB.objects[b.target].models[0]); gh.scale=WorldView.fit(DB.objects[b.target],DB.objects[b.target].models[0])
		else: var m:=BoxMesh.new(); m.size=Vector3(1,1.6 if b.kind=="edge" else .1,.14) if b.kind=="edge" else Vector3(.96,.12,.96); gh.mesh=m; gh.scale=Vector3.ONE
		gh.material_override=Fx.new()._flat(Color.WHITE,true) if gh.material_override==null else gh.material_override
	var c:=Color(.35,.8,.4,.5) if ok else Color(.85,.25,.2,.5); gh.material_override.set_shader_parameter("col",Vector4(c.r,c.g,c.b,c.a))
	if b.kind=="edge": var v:=Grid.cell_of(a[1]>>1); var w:bool=a[1]&1; gh.position=Vector3(v.x+(0.0 if w else .5),v.z*3.0+.8,v.y+(.5 if w else 0.0)); gh.rotation.y=PI*.5 if w else 0.0
	else: gh.position=a[2]+Vector3(0,.05,0); gh.rotation.y=int(b.rot)*PI*.5
	var far:=Vector2(G.player.aim_at.x-G.player.x,G.player.aim_at.z-G.player.z).length()>5.
	hint.text=tr("%s — click to place, wheel or Z/X to turn, right-click to stop")%tr(b.name) if ok else tr("Build within 5 m. Move closer." if far else "Clear the footprint and check support. Rotate with the wheel.")
	hint.reset_size(); hint.position=(pointer+Vector2(16,14)).clamp(Vector2(8,8),size-hint.size-Vector2(10,10))
func _place()->void:
	if ghost_a.is_empty() or not ghost_a[0]:
		var p:=G.player
		var away:=Vector2(p.aim_at.x-p.x,p.aim_at.z-p.z).length()>5.
		G.say(tr("Build within 5 m. Move closer.") if away else tr("Clear the footprint and check support. Rotate with the wheel."),"warn")
		return
	if G.player.busy(): return
	G.do_build(ghost_a)
# ---- windows --------------------------------------------------------------------------------------------------------------
func toggle(n:String)->void:
	if wins.has(n): shut(wins[n])
	else: open(n)
func shut(w:Win)->void:
	var k=wins.find_key(w)
	if k!=null: wins.erase(k)
	if k=="debug" and console: console.cancel=true
	if k=="inv" and wins.has("loot"): shut(wins.loot)
	if w.has_meta("unpause"): G.paused=false
	if k in ["map","pause"]:
		hud_t=0.
		field.visible=not wins.has("map") and not wins.has("pause")
		_direction()
	if k=="pause" and wins.has("invite"): shut(wins.invite)
	w.queue_free()
func open(n:String,arg=null)->void:
	if G.sleeping: return
	var S:=size; var W:={"inv":["Inventory",_inv,Vector2(98,138),Vector2(388,120)],"loot":["Nearby",_loot,Vector2(S.x-410,138),Vector2(390,120)],"health":["Health",_health,Vector2(60,60),Vector2(560,100)],"skills":["Character",_skills,Vector2(80,60),Vector2(520,100)],"craft":["Crafting",_craft,Vector2(S.x*.5-481,maxf(15,S.y*.5-318)),Vector2(962,100)],"build":["Construction",_build,Vector2(60,60),Vector2(470,100)],"map":["County map",_map,Vector2(S.x*.5-518,maxf(14,S.y*.5-318)),Vector2(1036,570)],"settle":["Settlement",_settle,Vector2(S.x*.5-330,60),Vector2(660,100)],"help":["Survival Guide",_help,Vector2(S.x*.5-330,60),Vector2(660,100)],"pause":["Paused",_pause,Vector2(S.x*.5-130,clampf((S.y-560)*.5,16,S.y*.25)),Vector2(260,100)],"car":["Vehicle",_car,Vector2(S.x*.5-250,80),Vector2(500,100)],"trade":["Trade",_trade,Vector2(S.x*.5-360,80),Vector2(720,100)],"debug":["Debug Tools",_debug,Vector2(S.x*.5-400,72),Vector2(800,100)]}
	if n=="craft" and arg!=null: cgroup=str(arg); bench.from_item=""; ctext=""; bench.chosen=""
	if n=="trade": trade=arg
	if n=="car": wins.erase("car") if not wins.has("car") else shut(wins.car); car_sel=arg
	if wins.has(n): wins[n].refresh(); wins[n].move_to_front(); return
	var w:=Win.new(); layer.add_child(w); wins[n]=w; w.setup(self,tr(W[n][0]),W[n][1],W[n][2],W[n][3])
	if n=="inv" and not wins.has("loot"): loot_box=null; open("loot")
	if n=="pause" and not G.online() and not G.paused: G.paused=true; w.set_meta("unpause",true)
	G.sfx.ui("click")
var car_sel=null
func open_box(b:ItemBox,name_:String,o=null)->void:
	loot_box=b; loot_name=name_; loot_obj=o
	if not wins.has("inv"): open("inv"); loot_box=b; loot_name=name_
	if wins.has("loot"): wins.loot.refresh()
	else: open("loot")
func _near_check()->void:
	var signature:=_nearby_id(boxes_near())
	if signature!=nearby_signature: wins.loot.refresh()
func _nearby_id(list:Array)->String:
	var ids:=[]
	for entry in list: ids.append([entry[0].get_instance_id(),entry[0].items.size()])
	return str(ids)
func boxes_near()->Array: # [box, name]
	var p:=G.player; var o:=[]; var x:=int(p.x); var y:=int(p.z); var seen:={}
	if p.car: o.append([G.cars.box(p.car),tr("Trunk")])
	for b in range(y-1,y+2): for a in range(x-1,x+2):
		var i:=Grid.ci(clampi(a,0,Grid.W-1),clampi(b,0,Grid.W-1),p.l)
		if not p.reaches(a+.5,b+.5,p.l,1.72): continue
		if G.ground.has(i): o.append([G.ground[i],G.trails.pile_label(i)])
		for q in G.g.at.get(i,[]): if q.has("cont") and not seen.has(q) and not q.st.get("locked",false) and q.l==p.l: seen[q]=true; o.append([G.box_of(q),G.trails.title(q.st.trail) if q.has("field") else tr(q.title())])
	for c in G.zeds.corpses: if c.open and p.reaches(c.x,c.z,c.l,1.8): o.append([c.box,tr(c.box.name)])
	for c in G.cars.L: if c!=p.car and not c.locked and p.reaches(c.x,c.z,0,c.half().z+1.1): o.append([G.cars.box(c),tr("Trunk")])
	return o
func _list(b:ItemBox,h:float,f:Callable)->Control:
	var v:=VBoxContainer.new(); v.add_theme_constant_override("separation",0); var it:=b.items.duplicate(); it.sort_custom(func(x,y):
		var a:bool=wanted.has(x.id) and x.stage()<2; var c:bool=wanted.has(y.id) and y.stage()<2
		if a!=c: return a
		return x.cat()+x.id<y.cat()+y.id)
	for i in it: if (search=="" or i.title().to_lower().contains(search.to_lower())) and (catf=="" or i.cat()==catf): v.add_child(ItemView.make(self,i,b))
	if it.is_empty(): v.add_child(Kit.label(tr("Empty"),12,Kit.DIM))
	var z:=DropZone.new(); z.on_drop=f; z.add_child(Kit.scroll(v,Vector2(0,h))); return z
func _inv(b:VBoxContainer)->void:
	wanted=G.workshop.shopping(G.workshop.goal())
	var p:=G.player; var w:=p.load_weight(); var c:=p.cap()
	var list_h:=clampf(size.y-490,194,430)
	b.add_child(Kit.hbox([Kit.label(tr("Carrying %.1f / %.1f kg")%[w,c],12,Kit.BAD if w>c else Kit.INK),Kit.bar(w,c,Kit.BAD if w>c else (Kit.WARN if w>c*.8 else Kit.GOOD),154)]))
	var g:=GridContainer.new(); g.columns=8
	for s in Player.SLOTS:
		var z:=DropZone.new(); z.custom_minimum_size=Vector2(42,42); var i:Item=p.eq.get(s); z.tooltip_text=tr("On back" if s=="back" else s.capitalize())+("\n"+describe(i) if i else ""); z.on_drop=func(q:Item,source):
			if not _box_in_reach(source): G.say(tr("Out of reach."),"warn"); return
			if not (q.g("slot","")==s or s=="light" and q.cat()=="light" or s=="primary" and q.cat() in ["melee","gun","tool"]):
				G.say(tr("That does not go there."),"warn"); return
			if source and not source in p.carried():
				if not q in source.items or q.weight()+p.load_weight()>p.cap()*2.4: return
				if G.client() and source.holder is WObj and source.holder.has("field"):
					G.net.withdraw(source.holder,q,false,s); return
				source.take(q)
			p.equip(q,s)
			if G.online(): G.net.poke()
		z.on_click=func(k): if i: if k==MOUSE_BUTTON_RIGHT: menu(G.inter.item(i),i.title())
		if i: var t:=TextureRect.new(); t.texture=Kit.icons.get(i.id); t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; t.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST; t.mouse_filter=MOUSE_FILTER_IGNORE; z.add_child(t)
		else: z.add_child(Kit.label(tr("On back" if s=="back" else s.capitalize()).left(4),10,Color("869390")))
		g.add_child(z)
	b.add_child(g); var e:=LineEdit.new(); e.placeholder_text=tr("Search"); e.text=search; e.size_flags_horizontal=SIZE_EXPAND_FILL; e.text_submitted.connect(func(t): search=t; e.release_focus(); wins.inv.refresh(); if wins.has("loot"): wins.loot.refresh())
	var o:=OptionButton.new(); var cats:=["","food","water","med","melee","gun","ammo","tool","light","cloth","bag","mat","part","seed","book"]; var cn:=["All","Food","Water","Medical","Weapons","Guns","Ammo","Tools","Lights","Clothing","Bags","Materials","Parts","Seeds","Books"]
	for q in cn: o.add_item(tr(q))
	o.selected=cats.find(catf); o.item_selected.connect(func(q): catf=cats[q]; wins.inv.refresh(); if wins.has("loot"): wins.loot.refresh()); b.add_child(Kit.hbox([e,o]))
	b.add_child(Kit.label(tr("Pockets") + "   ·   %.1f kg"%p.inv.weight(),13,Kit.GOOD))
	b.add_child(_list(p.inv,list_h*.59 if p.eq.get("back") else list_h,func(i,fr): move_item(i,fr,p.inv)))
	if p.eq.get("back"): var bg:ItemBox=p.eq.back.box; b.add_child(Kit.label("%s  %.1f / %.0f kg"%[tr(p.eq.back.d().name),bg.weight(),bg.cap],12,Color("c8bfa0"))); b.add_child(_list(bg,list_h*.41,func(i,fr): move_item(i,fr,bg)))
	b.add_child(Kit.label(tr("Double-click to transfer · Drag to a quick slot"),12,Kit.DIM))
func _loot(b:VBoxContainer)->void:
	b.add_child(Kit.label(tr("Double-click to transfer · Right-click for uses"),12,Kit.DIM))
	var wk:=G.workshop; var tracking:=wk.goal(); wanted=wk.shopping(tracking)
	if tracking!="":
		var recipe:PackedStringArray=wk.book[tracking]
		var st:=wk.snapshot(); var pl:=wk.plan(recipe,st); var ready:bool=pl.why==""
		var step:=wk.next_step(tracking,st)
		var goal:=bench.chip(tr(recipe[1]),bench.show.bind(tracking),true,pl.why)
		goal.clip_text=true; goal.size_flags_horizontal=SIZE_EXPAND_FILL
		var action:PackedStringArray=wk.book[step] if step!="" else recipe
		var make:=bench.chip(tr("First · %s")%tr(action[1]) if step!="" and not ready else tr("Build" if tracking.begins_with("build/") else "Make"),G.craft.bind(action),step!="",pl.why); make.disabled=step==""
		b.add_child(Kit.hbox([Kit.icon("pin",16,Kit.WARN),goal,make]))
		var line:=Kit.label(tr("Ready to make") if ready else pl.why,12,Kit.GOOD if ready else Kit.WARN)
		line.clip_text=true; line.tooltip_text=line.text; b.add_child(line)
	var L:=boxes_near(); nearby_signature=_nearby_id(L)
	if loot_box!=null and not L.any(func(e): return e[0]==loot_box):
		if loot_box.holder is Item and loot_box.holder in G.player.inv.items: L.append([loot_box,loot_name])
		else: loot_box=null
	if loot_box==null and L.size()>0: loot_box=L[0][0]
	var f:=HFlowContainer.new()
	for e in L:
		var needs:=wk.shopping(tracking,e[0])
		var relevant:bool=e[0].items.any(func(i): return needs.has(i.id) and wk.usable(i))
		var q:=Kit.button(("◆ " if relevant else "")+"%s (%d)"%[e[1],e[0].items.size()],func(): loot_box=e[0]; loot_name=e[1]; wins.loot.refresh()); q.add_theme_font_size_override("font_size",13); f.add_child(q)
		if e[0]==loot_box: q.add_theme_stylebox_override("normal",Kit.box(Color("4c3c2e"),Kit.AMBER,5)); q.add_theme_color_override("font_color",Kit.WARN); loot_name=e[1]
	b.add_child(f)
	if loot_box==null: b.add_child(Kit.label(tr("Nothing within reach. Stand next to a container."),12,Kit.DIM)); return
	var lb:=loot_box; wanted=wk.shopping(tracking,lb); b.add_child(Kit.hbox([Kit.label("%s  %.1f / %.0f kg%s"%[loot_name,lb.weight(),lb.cap,tr("  (cold)") if lb.cold>0 and lb.holder is WObj and G.sim.powered(lb.holder) else ""],12,Color("c8bfa0")),Kit.button(tr("Take all"),func(): for i in lb.items.duplicate(): move_item(i,lb,_dest(i)))]))
	var recommendations:=0
	if tracking=="":
		var picks:=wk.suggestions(lb)
		if not picks.is_empty():
			var actions:=Kit.hbox([Kit.icon("craft",16,Kit.CYAN)])
			for key in picks:
				var r:PackedStringArray=wk.book[key]
				var tip:=tr("Check materials or track this recipe.")
				var opt:=bench.chip(tr(r[1]),bench.show.bind(key),false,tip)
				opt.clip_text=true; opt.add_theme_color_override("font_color",Kit.CYAN)
				opt.size_flags_horizontal=SIZE_EXPAND_FILL; actions.add_child(opt)
			b.add_child(actions); recommendations=36
	if tracking!="":
		var useful:=bench.chip(tr("Take needed materials"),_collect.bind(lb),true,tr("Only highlighted stacks. Tools are kept."))
		useful.disabled=not lb.items.any(func(i): return wanted.has(i.id) and wk.usable(i))
		b.add_child(useful)
	b.add_child(_list(lb,clampf(size.y-(512 if tracking!="" else 403+recommendations),160,412),func(i,fr): move_item(i,fr,lb)))
	b.add_child(Kit.label(tr("Double-click to take · Right-click for options"),12,Kit.DIM))
func _collect(lb:ItemBox)->void:
	if lb in G.player.carried(): return
	var parts:=G.workshop.shopping(G.workshop.goal(),lb)
	for it in lb.items.duplicate():
		if parts.has(it.id) and G.workshop.usable(it):
			G.player.start(tr("Moving %s")%tr(it.d().name),.12+minf(2.,it.weight())*.07,_get_part.bind(it,lb),{"clip":"interact","noise":1.5,"snd":"cloth"})
func _get_part(it:Item,lb:ItemBox)->void:
	if not it in lb.items or not _box_in_reach(lb) or not G.workshop.usable(it): return
	var n:=mini(it.n,int(G.workshop.shopping(G.workshop.goal(),lb).get(it.id,0)))
	if n<=0: return
	if n==it.n:
		_moved(it,lb,_dest(it)); return
	var demo:=Item.load_from(it.save()); demo.n=n
	if G.player.load_weight()+demo.weight()>G.player.cap()*2.4: G.say(tr("Too heavy."),"warn"); return
	if G.client() and lb.holder is WObj and lb.holder.has("field"):
		G.net.withdraw(lb.holder,it,_dest(demo)!=G.player.inv,"",n); return
	_dest(demo).add(lb.take(it,n)); G.ui_dirty=true
	if G.online(): G.net.poke()
func _dest(i:Item)->ItemBox: var p:=G.player; return p.eq.back.box if p.eq.get("back") and i.box==null and p.eq.back.box.fits(i) else p.inv
func swap(i:Item,b:ItemBox)->void:
	if b in G.player.carried() or b==null:
		if loot_box and loot_box!=b: move_item(i,b,loot_box)
	else: move_item(i,b,_dest(i))
func move_item(i:Item,fr:ItemBox,to:ItemBox)->void:
	if fr==to or to==null: return
	if G.online() and to.holder is WObj and to.holder.has("field"):
		G.say(tr("Use a regular container for shared storage."),"warn"); return
	if fr==null: G.player.remove(i); to.add(i); G.ui_dirty=true; return
	if not i in fr.items: if not G.player.eq.values().has(i): return
	if to.type!="inv" and not to.fits(i): G.say(tr("It does not fit."),"warn"); return
	if to.type=="inv" and G.player.load_weight()+i.weight()>G.player.cap()*2.4: G.say(tr("Too heavy."),"warn"); return
	G.player.start(tr("Moving %s")%tr(i.d().name),.12+i.weight()*.07,_moved.bind(i,fr,to),{"clip":"interact","snd":"cloth","noise":1.6,"every":9.0})
func _box_in_reach(b:ItemBox)->bool:
	if b==null or b in G.player.carried(): return true
	if b.holder is WObj: return G.player.can_touch(b.holder) and not b.holder.st.get("locked",false)
	return boxes_near().any(func(e): return e[0]==b)
func _moved(i:Item,fr:ItemBox,to:ItemBox)->void:
	if not _box_in_reach(fr) or not _box_in_reach(to): G.say(tr("Out of reach."),"warn"); return
	if to.type!="inv" and not to.fits(i): G.say(tr("It does not fit."),"warn"); return
	if to.type=="inv" and not fr in G.player.carried() and G.player.load_weight()+i.weight()>G.player.cap()*2.4: G.say(tr("Too heavy."),"warn"); return
	if G.client() and fr.holder is WObj and fr.holder.has("field"):
		if to not in G.player.carried(): G.say(tr("Take it into your pack first."),"warn"); return
		G.net.withdraw(fr.holder,i,to!=G.player.inv); return
	if i in fr.items: fr.take(i)
	elif G.player.eq.values().has(i): G.player.remove(i)
	else: return
	to.add(i)
	if i.id=="ignitionkey" and to in G.player.carried(): G.trails.learn_car(i)
	for k in G.ground.keys(): if G.ground[k]==fr or G.ground[k]==to: G.ground_changed(k)
	G.ui_dirty=true; if G.online(): G.net.poke()
func describe(i:Item)->String:
	if i==null: return ""
	var d:=i.d(); var s:=[i.title(),tr("%.2f kg · %.1f L")%[i.weight(),i.volume()]]
	if i.cat() in ["melee","gun","tool","cloth","bag"]: s.append(tr("Condition %d%%")%int(i.cond*100))
	if i.cat()=="food": s.append(tr("Hunger -%d  Thirst %+d  %d kcal")%[int(d.get("h",0)),-int(d.get("t",0)),int(d.get("c",0))]); if float(d.get("d",9999))<900: s.append(tr("Keeps %.0f days at room temperature, %.1f days old")%[float(d.d),i.age])
	if d.has("raw"): s.append(tr("Should be cooked"))
	if i.cat()=="melee": s.append(tr("Damage %d  Reach %.1f m")%[int(d.dmg),float(d.rng)])
	if i.cat()=="gun": s.append(tr("Damage %d  Range %d m  Heard at %d m")%[int(d.dmg),int(d.rng),int(d.noise)])
	if i.cat()=="cloth": s.append(tr("Warmth %d  Protection %d%%  Rain %d%%")%[int(float(d.get("ins",0))*100),int(float(d.get("prot",0))*100),int(float(d.get("rain",0))*100)])
	if d.has("batt"): s.append(tr("Charge %d%%")%int(i.charge*100))
	if i.has("uses"): s.append(tr("%d uses left")%i.uses)
	if d.has("tags"): s.append(tr("Tool: %s")%", ".join(Array(i.tags()).map(func(t): return tr(str(t).capitalize()))))
	if d.has("skill"): s.append(tr("%s, levels %d to %d")%[tr(str(d.skill).capitalize()),int(d.lo),int(d.hi)])
	var uses:Array=G.workshop.uses.get(i.id,[])
	if not uses.is_empty():
		var names:=[]
		for rid in uses.slice(0,4): names.append(tr(G.workshop.book[rid][1]))
		s.append(tr("Used for · %s")%" / ".join(names)+(" …" if uses.size()>4 else ""))
	if i.has("bow"): s.append(tr("Hold aim to draw. Fire to release."))
	return "\n".join(s)
const PN:={"head":"Head","neck":"Neck","torso":"Upper Torso","abdomen":"Lower Torso","l_arm":"Left Arm","r_arm":"Right Arm","l_hand":"Left Hand","r_hand":"Right Hand","l_leg":"Left Leg","r_leg":"Right Leg","l_foot":"Left Foot","r_foot":"Right Foot"}
func _health(b:VBoxContainer)->void:
	var p:=G.player; var B:=p.body; var g:=GridContainer.new(); g.columns=2
	var st:=func(n:String,v:float,c:Color,t:=""): g.add_child(Kit.label(tr(n),12)); g.add_child(Kit.bar(v,100,c,130,t))
	st.call("Health",B.hp,Kit.GOOD if B.hp>50 else Kit.BAD); st.call("Hunger",B.hunger,Kit.WARN); st.call("Thirst",B.thirst,Color("6a96b0")); st.call("Fatigue",B.fatigue,Color("8a7aa8")); st.call("Stamina",B.stamina,Color("a0a86a")); st.call("Morale",B.morale,Color("b0a070")); st.call("Stress",B.stress,Color("a86a50")); st.call("Boredom",B.bored,Color("808080")); st.call("Hygiene",100-B.dirt,Color("88a8a8")); st.call("Vitamins",B.vit,Color("9ab050")); st.call("Protein",B.protein,Color("b08060"))
	g.add_child(Kit.label(tr("Body temperature"),12)); g.add_child(Kit.label("%.1f°C"%B.temp,12)); g.add_child(Kit.label(tr("Calories"),12)); g.add_child(Kit.label("%d"%int(B.cal),12)); g.add_child(Kit.label(tr("Clothing warmth"),12)); g.add_child(Kit.label("%d"%int(p.insulation()*100),12))
	if B.infected and p.level("firstaid")>=4: g.add_child(Kit.label(tr("Infection"),12,Kit.BAD)); g.add_child(Kit.bar(B.infection,100,Kit.BAD,130))
	var r:=VBoxContainer.new(); r.size_flags_horizontal=SIZE_EXPAND_FILL
	var doll:=Control.new(); doll.custom_minimum_size=Vector2(96,190); doll.draw.connect(_draw_doll.bind(doll))
	for k in Body.PARTS:
		var w:Dictionary=B.parts[k]; if w.cut<1 and w.frac<1 and not w.bite: continue
		var d:=[]
		if w.bite: d.append(tr("bite"))
		if w.deep: d.append(tr("deep wound"))
		elif w.cut>=1: d.append(tr("laceration") if w.cut>20 else tr("scratch"))
		if w.frac>=1: d.append(tr("fracture")+(tr(" (splinted)") if w.splint else ""))
		if w.bleed>.05: d.append(tr("bleeding") if w.dress<.05 else tr("dressed"))
		if w.stitched: d.append(tr("stitched"))
		if w.germ>25: d.append(tr("infected"))
		var h:=Kit.hbox([Kit.label("%s: %s"%[tr(PN[k]),", ".join(d)],12,Kit.BAD if w.bleed>.05 and w.dress<.05 or w.germ>40 else Kit.INK)],3); var bh:=HBoxContainer.new(); bh.add_theme_constant_override("separation",3)
		var missing:=PackedStringArray()
		for t in [["bandage","Bandage",w.dress<.3],["disinf","Disinfect",w.clean<.95],["suture","Stitch",w.deep and not w.stitched],["splint","Splint",w.frac>1 and not w.splint],["off","Remove",w.dress>.0]]:
			if not t[2]: continue
			var q:=Kit.button(tr(t[1]),func(): G.inter.treat(k,t[0]))
			q.disabled=t[0]!="off" and p.find(func(i): return i.has(t[0]))==null
			q.add_theme_font_size_override("font_size",11); bh.add_child(q)
			if q.disabled:
				var item:=tr({"bandage":"Bandage or ripped cloth","disinf":"Disinfectant","suture":"Suture Kit","splint":"Splint"}[t[0]])
				missing.append(item); q.tooltip_text=tr("Missing: %s")%item
		r.add_child(h); r.add_child(bh)
		if not missing.is_empty(): r.add_child(bench.label(tr("Missing: %s")%" / ".join(missing),12,Kit.WARN,205))
	if r.get_child_count()==0: r.add_child(Kit.label(tr("No injuries."),12,Kit.DIM))
	b.add_child(Kit.hbox([doll,g,Kit.scroll(r,Vector2(230,250))],14))
func _draw_doll(c:Control)->void:
	for e in [["head",Rect2(38,2,20,22)],["neck",Rect2(43,25,10,6)],["torso",Rect2(30,32,36,34)],["abdomen",Rect2(32,67,32,26)],["r_arm",Rect2(14,34,14,46)],["l_arm",Rect2(68,34,14,46)],["r_hand",Rect2(13,81,13,14)],["l_hand",Rect2(70,81,13,14)],["r_leg",Rect2(31,95,15,62)],["l_leg",Rect2(50,95,15,62)],["r_foot",Rect2(27,158,18,12)],["l_foot",Rect2(51,158,18,12)]]:
		var w:Dictionary=G.player.body.parts[e[0]]; var k:=Color("5a5850").lerp(Color("b03a28"),clampf(w.cut*.016+w.frac*.014+(.4 if w.bleed>.1 and w.dress<.1 else 0.0),0,1))
		if w.dress>.05: k=k.lerp(Color("c8c0a8"),.5)
		c.draw_rect(e[1],k); c.draw_rect(e[1],Color(0,0,0,.8),false)
func _skills(b:VBoxContainer)->void:
	var p:=G.player; b.add_child(Kit.label("%s — %s"%[p.pname,tr(G.people.o[p.occ][1])],15)); b.add_child(Kit.label(", ".join(p.traits.map(func(t): return tr(G.people.t[t][1]))) if p.traits.size() else tr("No traits"),12,Kit.DIM)); var g:=GridContainer.new(); g.columns=4; g.add_theme_constant_override("h_separation",12)
	for k in Player.SKILLS: g.add_child(Kit.label(tr(k.capitalize()),12,Color("e8dcb0") if p.boost.get(k,1.0)>1 else Kit.INK)); g.add_child(Kit.hbox([Kit.label(str(p.level(k)),12),Kit.bar(p.xp[k],Player.need(p.level(k)),Color("8a7f5c"),110,tr("%d / %d to the next level%s")%[int(p.xp[k]),int(Player.need(p.level(k))),tr(", book bonus ×%.1f")%p.boost[k] if p.boost.has(k) else ""])]))
	b.add_child(g); b.add_child(HSeparator.new()); var s:=p.stats
	b.add_child(Kit.label(tr("Survived %.1f days   Dead put down %d   Buildings explored %d   Walked %.1f km   Driven %.1f km")%[(G.time-s.born)/1440.0,G.zeds.kills,p.explored.size(),s.dist/1000,s.driven/1000],12)); var stg:=stage_of(); b.add_child(Kit.label(tr("Way of life: %s")%tr(stg[0]),12,Color("c8bfa0"))); b.add_child(Kit.label(tr(stg[1]),12,Kit.DIM))
	if not p.ach.is_empty():
		var achievements:=VBoxContainer.new()
		for a in p.ach: achievements.add_child(Kit.label("• "+tr(a),13,Kit.GOOD))
		b.add_child(Kit.scroll(achievements,Vector2(480,mini(140,p.ach.size()*24))))
## describes where the player stands; derived from the world, not a quest chain
func stage_of()->Array:
	var S:=G.sim; if S.restored.size()>0 or G.npcs.members().size()>=4: return ["Local Civilization Recovery","Restore the substation, waterworks, radio station and fuel depot, and keep your people fed."]
	if S.all("farm").any(func(o): return o.st.get("own",false)) and (S.all("gen").size()+S.all("solar").size()>0): return ["Self-Sufficiency","Grow surplus food, store energy, and find others worth trusting."]
	if G.home!=null or G.player.stats.built>=6: return ["Stabilization","Secure water and power before the grid fails. Get a vehicle running."]
	return ["Immediate Survival","Food, water, a weapon, and a door that locks."]
func _craft(b:VBoxContainer)->void:
	bench.render(b)
func _build(b:VBoxContainer)->void:
	var T:=DB.table("builds"); var gs:=[]; for r in T: if not r[2] in gs: gs.append(r[2])
	var f:=HFlowContainer.new(); for g in gs: var q:=Kit.button(tr(g),func(): bgroup=g; wins.build.refresh()); q.modulate=Color("ffe08a") if g==bgroup else Color.WHITE; f.add_child(q)
	b.add_child(f); var v:=VBoxContainer.new(); var st:=G.workshop.snapshot()
	for r in T:
		if r[2]!=bgroup: continue
		var id:="build/"+str(r[0]); var recipe:PackedStringArray=G.workshop.book[id]
		var allocation:=G.workshop.plan(recipe,st)
		var mats:=[]
		for need in allocation.needs: mats.append("%s %d/%d"%[need.label,int(need.own+need.near),need.n])
		var row:=Kit.vbox([Kit.heavy(tr(r[1]),14),bench.label("   ".join(mats) if not mats.is_empty() else tr("No materials"),12,Kit.DIM,310)],2)
		row.size_flags_horizontal=SIZE_EXPAND_FILL
		if allocation.why!="": row.add_child(bench.label(allocation.why,12,Kit.WARN,310))
		var detail:=bench.chip(tr("Materials"),bench.show.bind(id),G.workshop.goal()==id)
		var q:=Kit.button(tr("Build"),func(): shut(wins.build); G.begin_build(r[0]))
		q.disabled=allocation.why!="" and not G.god
		v.add_child(Kit.hbox([row,detail,q]))
		v.add_child(HSeparator.new())
	b.add_child(Kit.scroll(v,Vector2(508,380)))
func _car(b:VBoxContainer)->void:
	var c=car_sel; if c==null: return
	b.add_child(Kit.label(tr(c.d().name),15)); b.add_child(Kit.label(tr("Bodywork %d%%   Fuel %.1f / %.0f L   Battery charge %d%%   Trunk %.0f kg   Seats %d")%[int(c.body*100),c.fuel,float(c.d().tank),int(c.batt*100),float(c.d().trunk),int(c.d().seats)],12,Kit.DIM))
	for k in ["engine","battery","tires","brakes"]: var q:=Kit.button(tr("Repair or replace"),func(): G.inter.car_fix(c,k)); q.disabled=G.player.find(func(i): return str(i.g("part",""))==k)==null and (k=="battery" or G.player.count("scrapmetal")==0) or G.player.tool("wrench")==null; var l:=Kit.label(tr(k.capitalize()),13); l.custom_minimum_size.x=90; b.add_child(Kit.hbox([l,Kit.bar(c.parts[k],1,Kit.GOOD if c.parts[k]>.5 else (Kit.WARN if c.parts[k]>.2 else Kit.BAD),170,"%d%%"%int(c.parts[k]*100)),Kit.label("%d%%"%int(c.parts[k]*100),12),q]))
	b.add_child(Kit.label(tr("A wrench is needed. Spare parts restore most of the condition; scrap metal only patches."),11,Kit.DIM))
	if G.cars.needs_key(c):
		b.add_child(HSeparator.new())
		b.add_child(Kit.heavy(tr("No key · Hotwire"),15,Kit.WARN))
		b.add_child(Kit.label(G.cars.hotwire_hint(),13,Kit.INK))
		var hw:=Kit.button(tr("Hotwire"),G.cars.hotwire.bind(c))
		hw.disabled=not G.cars.trained() or G.player.busy()
		if not hw.disabled: Kit.highlight(hw)
		b.add_child(hw)
		if hw.disabled: b.add_child(Kit.label(tr("Find the matching key or use %s to check your skills.")%Keys.name_of("skills"),12,Kit.DIM))
	else:
		var issue:=G.cars.can_start(c)
		b.add_child(Kit.label(tr(issue) if issue!="" else tr("Press %s to start the engine.")%Keys.name_of("engine"),13,Kit.WARN if issue!="" else Kit.GOOD))
func _trade(b:VBoxContainer)->void:
	var n=trade; if n==null or not n.alive(): return
	b.add_child(Kit.label("%s   %s %d   %s %d   %s"%[n.name,tr("Trust"),int(n.trust),tr("Health"),int(n.hp),tr("Goal: %s")%tr(n.goal)],12,Color("c8bfa0"))); var a:=VBoxContainer.new(); var c:=VBoxContainer.new()
	for i in G.player.inv.items+(G.player.eq.back.box.items if G.player.eq.get("back") else []): a.add_child(Kit.hbox([Kit.button(tr("Give"),func(): _give(n,i)),Kit.label(i.title(),12)]))
	for i in n.inv.items: var v:=value(i); var q:=Kit.button(tr("Take") if n.member else tr("Ask (%d trust)")%v,func(): _ask(n,i,v)); q.disabled=not n.member and n.trust<v; c.add_child(Kit.hbox([q,Kit.label(i.title(),12)]))
	b.add_child(Kit.hbox([Kit.vbox([Kit.label(tr("Yours"),12,Kit.DIM),Kit.scroll(a,Vector2(340,320))]),Kit.vbox([Kit.label(tr("Theirs"),12,Kit.DIM),Kit.scroll(c,Vector2(340,320))])],10))
func value(i:Item)->int: return int({"food":6,"water":5,"med":14,"melee":14,"gun":60,"ammo":2,"tool":9,"bag":14,"light":10,"seed":2,"part":16,"book":8}.get(i.cat(),3)*(1.0 if not i.has("stack") else mini(i.n,8)*.7)*(1.0 if i.stage()<2 else 0.0))
func _give(n,i:Item)->void:
	if not n.alive() or not G.player.owns(i) or not G.player.reaches(n.x,n.z,n.l,2.2): return
	G.player.remove(i); n.trust=minf(100,n.trust+value(i)*(1.6 if i.cat()=="food" and n.hunger>50 or i.cat()=="water" and n.thirst>50 else .7)); if i.cat()=="melee" and (n.eq.get("primary")==null or float(i.g("dmg"))>float(n.eq.primary.g("dmg",0))): if n.eq.get("primary"): n.inv.add(n.eq.primary)
	if i.cat()=="melee" and (n.eq.get("primary")==null or float(i.g("dmg"))>float(n.eq.primary.g("dmg",0))): n.eq.primary=i; n.hum.dress(n.eq)
	else: n.inv.add(i)
	G.npcs.say(n,"Thanks. I mean it."); G.ui_dirty=true
func _ask(n,i:Item,v:int)->void:
	if not n.alive() or i not in n.inv.items or not G.player.reaches(n.x,n.z,n.l,2.2) or (not n.member and n.trust<v): return
	if not i in n.inv.items: return
	n.inv.take(i); G.player.give(i); if not n.member: n.trust-=v
	G.ui_dirty=true
func _settle(b:VBoxContainer)->void:
	if G.home==null: b.add_child(Kit.label(tr("You have no settlement. Build a Settlement Board (Construction, Settlement) where you want to live."),13)); _projects(b); return
	var food:=0.0; var water:=0.0; var beds:=0; var S:=G.storage()
	for o in S: for i in G.box_of(o).items: if i.cat()=="food" and i.stage()<2: food+=float(i.g("c",0))*i.n
	for o in G.sim.all("collect"): if Vector2(o.x-G.home.x,o.y-G.home.y).length()<26: water+=float(o.st.get("water",0))
	for o in G.sim.all("sleep"): if Vector2(o.x-G.home.x,o.y-G.home.y).length()<26: beds+=1
	var M:=G.npcs.members(); var ppl:=M.size()+1; b.add_child(Kit.label(tr("People %d   Beds %d   Food for %.1f days   Rainwater %d L   Storage units %d   Power: %s")%[ppl,beds,food/(1900.0*ppl),int(water),S.size(),tr("grid") if G.sim.grid_on() else (tr("local") if G.sim.nets.any(func(n): return n.live) else tr("none"))],13)); b.add_child(Kit.label(tr("Members use containers you built or moved within 24 m of the board."),11,Kit.DIM))
	for n in M:
		var o:=OptionButton.new(); for j in Npcs.JOBS: o.add_item(tr(j.capitalize()))
		o.selected=Npcs.JOBS.find(n.job); o.item_selected.connect(func(q): n.job=Npcs.JOBS[q]; n.path=PackedVector3Array(); n.task=""); var l:=Kit.label("%s (%s)"%[n.name,tr(G.people.o[n.occ][1])],12); l.custom_minimum_size.x=190; b.add_child(Kit.hbox([l,Kit.bar(n.hp,100,Kit.GOOD,60,tr("Health")),Kit.bar(100-n.hunger,100,Kit.WARN,60,tr("Food")),Kit.bar(100-n.thirst,100,Color("6a96b0"),60,tr("Water")),Kit.bar(n.morale,100,Color("b0a070"),60,tr("Morale")),o,Kit.label(tr(n.task.capitalize()) if n.task!="" else "",11,Kit.DIM)]))
	if M.is_empty(): b.add_child(Kit.label(tr("Nobody has joined yet. Help survivors, stock food, and have a spare bed."),12,Kit.DIM))
	_projects(b)
func _projects(b:VBoxContainer)->void:
	b.add_child(HSeparator.new()); b.add_child(Kit.label(tr("County infrastructure"),13,Color("c8bfa0")))
	for k in WorldSim.PROJECT: var P:Array=WorldSim.PROJECT[k]; var h:Dictionary=G.sim.progress.get(k,{}); b.add_child(Kit.label("%s — %s"%[tr(P[0]),tr("restored") if G.sim.restored.has(k) else ", ".join(P[1].keys().map(func(i): return "%s %d/%d"%[tr(DB.items[i].name),int(h.get(i,0)),P[1][i]]))+tr("; needs %s %d")%[tr(P[2].capitalize()),P[3]]],12,Kit.GOOD if G.sim.restored.has(k) else Kit.INK))
# ---- map --------------------------------------------------------------------------------------------------------------------
func _map(b:VBoxContainer)->void:
	if not chart: chart=preload("res://src/ui/chart.gd").new(self)
	chart.mount(b)

func _direction()->void:
	var t:=G.trails; var key:=t.current()
	var dest:=t.target(key) if t.manual_target() else Vector2.INF
	if not dest.is_finite():
		field.tracker.visible=false; field.guide_target=Vector2.INF; field.track_dir=Vector2.ZERO; field.queue_redraw()
		return
	var pos:=Vector2(G.player.x,G.player.z); var dist:=pos.distance_to(dest)
	var label:=t.title(key); var detail:="%s · %d m · %s"%[G.compass(dest.x,dest.y),roundi(dist),Keys.name_of("map")]
	var tip:=tr("Press %s to change destination.")%Keys.name_of("map")
	if t.cases.has(key):
		var o:WObj=t.cases[key]; tip=t.location(o)+"\n"+t.hint(key)+"\n"+tip
		if dist<14: detail="%s   ·   %d m"%[t.location(o),roundi(dist)]
		if G.player.can_touch(o): detail=tr("Use %s at the case")%Keys.name_of("interact")
	field.track(label,detail,dest,tip)
func note(i:Item)->void:
	var letter:=G.trails.read_letter(i.text)
	if letter.is_empty() and i.has("note") and not G.player.known.has("read/"+i.text):
		G.player.known["read/"+i.text]=true; G.trails.discover_next("")
	if wins.has("note"): shut(wins.note)
	var w:=Win.new(); layer.add_child(w); wins["note"]=w
	var text:=letter if not letter.is_empty() else Story.render(i.text) if not i.text.is_empty() else tr("A photograph of people you do not know, smiling in front of a house you might have walked past.")
	var display:=func(b):
		var paper:=Kit.surface(Color("ddcfaa"),18,Color("c3b58e"))
		var inner:=VBoxContainer.new(); inner.add_theme_constant_override("separation",10)
		var l:=Kit.label(text,16,Color("253331"))
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size=Vector2(384,85)
		inner.add_child(l)
		paper.add_child(inner); b.add_child(paper)
		if not letter.is_empty():
			var key:String=G.trails.ROADS[int(i.text.get_slice(":",1))][0]
			var show:=Kit.button(tr("Show on map"),func():
				G.trails.pin(key,true); shut(w); open("map")
				if chart: chart._switch(0); chart._choose(key)
			)
			Kit.highlight(show); b.add_child(show)
	w.setup(self,tr(i.d().name),display,size*.5-Vector2(216,140),Vector2(436,90))
	G.player.body.bored=maxf(0,G.player.body.bored-3)
const HELP:=[["Moving","WASD to move. Hold Shift to sprint. Caps Lock toggles quiet steps. Ctrl crouches: slower, but the dead hear and see you far less. Z and X turn the camera, the wheel zooms."],["Fighting","Hold the right button to aim, left button to swing or shoot. Tap right to shove. Space jumps or vaults a low fence. Fight one at a time, keep your stamina up, and hit them while they are down. Guns bring everything within hundreds of steps."],["Sound","Everything makes noise: steps, doors, hammering, engines, alarms. The dead walk to where they last heard or saw something, search, then lose interest. Close doors, draw curtains, break line of sight."],["Looting","Press E or point and press Tab. Rooms hold what you would expect: tools in garages, medicine in bathrooms and the pharmacy, seeds at the hardware store."],["Wounds","Open Health. Bandage bleeding first, then disinfect. Stitch deep wounds, splint fractures. Dirty dressings and dirty skin cause infection. Most bites carry something worse."],["Weather","Rain soaks you, wet clothes do not insulate, cold kills quietly. Shelter, dry clothes, a fire or a powered house will warm you."],["Power and water","The grid and the mains will fail. Fridges stop, food spoils, taps run dry. Store water early, build rain collectors, find a generator and its manual."],["Building","Open Construction, pick a blueprint, click to place. You can move most furniture. Barricade windows with a hammer, planks and nails."],["Food","Till garden plots in season, water them, harvest at 100%. Pickle, dry or freeze surplus. Hens need feed. Traps and rods work near trees and water."],["People","Survivors have their own needs. Treat wounds, share food, earn trust. A Settlement Board lets them join and take jobs."],["The county","The substation, waterworks, radio station and fuel depot can be repaired with the right parts and skills. Everyone benefits, including you."],["Time","Tab-row buttons or the period key change speed, P pauses. Sleep in a proper bed. The game autosaves every twelve hours and when you wake; F5 saves."]]
func _help(b:VBoxContainer)->void:
	var v:=VBoxContainer.new()
	var extras:=[
		[tr("First three days"),tr("Start at the nearest cabinet. Open Uses, pick a recipe, then Track recipe. Diamonds show what to bring back. Nearby supplies count until you leave the room.")],
		[tr("Quiet weapons"),tr("Chip a knife from two stones. Point at grass and press Tab for deadwood. Rip a spare garment and twist a bowstring, then shape a field bow and arrows. Hold aim to draw and fire to loose. Switch arrows with %s.")%Keys.name_of("reload")],
		[tr("Practice Target"),tr("Practice from at least three metres. The first six hits each day train your aim. Pick arrows up at the base.")],
		[tr("County map"),tr("Follow solid lines along roads. Dashes show direction off-road.")],
		[tr("Local leads"),tr("%s opens the map. Choose a lead or click to set a waypoint. Check a neighbor’s bag for a marked key and supplies. Collect the key to locate a car.")%Keys.name_of("map")],
		[tr("Look inside"),tr("Face a clear window and hold %s to inspect the room. A drawn curtain blocks the view. Release to return outside.")%Keys.name_of("peek")],
		[tr("Toss a lure"),tr("On foot, aim at open ground and press %s to throw a pebble or tin. Without one, press it on dry land to gather stones. A running zombie can be interrupted with a shove.")%Keys.name_of("horn")],
		[tr("Multiplayer"),tr("Open your room from the pause menu. Send a code for the network you share. Press Enter to chat.")]
	]
	for h in extras:
		v.add_child(Kit.heavy(h[0],15,Kit.WARN))
		var hint_text:=Kit.label(h[1],14); hint_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; hint_text.custom_minimum_size.x=610; v.add_child(hint_text)
	for h in HELP: v.add_child(Kit.label(tr(h[0]),14,Color("c8bfa0"))); var l:=Kit.label(tr(h[1]),14); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x=610; v.add_child(l)
	b.add_child(Kit.scroll(v,Vector2(640,440)))
func _room(b:VBoxContainer)->void:
	var n:=G.net
	if not G.online():
		b.add_child(Kit.button(tr("Open to friends (multiplayer)"),func(): app.open_room(true)))
		b.add_child(Kit.button("开启 Funnel 公网房间",func(): app.open_room(true,true),"通过 Tailscale 对公网开放本局，仅与可信朋友分享链接。"))
		return
	var who:=[n.me]+n.mates.values().map(func(m): return m.name)
	var roster:=Kit.label(tr("In this room (%d): %s")%[who.size(),", ".join(who)],13,Kit.GOOD)
	roster.custom_minimum_size.x=300; roster.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; b.add_child(roster)
	if not G.client():
		var invite_button:=Kit.button(tr("Invite friends"),invite); Kit.highlight(invite_button)
		b.add_child(Kit.hbox([invite_button,Kit.button(tr("Close the room"),func():
			if wins.has("invite"): shut(wins.invite)
			n.stop(); wins.pause.refresh()
		)]))
	b.add_child(HSeparator.new())

func invite()->void:
	if not G.online() or G.client(): return
	if wins.has("invite"): wins.invite.move_to_front(); wins.invite.refresh(); return
	var w:=Win.new(); wins.invite=w; layer.add_child(w)
	w.setup(self,tr("Invite friends"),_invitations,size*.5-Vector2(310,210),Vector2(620,250))

func _invitations(b:VBoxContainer)->void:
	if not G.online() or G.client(): return
	var n:=G.net
	if n.web_room:
		b.add_child(Kit.heavy("Funnel 公网房间",17,Kit.AMBER))
		b.add_child(Kit.label("朋友不需要安装 Tailscale。使用同版游戏，在联机页粘贴链接并测试连接。",14))
		var result:=Kit.label("仅发送给可信朋友，关房后链接失效。",13,Kit.DIM); b.add_child(result)
		b.add_child(Kit.hbox([Kit.button("复制公网邀请链接",func():
			DisplayServer.clipboard_set(n.funnel.url); result.text="已复制，请朋友粘贴到联机页。"
		),Kit.button("测试公网回连",func():
			result.text="正在检查公网回连…"
			var verdict:String=await n.probe(n.funnel.url)
			if is_instance_valid(result): result.text=verdict
		),Kit.button("返回游戏",func():
			shut(wins.invite)
			if wins.has("pause"): shut(wins.pause)
		)]))
		return
	var help:=Kit.label(tr("On the same network, friends can click your room. Otherwise copy the code for the network you share."),14)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; help.custom_minimum_size.x=570; b.add_child(help)
	var entries:=n.host_addresses.duplicate(true)
	if n.wan!="": entries.push_front([n.wan,"Internet",0])
	var list:=VBoxContainer.new()
	var status:=Kit.label("",14,Kit.GOOD)
	for row in entries:
		var code:=Net.Invite.code(row[0],n.active_port)
		if code=="": continue
		var title:=Kit.label(tr(row[1]),14,Kit.AMBER if row[1]=="Tailscale" else Kit.DIM)
		title.custom_minimum_size.x=135
		var display:=Kit.heavy(code,15)
		var copy:=Kit.button(tr("Copy invite"),func():
			DisplayServer.clipboard_set(code)
			status.text=tr("Copied. Your friend can paste it in Multiplayer.")
		)
		var strip:=Kit.hbox([title,display,Kit.spacer(),copy])
		strip.tooltip_text="%s:%d"%[row[0],n.active_port]
		list.add_child(strip)
	if list.get_child_count()==0: list.add_child(Kit.label(tr("No connected IPv4 adapter."),14,Kit.WARN))
	b.add_child(Kit.scroll(list,Vector2(590,clampi(39*list.get_child_count(),45,172))))
	b.add_child(status)
	var guide:=Kit.label(tr("For remote play, both players need a connection to the same virtual network. See Multiplayer → Remote play guide."),13,Kit.DIM)
	guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; guide.custom_minimum_size.x=566; b.add_child(guide)
	if n.up_msg!="":
		var info:=Kit.label(n.up_msg,13,Kit.WARN); info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size.x=560; b.add_child(info)
	var advanced:=Kit.button(tr("Advanced · Request router mapping"),func(): n.open_wan(); wins.invite.refresh(),tr("Asks your router (UPnP) to forward UDP port %d to this computer until the room closes.")%n.active_port)
	advanced.disabled=n.mapped or n.mapping_pending
	b.add_child(Kit.hbox([Kit.button(tr("Refresh"),func(): n.host_addresses=Net.Invite.adapters(); wins.invite.refresh()),advanced,Kit.spacer(),Kit.button(tr("Resume"),func():
		shut(wins.invite)
		if wins.has("pause"): shut(wins.pause)
	)]))
func _pause(b:VBoxContainer)->void:
	_room(b)
	if G.client():
		for e in [[tr("Resume"),func(): shut(wins.pause)],[tr("Settings"),func(): app.show_settings()],[tr("Survival Guide"),func(): open("help")],[tr("Leave the room"),func(): app.to_menu()]]: b.add_child(Kit.button(e[0],e[1]))
		b.add_child(Kit.label(tr("The host saves the world and your character."),11,Kit.DIM)); return
	b.add_child(Kit.button(tr("Resume"),func(): shut(wins.pause)))
	b.add_child(Kit.button(tr("Save"),_save_leave.bind(false,false)))
	var slots:=HBoxContainer.new()
	for s in ["save1","save2","save3"]:
		var btn:=Kit.button(tr("Slot %s")%s.right(1),_to_slot.bind(s))
		btn.size_flags_horizontal=SIZE_EXPAND_FILL
		if FileAccess.file_exists(Game.save_path(s)):
			var m:=ConfigFile.new(); m.load(Game.save_path(s)+".meta"); btn.tooltip_text=str(m.get_value("m","name",""))
		slots.add_child(btn)
	b.add_child(slots)
	b.add_child(Kit.button(tr("Load game"),func(): app.show_load()))
	b.add_child(Kit.button(tr("Settings"),func(): app.show_settings()))
	b.add_child(Kit.button(tr("Survival Guide"),func(): open("help")))
	b.add_child(Kit.button(tr("Save and quit to menu"),_save_leave.bind(true,false)))
	b.add_child(Kit.button(tr("Save and exit game"),_save_leave.bind(false,true)))
var overwrite_slot:=""
var overwrite_limit:=0
func _to_slot(s:String)->void:
	if FileAccess.file_exists(Game.save_path(s)) and not G.belongs_here(s) and (overwrite_slot!=s or Time.get_ticks_msec()>overwrite_limit):
		overwrite_slot=s; overwrite_limit=Time.get_ticks_msec()+4500
		message(tr("Press the same slot again to replace a different world."),"warn"); return
	overwrite_slot=""
	if not G.save_game(s,true): message(tr("Saving failed."),"bad"); return
	message(tr("Game saved."),"good"); shut(wins.pause)
func _save_leave(to_menu:bool,quit:bool)->void:
	if not G.save_game(G.slot): message(tr("Saving failed."),"bad"); return
	if to_menu: app.to_menu()
	elif quit: app.shutdown()
	else: message(tr("Game saved."),"good"); shut(wins.pause)
func death()->void:
	for w in wins.keys():
		if wins.has(w): shut(wins[w])
	black.color=Color(0,0,0,0); var tw:=create_tween(); tw.tween_interval(2.5); tw.tween_property(black,"color:a",.82,2.0); var p:=G.player; var s:=p.stats; var d:float=(G.time-s.born)/1440.0
	over=PanelContainer.new(); over.set_anchors_and_offsets_preset(PRESET_CENTER); over.grow_horizontal=GROW_DIRECTION_BOTH; over.grow_vertical=GROW_DIRECTION_BOTH; var v:=Kit.vbox([Kit.label(tr("%s is dead")%p.pname,24,Color("c86a54")),Kit.label(tr("Killed by %s")%tr(p.body.cause if p.body.cause!="" else "wounds"),14,Kit.DIM),HSeparator.new(),Kit.label(tr("Survived %d days and %d hours as a %s")%[int(d),int(fmod(d,1.0)*24),tr(G.people.o[p.occ][1])],15)],6)
	for t in [tr("Dead put down: %d")%G.zeds.kills,tr("Buildings explored: %d of %d")%[p.explored.size(),G.g.blds.size()-1],tr("Things built: %d   Things crafted: %d   Meals: %d   Crops harvested: %d")%[s.built,s.crafted,s.meals,s.harvest],tr("Walked %.1f km, drove %.1f km, fired %d shots")%[s.dist/1000,s.driven/1000,s.shots],tr("Settlement members left behind: %d")%G.npcs.members().size()]: v.add_child(Kit.label(t,13))
	var best:=Player.SKILLS.duplicate(); best.sort_custom(func(a,b): return p.level(a)>p.level(b)); v.add_child(Kit.label(tr("Best skills: %s")%", ".join(best.slice(0,3).map(func(k): return "%s %d"%[tr(k.capitalize()),p.level(k)])),13)); v.add_child(Kit.label(tr("Milestones"),13,Color("c8bfa0")))
	for a in p.ach: v.add_child(Kit.label("• "+tr(a),12,Kit.GOOD))
	if p.ach.is_empty(): v.add_child(Kit.label(tr("None this time."),12,Kit.DIM))
	if G.online() or (int(G.cfg.permadeath)==0 and p.known.has("rest_site")):
		v.add_child(Kit.button(tr("Respawn at bed") if G.rest_site() else tr("Carry on as someone new"),_again))
	v.add_child(Kit.button(tr("Back to menu"),func(): app.to_menu())); over.add_child(v); over.modulate.a=0; add_child(over); var t2:=create_tween(); t2.tween_interval(3.6); t2.tween_property(over,"modulate:a",1.0,1.2)
func _again()->void:
	if over: over.queue_free(); over=null
	var tw:=create_tween(); tw.tween_property(black,"color:a",0.0,1.0); G.respawn(G.net.my_ch if G.online() and not G.net.my_ch.is_empty() else Net.sheet(G.player))
# ---- developer tools -----------------------------------------------------------------------------------------------------------
var console
func _debug(b:VBoxContainer)->void:
	if not console: console=preload("res://src/ui/test_console.gd").new(self)
	console.render(b)
func _legacy_debug(b:VBoxContainer)->void:
	b.add_child(Kit.heavy("触发世界事件",15,Kit.WARN))
	var names:={"car_alarm":"车辆警报","house_alarm":"建筑警报","gunfire":"远处枪声","horde":"尸群迁移","heli":"直升机","cache":"补给箱","distress":"求救信号","survivor":"幸存者来访","outage":"停电","siren":"风暴警报"}
	var events:=GridContainer.new(); events.columns=5
	for key in names:
		var button:=Kit.button(names[key],G.sim.run_event.bind(key))
		button.custom_minimum_size.x=144; events.add_child(button)
	b.add_child(events)
	b.add_child(Kit.label("事件会按当前地点和世界条件选择目标，车辆警报需要附近有可用车辆。",12,Kit.DIM))
	b.add_child(Kit.heavy("测试套装",15,Kit.WARN))
	b.add_child(Kit.hbox([
		Kit.button("建造工具",func(): kit(["hammer","saw","shovel","screwdriver","wrench","propane"],["plank","nails","screws","wire","scrapmetal","sheetmetal"])),
		Kit.button("食品与饮水",func(): kit(["waterbottle","canopener","kitchenknife","beans","soup","stew"],[])),
		Kit.button("武器与弹药",func(): kit(["pistol","shotgun","rifle","axe","backpack"],["ammo9","shells","ammo308","bandage"])),
		Kit.button("医疗用品",func(): kit(["suture","disinfectant","splint"],["bandage","rag"])),
		Kit.button("性能数据",func(): dbg=not dbg; dbgl.text=""; draw_dbg.queue_redraw())
	]))
	b.add_child(Kit.label("测试会改变当前世界。长时间模拟前，可在时间页先保存独立副本。",12,Kit.DIM))
func kit(one:Array,stack:Array)->void:
	for i in one: var it:=Item.make(i); it.water=float(it.g("cap",0)) if it.cat()=="water" else 0.0; G.player.inv.add(it)
	for i in stack: G.player.inv.add(Item.make(i,40))
	G.ui_dirty=true
func _wx(t:String)->void: var s:=G.sim; s.type=t; s.left=400; s.cloud=0.1 if t=="clear" else .95; s.rain=0.0 if t in ["clear","fog"] else (1.0 if t=="storm" else .6); s.fog=1.0 if t=="fog" else 0.0; s.storm=t=="storm"; s.gr=s.rain; s.gf=s.fog; s.gc=s.cloud
func spawn_z(n:int)->void:
	var c:=0; for q in n*30: if c<n: var x:=int(G.player.x+randf_range(-32,32)); var y:=int(G.player.z+randf_range(-32,32)); if Grid.inside(x,y) and G.nav.star.has_point(Grid.ci(x,y)) and Vector2(x-G.player.x,y-G.player.z).length()>5: G.zeds.spawn(x+.5,y+.5,0); c+=1
func _debug_text()->void:
	var z:={}; for a in G.zeds.L: var k:String=Zeds.NAMES[a.st]; z[k]=int(z.get(k,0))+1
	var R:=RenderingServer; var e:=G.perf; dbgl.text="FPS %d  frame %.1f ms  gpu %.1f ms  draw calls %d  prims %dk\nus/step: player %d  zombies %d  people+cars %d  sim %d\nzombies near %d %s  county total %d  hordes %d  corpses %d\nsurvivors %d  chunks %d (+%d pending)  objects %d  nav points %d  path cache %d\nday %.2f %s  T %.1f  rain %.2f fog %.2f snow %.2f wet %.2f  overgrowth %.2f\ngrid %s (fails d%.1f)  water %s (d%.1f)  local nets %s\ntension %.0f  threat %d  last: %s"%[Engine.get_frames_per_second(),Performance.get_monitor(Performance.TIME_PROCESS)*1000,R.viewport_get_measured_render_time_gpu(G.stage.vp.get_viewport_rid()),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)/1000,e.get("player",0),e.get("zeds",0),e.get("actors",0),e.get("sim",0),G.zeds.L.size(),z,G.zeds.total(),G.zeds.hordes.size(),G.zeds.corpses.size(),G.npcs.L.size(),G.view.chunks.size(),G.view.pending(),G.g.objs.size(),G.nav.star.get_point_count(),G.nav.cache.size(),G.sim.day(),G.sim.type,G.sim.temp,G.sim.gr,G.sim.gf,G.sim.snow,G.sim.wet,G.sim.over,G.sim.grid_on(),G.sim.power_day,G.sim.water_on(),G.sim.water_day,G.sim.nets.map(func(n): return "%s %.1f/%.1fkW"%["live" if n.live else "dead",n.supply,n.load]),G.sim.tension,int(G.threat),G.sim.log[-1][1] if G.sim.log.size() else ""]
	R.viewport_set_measure_render_time(G.stage.vp.get_viewport_rid(),true)
func _draw_debug()->void:
	if G==null or G.player==null: return
	var S:=G.stage
	if density: for y in range(int(G.player.z/16)-2,int(G.player.z/16)+3): for x in range(int(G.player.x/16)-3,int(G.player.x/16)+4): if x>=0 and y>=0 and x<G.zeds.RW and y<G.zeds.RW: var q:=S.to_screen(Vector3(x*16+8,0,y*16+8)); draw_dbg.draw_string(Kit.theme.default_font,q,"%.1f  h%.0f"%[G.zeds.pop[y*G.zeds.RW+x],G.sound_heat[y*G.zeds.RW+x]],HORIZONTAL_ALIGNMENT_CENTER,-1,13,Color.ORANGE)
	if not dbg: return
	for q in G.rings: var t:float=G.real-q[3]; if t<1.2: _circle(q[0],q[1],q[2]*minf(1,t*2.0+.2),Color(.4,.8,1,1-t/1.2))
	_circle(G.player.x,G.player.z,G.sight_to_player(),Color(1,1,.4,.5))
	for a in G.zeds.L:
		if absf(a.x-G.player.x)+absf(a.z-G.player.z)>34: continue
		var s:=S.to_screen(Vector3(a.x,a.l*3+2.1,a.z)); var c:Color=[Color.GRAY,Color.GRAY,Color.YELLOW,Color.ORANGE,Color.RED,Color.MAGENTA,Color.CYAN,Color.GRAY,Color.WHITE][a.st]; draw_dbg.draw_string(Kit.theme.default_font,s,"%s %.1f"%[Zeds.NAMES[a.st],a.aware],HORIZONTAL_ALIGNMENT_LEFT,-1,10,c); var b:=S.to_screen(Vector3(a.x,a.l*3+1,a.z)); draw_dbg.draw_line(b,S.to_screen(Vector3(a.x+sin(a.yaw)*1.4,a.l*3+1,a.z+cos(a.yaw)*1.4)),c); for i in range(maxi(a.pi,1),a.path.size()): draw_dbg.draw_line(S.to_screen(a.path[i-1]),S.to_screen(a.path[i]),Color(c,.4))
	for n in G.npcs.L: var s:=S.to_screen(Vector3(n.x,n.y+2.4,n.z)); draw_dbg.draw_string(Kit.theme.default_font,s,"%s [%s] hp%d h%d t%d"%[n.name,n.task,n.hp,n.hunger,n.thirst],HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color.LIGHT_GREEN); for i in range(maxi(n.pi,1),n.path.size()): draw_dbg.draw_line(S.to_screen(n.path[i-1]),S.to_screen(n.path[i]),Color(.4,1,.4,.6))
	for k in G.view.chunks: var x:int=k%128*16; var y:int=k/128*16; draw_dbg.draw_polyline([S.to_screen(Vector3(x,0,y)),S.to_screen(Vector3(x+16,0,y)),S.to_screen(Vector3(x+16,0,y+16))],Color(1,1,1,.12))
func _circle(x:float,z:float,r:float,c:Color)->void:
	var P:=PackedVector2Array()
	for a in 33: P.append(G.stage.to_screen(Vector3(x+cos(a*TAU/32)*r,G.player.y+.05,z+sin(a*TAU/32)*r)))
	draw_dbg.draw_polyline(P,c)
