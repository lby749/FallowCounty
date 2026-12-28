extends RefCounted
## Field map and survivor annotations. No world RNG is consumed by opening the map.
var ui:UI
var G:Game
var tab:=0
var mapz:=2.16
var mapo:=Vector2(Grid.W*.5,Grid.H*.5)
var base:ImageTexture
var canvas:Control
var side:VBoxContainer
var note:LineEdit
var rows:=[]
var last:=Vector2.ZERO
var v:=-1
var moved:=false
var pressed:=false
var press_at:=Vector2.ZERO
var selection:=""
var list_scroll:ScrollContainer
var list_origin:=Vector2.INF
var list_state:=0
var tabs:=[]
var last_refresh:=0.0
var map_mouse:=Vector2.INF
const Atlas=preload("res://src/world/atlas.gd")
const PAPER:=Color("cfc6aa")
const BLACK:=Color("273838")
const COPPER:=Color("b74e2f")
const GREEN:=Color("427665")
const BLUE:=Color("3d6674")
const DARK:=Color("142227")
const MAP_SIZE:=Vector2(674,496)
func _init(u:UI)->void:
	ui=u; G=u.G
var summit:=Vector2.ZERO
var summit_h:=0.
func _terrain()->void:
	var im:=Image.create(Grid.W,Grid.H,false,Image.FORMAT_RGBA8)
	var colors:=[Color("94a37e"),Color("9dab86"),Color("b7ad87"),Color("a6a47b"),Color("f0dfba"),Color("bdb69e"),Color("decda9"),Color("cabaab"),Color("c9c1a6"),Color("ae9f7c")]
	for y in Grid.W:
		for x in Grid.W:
			var i:=y*Grid.W+x; var kind:=G.g.terr[i]
			var col:Color=Color("70959a") if kind==30 else colors[mini(9,kind)]
			if kind==4 and x>0 and y>0 and x<Grid.W-1 and y<Grid.H-1:
				if G.g.terr[i-1]!=4 or G.g.terr[i+1]!=4 or G.g.terr[i-Grid.W]!=4 or G.g.terr[i+Grid.W]!=4: col=Color("938871")
			im.set_pixel(x,y,col.darkened((hash(i*2237)&63)*.00086))
	for tree in G.view.gen_trees:
		if tree[5]>0: im.set_pixel(int(tree[1]),int(tree[2]),Color("708963"))
	if not G.g.ridge.is_empty():
		for j in range(1,Grid.RDEPTH-1):
			for i in range(1,Grid.RWIDTH-1):
				var at:=G.g.ridge_at+Vector2i(i,j)
				var h:=G.g.altitude(at.x,at.y)
				if h<.4: continue
				if h>summit_h: summit_h=h; summit=Vector2(at)
				var west:=G.g.altitude(at.x-1,at.y); var north:=G.g.altitude(at.x,at.y-1)
				var c:=im.get_pixel(at.x,at.y).lerp(Color("ac9677"),smoothstep(0.,9.,h)).lerp(Color("f3f1df"),smoothstep(9.,19.,h))
				c=c.darkened(clampf((west+north-2.*h)*.16,-.12,.24))
				if int(h/5.)!=int(west/5.) or int(h/5.)!=int(north/5.): c=c.lerp(Color("523e2a"),.55)
				im.set_pixel(at.x,at.y,c)
	base=ImageTexture.create_from_image(im)
func mount(b:VBoxContainer)->void:
	var t:=G.trails
	if base==null: _terrain()
	selection=t.current(); tab=3 if selection.begins_with("zone/") else (1 if selection.begins_with("@") else (2 if selection in ["rest","start","home","waypoint","vehicle","supply"] else 0))
	if selection.begins_with("fm/"): tab=4
	if selection.begins_with("camp/"): tab=2
	var p:=Vector2(G.player.x,G.player.z)
	if selection!="" and t.target(selection).is_finite(): _fit_points(p,t.target(selection))
	else: mapo=p; mapz=2.45
	var frame:=Kit.surface(Kit.WELL,3); canvas=Control.new(); canvas.custom_minimum_size=MAP_SIZE
	canvas.clip_contents=true; canvas.mouse_default_cursor_shape=Control.CURSOR_CROSS
	canvas.draw.connect(draw); canvas.gui_input.connect(input)
	canvas.mouse_exited.connect(func(): map_mouse=Vector2.INF; pressed=false; if is_instance_valid(canvas): canvas.queue_redraw())
	frame.add_child(canvas)
	var journal:=VBoxContainer.new(); journal.custom_minimum_size.x=325; journal.add_theme_constant_override("separation",8)
	tabs=[]
	for index in 5:
		var btn:=Kit.button(tr(["Local leads","Recovery","Places","Regions","Bulletins"][index]),_switch.bind(index))
		btn.visible=(index!=3 or G.gen.world!=0) and (index!=4 or G.outbreak.last_report>=0)
		btn.add_theme_font_size_override("font_size",12); btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL; tabs.append(btn)
	journal.add_child(Kit.hbox(tabs,4)); side=VBoxContainer.new(); journal.add_child(side)
	b.add_child(Kit.hbox([frame,journal],12))
	note=LineEdit.new(); note.name="note"; note.max_length=32; note.placeholder_text=tr("Drop a pin or type a note"); note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	note.text_submitted.connect(func(_s): note.release_focus())
	b.add_child(Kit.hbox([note,Kit.button(tr("Centre on me"),_centre),Kit.button(tr("Show county"),_all),Kit.button(tr("Hide route"),_clear)]))
	b.add_child(Kit.label(tr("Drag to pan. Scroll to zoom. Right-click to erase a mark."),12,Kit.DIM))
	rebuild()
func _fit_points(a:Vector2,b:Vector2)->void:
	mapo=(a+b)*.5
	mapz=clampf(minf(520.0/(absf(a.x-b.x)+34.0),376.0/(absf(a.y-b.y)+36.0)),(MAP_SIZE.y-4.)/Grid.H,3.3)
	_clamp_map()
func _clamp_map()->void:
	var limit:=Vector2(minf(Grid.W*.5,MAP_SIZE.x*.48/mapz),minf(Grid.W*.5,MAP_SIZE.y*.48/mapz))
	mapo=mapo.clamp(limit,Vector2(Grid.W,Grid.H)-limit)
func _centre()->void:
	mapo=Vector2(G.player.x,G.player.z); mapz=maxf(3.2,mapz); _clamp_map(); canvas.queue_redraw()
func _all()->void: mapo=Vector2(Grid.W*.5,Grid.H*.5); mapz=(MAP_SIZE.y-4.)/Grid.H; canvas.queue_redraw()
func _clear()->void: selection=""; G.trails.pin(""); rebuild()
func _switch(i:int)->void:
	tab=i; selection=G.trails.current(); rebuild()
	if i==3: _all()
	if i==4: news()
func news()->void:
	if G.outbreak.last_report<0: return
	tab=4; selection="fm/"+str(G.outbreak.last_report); rebuild(); _all()
func _choose(key:String)->void:
	var target:=G.trails.target(key)
	if not target.is_finite(): return
	selection=key; G.trails.pin(key,true)
	_fit_points(Vector2(G.player.x,G.player.z),target)
	rebuild()
func _marks()->Array:
	return G.marks+G.player.known.notes
func _mark(index:int)->void:
	if index>=_marks().size(): return
	G.player.known.waypoint=Vector2(_marks()[index][0],_marks()[index][1]); _choose("waypoint")
func _wrap(s:String,c:Color,sz:=13)->Label:
	var l:=Kit.label(s,sz,c); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x=307; return l
func rebuild()->void:
	if not is_instance_valid(side): return
	v=G.trails.version
	list_origin=Vector2(G.player.x,G.player.z)
	list_state=hash([G.sim.progress,G.sim.restored,G.marks])
	var previous:=list_scroll.scroll_vertical if is_instance_valid(list_scroll) else 0
	for c in side.get_children(): side.remove_child(c); c.queue_free()
	for i in tabs.size():
		var b:Button=tabs[i]
		b.add_theme_stylebox_override("normal",Kit.box(Color("514535") if tab==i else DARK,Kit.WARN if tab==i else Kit.LINE,5))
		b.add_theme_color_override("font_color",Kit.WARN if tab==i else Kit.DIM)
	var t:=G.trails; var p:=G.player; var pos:=Vector2(p.x,p.z)
	rows=[]
	if tab==0:
		rows=p.known.trails.filter(func(k): return t.cases.has(k))
		rows.sort_custom(func(a,b): return (not t.completed(a) and t.completed(b)) if t.completed(a)!=t.completed(b) else t.target(a).distance_squared_to(pos)<t.target(b).distance_squared_to(pos))
	elif tab==1:
		for k in t.stations: rows.append("@"+k)
	elif tab==4:
		for i in range(G.outbreak.last_report,-1,-1): rows.append("fm/"+str(i))
	elif tab==3:
		for index in G.gen.regions().size(): rows.append("zone/"+str(index))
	else:
		rows.append_array(t.camps.keys())
		for k in ["rest","home","start","vehicle","waypoint","supply"]:
			if t.target(k).is_finite(): rows.append(k)
	var visited:=int(p.stats.get("finds",0))
	var header:=tr("Visited %d · Searched %d/%d")%[p.explored.size(),visited,t.cases.size()]
	if tab==4: header="FM 91.4   /   "+tr("Local news")+"     "+str(rows.size())
	if tab==3: header=G.gen.label()+"   /   "+G.gen.region_name(G.gen.region_id(p.x,p.z))
	side.add_child(Kit.label(header,13,Kit.DIM))
	var group:=VBoxContainer.new(); group.add_theme_constant_override("separation",4)
	for i in rows.size():
		var key:String=rows[i]; var at:=t.target(key)
		if not at.is_finite(): continue
		var dist:=roundi(pos.distance_to(at)); var done:=t.completed(key)
		var pre:="%02d"%[i+1] if tab in [0,3] else ""
		var button:=Kit.button("",_choose.bind(key))
		var caption:=t.title(key)
		button.text=(pre+"   " if not pre.is_empty() else "")+caption+"    ·    %d m"%dist
		if tab==4:
			var index:=int(key.substr(3))
			button.text=G.outbreak.stamp(index)+"  "+G.outbreak.headline(index)
			button.add_theme_font_size_override("font_size",12)
		button.clip_text=true; button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		button.icon=Kit.line_icon("check" if done else ("pin" if key==selection else "compass"),17,Kit.GOOD if done else (Kit.WARN if key==selection else Kit.DIM))
		button.add_theme_constant_override("h_separation",8)
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT; button.custom_minimum_size=Vector2(285,35)
		if key==selection:
			button.add_theme_stylebox_override("normal",Kit.box(Color("453a2d"),Kit.WARN,6))
			button.add_theme_color_override("font_color",Kit.WARN)
		button.tooltip_text=t.title(key)+"   "+str(dist)+" m"
		if tab==3: button.tooltip_text+="\n"+tr(G.gen.regions()[i][3])
		group.add_child(button)
	if tab==2:
		for i in _marks().size():
			var m:Array=_marks()[i]; var btn:=Kit.button(tr(str(m[2]))+"   ·   %d m"%pos.distance_to(Vector2(m[0],m[1])),_mark.bind(i))
			btn.clip_text=true; group.add_child(btn)
	if group.get_child_count()==0: group.add_child(_wrap(tr("The signs of life you find will appear here."),Kit.DIM))
	list_scroll=Kit.scroll(group,Vector2(320,222)); side.add_child(list_scroll)
	if previous>0: list_scroll.set_deferred("scroll_vertical",previous)
	side.add_child(HSeparator.new())
	var detail:=VBoxContainer.new()
	var show:=selection if selection in rows else ""
	if show!="":
		var heading:=Kit.heavy(t.title(show),17,Kit.WARN); heading.clip_text=true
		detail.add_child(heading)
		if tab==0:
			var o:WObj=t.cases[show]
			detail.add_child(_wrap(t.location(o)+"   /   "+(tr(t.TITLES[o.st.risk]) if o.st.locked else tr("Checked")),Kit.GOOD))
			detail.add_child(_wrap(t.hint(show),Kit.INK))
		elif tab==1:
			var k:=show.substr(1); var proj:Array=WorldSim.PROJECT[k]
			var text:=tr("Service restored") if t.completed(show) else tr("Bring these parts and use the control panel on site.")
			if not t.completed(show):
				var parts:PackedStringArray=[]
				for id in proj[1]:
					parts.append("%s %d/%d"%[tr(DB.items[id].name),int(G.sim.progress.get(k,{}).get(id,0)),proj[1][id]])
				text+="\n"+", ".join(parts)+"\n"+tr(proj[2].capitalize())+" %d / %d"%[p.level(proj[2]),proj[3]]
			detail.add_child(_wrap(text,Kit.INK))
		elif tab==4:
			var index:=int(show.substr(3))
			detail.add_child(_wrap(G.outbreak.stamp(index)+"   ·   "+G.outbreak.headline(index),Kit.CYAN))
			detail.add_child(_wrap(G.outbreak.report(index),Kit.INK,14))
			detail.add_child(Kit.button(tr("Mark reported location"),_choose.bind(show)))
		elif tab==3:
			var place_:Array=G.gen.regions()[int(show.get_slice("/",1))]
			detail.add_child(_wrap(tr(place_[3]),Kit.INK,14))
			detail.add_child(_wrap(tr(Atlas.DESCRIPTIONS[G.gen.world]),Kit.DIM))
		elif t.camps.has(show):
			var tent:WObj=t.camps[show]
			var residents:=G.npcs.L.filter(func(n): return not n.member and n.quest.get("camp",-1)==tent.id)
			detail.add_child(_wrap(tr("Residents %d · Aid %d/3")%[residents.size(),tent.st.relief],Kit.GOOD))
			detail.add_child(_wrap(tr("Trade with the residents or rest at a tent. Bring supplies to the camp."),Kit.INK))
			detail.add_child(_wrap(G.inter.request_text(tent),Kit.WARN))
		elif show=="rest": detail.add_child(_wrap(tr("Your personal respawn point. Sleep in another bed to move it."),Kit.INK))
		elif show=="supply": detail.add_child(_wrap(tr("Likely source. Contents vary."),Kit.DIM))
		else: detail.add_child(_wrap(tr({"vehicle":"Last known parking spot. Use the matching key, then start the engine.","start":"Return to your starting neighborhood.","home":"Return to your settlement board.","waypoint":"Use the map to move this waypoint."}[show]),Kit.DIM))
	else:
		detail.add_child(_wrap(tr("Select a destination to show its direction and distance."),Kit.INK,14))
		detail.add_child(_wrap(tr("Notes and broadcasts uncover new locations.") if tab==0 else tr("Bring these parts and use the control panel on site.") if tab==1 else (tr(Atlas.DESCRIPTIONS[G.gen.world]) if tab==3 else tr("Use the map to move this waypoint.")),Kit.DIM))
	side.add_child(Kit.scroll(detail,Vector2(320,171)))
	canvas.queue_redraw()

func point(pos:Vector2)->Vector2: return (pos-mapo)*mapz+canvas.size*.5
func inverse(pos:Vector2)->Vector2: return (pos-canvas.size*.5)/mapz+mapo
func input(e:InputEvent)->void:
	if e is InputEventMouseMotion:
		map_mouse=e.position
		if e.button_mask&MOUSE_BUTTON_MASK_MIDDLE or (pressed and e.button_mask&MOUSE_BUTTON_MASK_LEFT):
			if not moved and press_at.distance_to(e.position)>4: moved=true
			if moved or e.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
				mapo-=e.relative/mapz; _clamp_map()
		canvas.queue_redraw()
	if not e is InputEventMouseButton: return
	canvas.accept_event()
	var pos:=inverse(e.position)
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
			if not e.pressed: return
			mapz=clampf(mapz*(1.16 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.16),(MAP_SIZE.y-4.)/Grid.H,11.0)
			mapo+=pos-inverse(e.position); _clamp_map(); canvas.queue_redraw()
		MOUSE_BUTTON_LEFT:
			if e.pressed: pressed=true; moved=false; press_at=e.position; return
			if not pressed or moved: pressed=false; return
			pressed=false
			if not Rect2(1,1,Grid.W-2,Grid.H-2).has_point(pos): return
			if note.text.strip_edges()!="":
				G.player.known.notes.append([pos.x,pos.y,note.text.strip_edges(),1]); note.clear(); note.release_focus(); tab=2
			else:
				for key in rows:
					if point(G.trails.target(key)).distance_to(e.position)<13:
						_choose(key); return
				for i in _marks().size():
					var m:Array=_marks()[i]
					if point(Vector2(m[0],m[1])).distance_to(e.position)<10: tab=2; _mark(i); return
			G.player.known.waypoint=pos; G.trails.pin("waypoint",true); selection="waypoint"; tab=2; rebuild()
		MOUSE_BUTTON_RIGHT:
			if not e.pressed: return
			for m in G.player.known.notes:
				if Vector2(m[0],m[1]).distance_to(pos)<11.0/mapz: G.player.known.notes.erase(m); break
			if G.player.known.has("waypoint") and G.trails.target("waypoint").distance_to(pos)<11.0/mapz:
				G.player.known.erase("waypoint")
				if selection=="waypoint": selection=""; G.trails.pin("")
			rebuild()
func refresh()->void:
	if not is_instance_valid(canvas) or not canvas.is_inside_tree(): return
	var now:=Vector2(G.player.x,G.player.z)
	if not ui.pointer_held and (G.trails.version!=v or now.distance_to(list_origin)>3.0 or list_state!=hash([G.sim.progress,G.sim.restored,G.marks])):
		if tab!=4: selection=G.trails.current()
		rebuild()
	if now.distance_squared_to(last)>.12 or G.real-last_refresh>.30:
		last=now; last_refresh=G.real; canvas.queue_redraw()

func _caption(text:String,pos:Vector2,fg:=Kit.INK,bg:=DARK,sz:=12)->void:
	var f:=Kit.theme.default_font
	var w:=f.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x+12.0
	pos=pos.clamp(Vector2(3,4),canvas.size-Vector2(w+3,sz+11))
	canvas.draw_rect(Rect2(pos,Vector2(w,sz+8)),bg)
	canvas.draw_string(f,pos+Vector2(6,sz+2),text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,fg)
func draw()->void:
	var c:=canvas; var t:=G.trails; var f:=Kit.theme.default_font; var p:=G.player
	var here:=point(Vector2(p.x,p.z))
	var rect:=Rect2(point(Vector2.ZERO),Vector2(Grid.W,Grid.H)*mapz)
	c.draw_rect(Rect2(Vector2.ZERO,c.size),Color("b4aa8d"))
	c.draw_texture_rect(base,rect,false)
	for i in range(0,Grid.W+1,40 if mapz<1.5 else 20):
		var v0:=point(Vector2(i,i))
		c.draw_line(Vector2(v0.x,0),Vector2(v0.x,c.size.y),Color("233a3827"),1)
		c.draw_line(Vector2(0,v0.y),Vector2(c.size.x,v0.y),Color("233a3827"),1)
	c.draw_rect(rect,BLACK,false,1.5)
	if summit_h>0 and mapz>.9:
		var tip:=point(summit)
		if Rect2(Vector2.ZERO,c.size).has_point(tip):
			c.draw_colored_polygon([tip+Vector2(0,-6),tip+Vector2(5,4),tip+Vector2(-5,4)],BLACK)
			_caption("%d m"%roundi(summit_h),tip+Vector2(7,-10))
	var full:bool=p.known.get("map",false)
	var tooltip:=""
	for b in G.g.blds.slice(1):
		if b.plan=="custom": continue
		var r:=Rect2(point(Vector2(b.x,b.y)),Vector2(b.w,b.h)*mapz)
		var visited:=p.explored.has(b.id)
		var near:=Vector2(p.x-b.x-b.w*.5,p.z-b.y-b.h*.5).length()<40
		if visited or full or near:
			var color:=Color("c4783f") if b.id==G.safe_bld else (GREEN if visited else Color("918673"))
			c.draw_rect(r,color); c.draw_rect(r,BLACK,false,1.0)
			if b.has("door") and mapz>=3.0:
				var door:Vector2i=b.door
				c.draw_circle(point(Vector2(door)+Vector2(.5,.5)),2.4,Kit.INK)
			if r.has_point(map_mouse): tooltip=tr(b.name)
			if mapz>4.3 and not b.plan.begins_with("h_") and b.plan!="shed":
				c.draw_string_outline(f,r.position-Vector2(0,4),tr(b.name),HORIZONTAL_ALIGNMENT_LEFT,-1,12,3,PAPER)
				c.draw_string(f,r.position-Vector2(0,4),tr(b.name),HORIZONTAL_ALIGNMENT_LEFT,-1,12,BLACK)
	if tab in [3,4]:
		var fm:=G.outbreak
		for i in fm.active:
			var site:=point(fm.address(8+i))
			var rad:=clampf(mapz*47.,13.,105.)
			c.draw_circle(site,rad,Color("9c311e44")); c.draw_arc(site,rad,0,TAU,36,Color("ae412bcc"),1.6)
	if tab==3 and G.gen.world==5 and mapz<.72:
		for i in 4:
			var top:=point(Vector2(36+624*(i%2),26+624*(i/2))+Vector2(G.gen.margin()))
			_caption(tr(Atlas.LABELS[Atlas.BLOCKS[i]]),top,Kit.INK,DARK,14)
	var goal:=t.target(selection)
	var end:=point(goal) if goal.is_finite() else Vector2.INF
	if end.is_finite() and (tab!=3 or selection.begins_with("zone/")):
		t.road.update(goal)
		if not t.road.line.is_empty():
			var path:=PackedVector2Array()
			for corner in t.road.line:
				var pt:=point(corner)
				if path.is_empty() or pt.distance_to(path[-1])>.1: path.append(pt)
			if path.size()>=2:
				c.draw_polyline(path,Color("fcf4d8df"),5.5,true)
				c.draw_polyline(path,Color("b2522e"),2.9,true)
			c.draw_dashed_line(here,path[0],COPPER,2,5.)
			c.draw_dashed_line(path[-1],end,COPPER,2,5.)
			_caption(tr("By road · about %d m")%roundi(t.road.length),Vector2(12,38),Kit.INK,DARK,12)
		else:
			c.draw_dashed_line(here,end,Color("fbe5b1ce"),4,8.0)
			c.draw_dashed_line(here,end,COPPER,2,8.0)
	else: end=Vector2.INF
	for m in _marks():
		var s:=point(Vector2(m[0],m[1])); c.draw_circle(s,4,BLUE)
		if Rect2(Vector2.ZERO,c.size).has_point(s):
			_caption(tr(str(m[2])),s+Vector2(6,-10),Kit.INK,BLUE)
	for n in G.npcs.members(): c.draw_circle(point(Vector2(n.x,n.z)),3,GREEN)
	if ui.dbg:
		for i in G.zeds.pop.size():
			var density:=G.zeds.pop[i]
			if density>.5: c.draw_rect(Rect2(point(Vector2((i%G.zeds.RW)*16,(i/G.zeds.RW)*16)),Vector2(16,16)*mapz),Color(.9,.1,.05,clampf(density*.05,0,.6)))
	for i in rows.size():
		var key:String=rows[i]
		if not t.target(key).is_finite(): continue
		if tab==4 and i>0 and key!=selection: continue
		var s:=point(t.target(key)); var active:=key==selection
		var color:=COPPER if active else (GREEN if t.completed(key) else BLACK)
		if tab==3 and G.gen.world==5 and mapz<.72 and not active:
			c.draw_circle(s,4,Kit.INK); c.draw_circle(s,3,BLACK)
			if s.distance_to(map_mouse)<12: tooltip=t.title(key)
			continue
		if active: c.draw_arc(s,16,0,TAU,30,color,2.0,true)
		c.draw_circle(s,12,Kit.INK,true,-1,true); c.draw_circle(s,10.5,color,true,-1,true)
		var mark:=str(i+1) if tab in [0,3] else ("+" if tab==1 else "x")
		c.draw_string(f,s+Vector2(-10,4),mark,HORIZONTAL_ALIGNMENT_CENTER,20,12,Kit.INK)
		if tab==3 and not active and mapz>=.72 and s.distance_to(end)>58.: _caption(t.title(key),s+Vector2(11,-11),Kit.INK,DARK,11)
		if s.distance_to(map_mouse)<15: tooltip=t.title(key)
	if end.is_finite() and not selection in rows: c.draw_circle(end,7,COPPER)
	if end.is_finite() and Rect2(Vector2.ZERO,c.size).has_point(end):
		_caption(t.title(selection),end+Vector2(16,-31),Kit.INK,COPPER,13)
	if G.online():
		var labels:=[Rect2(here-Vector2(11,11),Vector2(22,22))]
		for n in G.net.mates.values():
			if not n.ready: continue
			var spot:=point(Vector2(n.x,n.z))
			if not Rect2(Vector2.ZERO,c.size).has_point(spot): continue
			var tag:=str(n.name).replace("\n"," ").replace("\r"," ").left(24)+(" · "+tr("Host") if n.slot==0 else "")+(" · %dF"%(n.l+1) if n.l!=p.l else "")
			var width:=f.get_string_size(tag,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+12.
			var box:=Rect2()
			for offset in [0,-1,1,-2,2,-3,3,-4,4]:
				var pos:=spot+Vector2(15 if spot.x+width+18<c.size.x else -width-15,offset*23.-10.)
				box=Rect2(pos.clamp(Vector2(4,4),c.size-Vector2(width+4,25)),Vector2(width,20))
				if not labels.any(func(other): return other.intersects(box)): break
			labels.append(box)
			c.draw_line(spot,box.get_center(),Color("225568"),1.6,true)
			c.draw_circle(spot,6.,Kit.INK); c.draw_circle(spot,4.5,Color("2175ac"))
			_caption(tag,box.position,Kit.INK,Color("174259"),12)
	var dir:=Vector2(sin(p.yaw),cos(p.yaw)); var side_:Vector2=dir.orthogonal()
	c.draw_circle(here,10,Kit.INK,true,-1,true)
	c.draw_colored_polygon([here+dir*10,here+side_*6-dir*6,here-dir*3,here-side_*6-dir*6],Color("195567"))
	_caption(Atlas.TITLES[G.gen.world]+"   /   "+str(G.cfg.seed),Vector2(11,10),Kit.INK,DARK,13)
	var start:=Vector2(14,c.size.y-17); var scale:float=20*mapz
	for off in [0.0,scale]: c.draw_line(start+Vector2(off,-4),start+Vector2(off,4),BLACK,2)
	c.draw_line(start,start+Vector2(scale,0),BLACK,2)
	_caption("20 m",start+Vector2(scale+7,-11))
	var north:=Vector2(c.size.x-24,31)
	c.draw_string(f,north+Vector2(-5,-6),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,14,BLACK)
	c.draw_colored_polygon([north,north+Vector2(6,20),north+Vector2(0,15),north+Vector2(-6,20)],BLACK)
	if tooltip!="" and map_mouse.is_finite(): _caption(tooltip,map_mouse+Vector2(12,14))
