class_name Menu extends Control
## Title screen, preset and sandbox setup, character creation, load list and settings.
var app
var root:=Control.new()
var background:=Control.new()
var cfg:={}; var preset:="classic"; var ch:={}
var pv:SubViewportContainer; var hum:Humanoid
const SAND:=[["grace","Gathering days",0,10,1],["zpop","Zombie population",0,4,.05],["zspeed","Zombie speed",.5,2.2,.05],["zsense","Zombie senses",.3,2.5,.05],["rush","Burst runners (%)",0,35,1],["migrate","Migration",0,3,.1],["respawn","Respawn",0,3,.1],["loot","Loot abundance",.1,3,.05],["needs","Hunger, thirst and spoilage",.2,2.5,.05],["xp","Skill gain",.25,5,.25],["weather","Weather severity",0,2,.1],["decay","World deterioration",0,3,.1],["power","Power lasts (0 = already failed)",0,8,.25],["water","Water lasts (0 = already failed)",0,8,.25],["npcs","Other survivors",0,240,1],["day_len","Day length (minutes)",10,120,5],["zmax","Active zombie limit",60,400,10]]
func setup(a)->Menu:
	app=a; set_anchors_and_offsets_preset(PRESET_FULL_RECT); theme=Kit.init_theme()
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT); background.mouse_filter=MOUSE_FILTER_IGNORE; add_child(background)
	if not app.game and DisplayServer.get_name()!="headless":
		var scene:Control=preload("res://src/ui/main_street.gd").new()
		background.add_child(scene)
	# A quiet margin for the type; all artwork is the live game scene underneath.
	var ramp:=Gradient.new(); ramp.offsets=PackedFloat32Array([.0,.19,.44,.70,1.0])
	ramp.colors=PackedColorArray([Color("081418fa"),Color("081418e8"),Color("09141c8c"),Color("09151a10"),Color("08131a00")])
	var ink:=GradientTexture2D.new(); ink.gradient=ramp; ink.width=512
	var shade:=TextureRect.new(); shade.texture=ink; shade.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter=MOUSE_FILTER_IGNORE; shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT); background.add_child(shade)
	if app.game:
		var veil:=ColorRect.new(); veil.color=Color("061216bd"); veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		background.add_child(veil)
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT); add_child(root); title(); return self
func clear()->void:
	background.modulate=Color(.49,.54,.57)
	for c in root.get_children(): root.remove_child(c); c.queue_free()
func panel(w:float,centre:=true)->VBoxContainer:
	clear(); var p:=PanelContainer.new(); p.set_anchors_and_offsets_preset(PRESET_CENTER if centre else PRESET_CENTER_LEFT); p.grow_horizontal=GROW_DIRECTION_BOTH if centre else GROW_DIRECTION_END; p.grow_vertical=GROW_DIRECTION_BOTH; p.custom_minimum_size.x=w; if not centre: p.offset_left=90
	var surf:=Kit.box(Kit.PANEL,Kit.LINE,16,1,5)
	surf.border_width_top=3; surf.border_color=Color("8a714e"); surf.shadow_size=12; surf.shadow_color=Color(0,0,0,.35)
	p.add_theme_stylebox_override("panel",surf)
	var v:=VBoxContainer.new(); v.add_theme_constant_override("separation",8); p.add_child(v); root.add_child(p); return v
# ---- multiplayer --------------------------------------------------------------------------------------------------------
var mode:=""                # "", "host" (open a room once the world is ready) or "join"
var join_error:=""
var addr:=""; var found:VBoxContainer; var ft:=0.0; var fsig:=""
var join_field:LineEdit
var waiting_state:Label
var room_name:LineEdit
func multi()->void:
	mode=""; app.net.look_for_rooms()
	var v:=panel(840)
	v.add_child(Kit.hbox([Kit.icon("people",27,Kit.AMBER),Kit.heavy(tr("Multiplayer"),25),Kit.spacer(),Kit.label(tr("Co-op  /  2–8 survivors"),14,Kit.DIM)],12))
	v.add_child(HSeparator.new())
	var host_box:=Kit.surface(Kit.WELL,12); var join_box:=Kit.surface(Kit.WELL,12)
	host_box.size_flags_horizontal=SIZE_EXPAND_FILL; join_box.size_flags_horizontal=SIZE_EXPAND_FILL
	var host_col:=Kit.vbox([Kit.heavy(tr("Open a room"),17,Kit.WARN)],8)
	var join_col:=Kit.vbox([Kit.heavy(tr("Join a friend"),17,Kit.GOOD)],8)
	host_box.add_child(host_col); join_box.add_child(join_col)
	v.add_child(Kit.hbox([host_box,join_box],12))
	host_col.add_child(_para(tr("Start together now, or pick a world and character. The host keeps the save."),350))
	host_col.add_child(_next(tr("Host now"),func(): app.net.stop_looking(); _quick(true)))
	var saves_:=saves()
	var latest:=Kit.button(tr("With my latest save"),func():
		if not saves_.is_empty(): _host_save(saves_[0][0])
	)
	latest.disabled=saves_.is_empty(); host_col.add_child(latest)
	host_col.add_child(Kit.button(tr("With a new game"),func(): mode="host"; app.net.stop_looking(); presets()))
	room_name=LineEdit.new(); room_name.max_length=20
	room_name.placeholder_text=tr("Your name (optional)")
	room_name.text=str(Keys.opt("coop_name",""))
	join_col.add_child(room_name)
	join_field=LineEdit.new(); join_field.placeholder_text="FC 邀请码 / 公网邀请链接 / 主机地址"
	join_field.max_length=260; join_field.text=addr
	join_field.text_changed.connect(func(t): addr=t)
	join_field.text_submitted.connect(func(t): _to(t)); join_col.add_child(join_field)
	var paste:=Kit.button(tr("Paste"),func():
		var text:=DisplayServer.clipboard_get().strip_edges().left(260)
		if Net.Invite.endpoint(text).is_empty(): app.toast(tr("Check the invite code or address.")); return
		join_field.text=text; addr=text
	)
	var connect_button:=_next(tr("Join"),func(): _to(join_field.text)); connect_button.size_flags_horizontal=SIZE_EXPAND_FILL
	join_col.add_child(Kit.hbox([connect_button,paste,Kit.button("测试连接",_probe)]))
	join_col.add_child(Kit.button(tr("Choose a character first"),func(): _to(join_field.text,false)))
	if not join_error.is_empty():
		var alert:=_para(join_error,760); alert.add_theme_color_override("font_color",Kit.BAD); v.add_child(alert)
	v.add_child(Kit.hbox([Kit.icon("signal",19,Kit.GOOD),Kit.heavy(tr("Rooms on this network"),16),Kit.spacer(),Kit.button(tr("Refresh"),func(): app.net.stop_looking(); app.net.look_for_rooms(); fsig="?"; _rooms())]))
	found=VBoxContainer.new(); fsig="?"; v.add_child(Kit.scroll(found,Vector2(790,90))); _rooms()
	net_hint=_para("同一网络可直接进房。异地可用 Funnel，只有房主需要登录 Tailscale。",775)
	v.add_child(net_hint)
	v.add_child(Kit.hbox([Kit.button(tr("Back"),func(): app.net.stop_looking(); join_error=""; title()),Kit.spacer(),Kit.button("Funnel 公网开房",_public_page),Kit.button("网络检测与安装",_public_page),Kit.button(tr("Remote play guide"),_guide)]))
var net_hint:Label
func _probe()->void:
	var original:=net_hint
	var endpoint:=join_field.text.strip_edges()
	original.text="正在联系房主…"
	var message:String=await app.net.probe(endpoint)
	if is_instance_valid(original): original.text=message
func _public_page()->void:
	var v:=panel(720)
	v.add_child(Kit.heavy("远程联机  /  Tailscale Funnel",21))
	v.add_child(_para("这台电脑当服务器。房主需要安装并登录 Tailscale，朋友只需同版游戏。局域网仍可直接使用原来的开房按钮。",660))
	var status:=Kit.label("点击检测，查看本机连接状态。",14,Kit.CYAN); v.add_child(status)
	var tool=app.net.funnel
	v.add_child(Kit.hbox([Kit.button("检测本机",func(): status.text=tool.detect()),Kit.button("打开 Tailscale" if tool.installed() else "安装 Tailscale",tool.install_or_open),Kit.button("Funnel 官方说明",func(): OS.shell_open("https://tailscale.com/kb/1223/funnel"))]))
	v.add_child(HSeparator.new())
	v.add_child(_para("开启后会通过公网 8443 转发到本机游戏。首次使用可能需要在 Tailscale 网页授权。只把房间链接给信任的朋友。退出房间时停止转发。",660))
	v.add_child(_para("快速开房会建立新世界。要用已有世界，进入存档后按 Esc → 开启 Funnel 公网房间。朋友在联机页粘贴链接，可先测试连接。",660))
	v.add_child(Kit.hbox([Kit.button(tr("Back"),multi),Kit.spacer(),_next("开启公网并快速开房",func():
		status.text=tool.detect()
		if tool.connected:
			app.net.stop_looking(); _quick(true,true)
	)]))
func _guide()->void:
	var v:=panel(700)
	v.add_child(Kit.heavy(tr("Remote play guide"),23))
	for e in [["01","Both players install Tailscale and sign in separately."],["02","The host opens Machines, picks this computer and shares it with the friend. The friend accepts."],["03","Host a game. Press Esc, choose Invite friends and copy the Tailscale code. Send it to your friend."],["04","The friend opens Multiplayer, pastes the FC code and clicks Join. Use the same game version."]]:
		v.add_child(Kit.hbox([Kit.heavy(e[0],18,Kit.WARN),_para(tr(e[1]),596)],15))
	v.add_child(HSeparator.new())
	v.add_child(_para(tr("Share only with trusted friends. Device access follows your network rules. The FC code holds the address, not permission. Other virtual LANs work too."),632))
	v.add_child(Kit.hbox([Kit.button(tr("Back"),multi),Kit.spacer(),Kit.button(tr("Tailscale download"),func(): OS.shell_open("https://tailscale.com/download")),Kit.button(tr("Machines"),func(): OS.shell_open("https://console.tailscale.com/admin/machines"))]))
func _para(t:String,width:=520.0)->Label:
	var l:=Kit.label(t,14,Kit.DIM); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x=width; return l
func _host_save(s:String)->void: app.net.stop_looking(); app.host_save(s)
func _to(a:String,quick:=true)->void:
	var text:=a.strip_edges()
	if Net.Invite.endpoint(text).is_empty():
		join_error=tr("Check the invite code or address."); addr=text; multi(); return
	addr=text; join_error=""
	var nick:=room_name.text.strip_edges() if is_instance_valid(room_name) else ""
	Keys.set_opt("coop_name",nick)
	app.net.stop_looking(); mode="join"; cfg=Game.DEF.duplicate()
	if not quick:
		ch={}; character()
		if not nick.is_empty(): ch.name=nick; character()
		return
	var identity:=str(Keys.opt("quick_profile",""))
	if identity.length()!=24:
		identity=Crypto.new().generate_random_bytes(12).hex_encode()
		Keys.set_opt("quick_profile",identity)
	if nick.is_empty(): nick=tr("Survivor")+" "+identity.left(4).to_upper()
	var pick:=identity.left(4).hex_to_int()
	ch={"name":nick,"fem":pick%2==1,"head":"casual","skin":Color(SKIN[pick%SKIN.size()]),
		"hair":Color(HAIR[pick%HAIR.size()]),"occ":["carpenter","ranger","chef","burglar"][pick%4],
		"traits":[],"quick_id":identity}
	app.join_game(addr,ch)
func _rooms()->void:
	if found==null or not is_instance_valid(found) or not found.is_inside_tree(): return
	var rooms:Dictionary=app.net.rooms
	var signature:=str(rooms.keys().map(func(k): return [k,rooms[k].slice(0,4),rooms[k][5]]))+str(app.net.lan_error)
	if signature==fsig: return
	fsig=signature
	for c in found.get_children(): found.remove_child(c); c.queue_free()
	if rooms.is_empty():
		found.add_child(Kit.label(tr("Discovery unavailable. Paste an invite to join.") if app.net.lan_error else tr("Searching nearby. You can also join by invitation."),14,Kit.DIM))
	for id in rooms:
		var r:Array=rooms[id]; var version_ok:bool=r[3]==str(ProjectSettings.get_setting("application/config/version"))
		var full:bool=r[2]>=Net.MAX_MATES+1; var dest:="%s:%d"%[r[5],r[1]]
		var button:=Kit.button("%s    ·    %d / 8    ·    v%s     %s"%[r[0],r[2],r[3],tr("Version mismatch") if not version_ok else (tr("Room full") if full else tr("Join"))],_to.bind(dest))
		button.disabled=not version_ok or full; button.custom_minimum_size.y=36; found.add_child(button)
func waiting()->void:
	var v:=panel(510)
	v.add_child(Kit.heavy(tr("Joining a friend"),20))
	waiting_state=Kit.label(tr("Contacting the host..."),14,Kit.WARN); v.add_child(waiting_state)
	v.add_child(_para(tr("The world is copied from the host. This can take a few seconds."),453))
	v.add_child(Kit.button(tr("Cancel"),func(): app.net.stop(); multi()))
func title()->void:
	mode=""; clear(); background.modulate=Color.WHITE
	var zh:=TranslationServer.get_locale().begins_with("zh")
	var stack:=VBoxContainer.new(); root.add_child(stack)
	stack.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT); stack.anchor_left=.067; stack.anchor_right=.067
	stack.grow_vertical=GROW_DIRECTION_BOTH; stack.custom_minimum_size.x=325
	stack.add_theme_constant_override("separation",7)
	var band:=Kit.hbox([Kit.icon("signal",20,Kit.AMBER),Kit.heavy("FALLOW COUNTY   /   FM  91.4",13,Kit.WARN,2)],10)
	stack.add_child(band)
	var mast:=Kit.heavy("弗洛县" if zh else "FALLOW",76 if zh else 66,Kit.INK,5 if zh else 1)
	mast.add_theme_color_override("font_shadow_color",Color(0,0,0,.4))
	stack.add_child(mast)
	var sub:=Kit.heavy("FALLOW COUNTY" if zh else "COUNTY",19 if zh else 40,Kit.INK,7 if zh else 6)
	var type_stack:=VBoxContainer.new(); type_stack.add_theme_constant_override("separation",-16 if zh else -28)
	stack.remove_child(mast); type_stack.add_child(mast); type_stack.add_child(sub)
	stack.add_child(type_stack)
	var blurb:=Kit.label(tr("A place to sleep before the roads fill up."),15,Kit.DIM)
	stack.add_child(blurb)
	var pad:=Control.new(); pad.custom_minimum_size.y=16; stack.add_child(pad)
	var S:=saves()
	if S.size()>0:
		var m:ConfigFile=S[0][1]
		stack.add_child(_entry("arrow",tr("Continue"),func(): app.load_game(S[0][0]),true))
		stack.add_child(Kit.label("   %s   /   %s"%[m.get_value("m","name","—"),tr("Day %d")%(int(m.get_value("m","day",0))+1)],13,Kit.DIM))
	stack.add_child(_entry("plus",tr("New game"),presets,S.is_empty()))
	var quick:=_entry("speed",tr("Quick start"),_quick)
	quick.tooltip_text=tr("Twin Rivers · One day to prepare.")
	stack.add_child(quick)
	var load_btn:=_entry("load",tr("Load game"),loads); load_btn.disabled=S.is_empty(); stack.add_child(load_btn)
	stack.add_child(_entry("people",tr("Multiplayer"),multi))
	stack.add_child(_entry("gear",tr("Settings"),settings))
	stack.add_child(_entry("quit",tr("Quit"),func(): app.shutdown()))
	var lang:=Kit.button("English" if zh else "中文",func():
		app.set_lang("en" if zh else "zh"); title()
	)
	lang.icon=Kit.line_icon("globe",16)
	var credits_btn:=Kit.button(tr("Credits"),credits)
	for btn in [lang,credits_btn]:
		btn.flat=true; btn.add_theme_color_override("font_color",Kit.DIM)
	var foot:=Kit.hbox([lang,credits_btn,Kit.label("v"+str(ProjectSettings.get_setting("application/config/version")),12,Color("839393"))],14)
	if app.updater:
		var update:=Kit.button(tr("Check for updates"),app.updater.check)
		update.flat=true; update.add_theme_color_override("font_color",Kit.CYAN)
		foot.add_child(update)
		var state:=Kit.label("",12,Kit.DIM); foot.add_child(state)
		_update_caption(update,state)
		var refresh:=_update_caption.bind(update,state)
		app.updater.changed.connect(refresh)
		update.tree_exiting.connect(func():
			if is_instance_valid(app.updater) and app.updater.changed.is_connected(refresh): app.updater.changed.disconnect(refresh)
		)
	root.add_child(foot); foot.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	foot.anchor_left=.067; foot.anchor_right=.067; foot.grow_vertical=GROW_DIRECTION_BEGIN; foot.offset_bottom=-20
	stack.modulate.a=.0; create_tween().tween_property(stack,"modulate:a",1.0,.24)

func _update_caption(button:Button,state:Label)->void:
	if not is_instance_valid(button) or not is_instance_valid(state): return
	button.disabled=app.updater.busy or app.updater.ready_to_apply
	state.text="" if app.updater.status=="Check for updates" else app.updater.caption()
func _entry(kind:String,t:String,call:Callable,primary:=false)->Button:
	var b:=Kit.button(t,call)
	b.custom_minimum_size=Vector2(315,47 if primary else 40)
	b.icon=Kit.line_icon(kind,21 if primary else 19)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_constant_override("h_separation",15)
	b.add_theme_font_size_override("font_size",18 if primary else 16)
	for state in ["normal","hover","pressed","disabled"]:
		var active:bool=state in ["hover","pressed"]
		var fg:=Color("172429") if primary else (Kit.WARN if active else Kit.INK)
		if state=="disabled": fg=Color("85918e")
		var bg:=Color("ffc77f") if primary and active else (Kit.AMBER if primary else (Color("223135dd") if active else Color("0a171a6b")))
		var s:=Kit.box(bg,Kit.AMBER if active else Color("4c5f5b85"),5,0,2)
		s.content_margin_left=21 if active else 16; s.border_width_left=3 if active else 1
		b.add_theme_stylebox_override(state,s)
		var infix:String="" if state=="normal" else "_"+state
		b.add_theme_color_override("font"+infix+"_color",fg); b.add_theme_color_override("icon"+infix+"_color",fg)
	return b

func _quick(hosting:=false,public_room:=false)->void:
	var professions:=["carpenter","ranger","mechanic","burglar","chef","doctor","electrician","farmer"]
	var fem:=randf()<.5
	mode="host" if hosting else ""; preset="classic"; cfg=Game.DEF.duplicate()
	ch={"name":("Ada" if fem else "Alex")+" "+["Moran","Reed","Ward","Kelly"].pick_random(),
		"fem":fem,"head":"casual","skin":Color(SKIN.pick_random()),"hair":Color(HAIR.pick_random()),
		"tint":Color(TINT.pick_random()),"occ":professions.pick_random(),"traits":[]}
	if public_room: app.host_new(preset,cfg,ch,true)
	else: _go()

static func saves()->Array:
	var o:=[]
	if not DirAccess.dir_exists_absolute("user://saves"): return o
	for f in DirAccess.get_files_at("user://saves"): if f.ends_with(".fcs"): var m:=ConfigFile.new(); m.load("user://saves/"+f+".meta"); o.append([f.get_basename(),m,FileAccess.get_modified_time("user://saves/"+f)])
	o.sort_custom(func(a,b): return a[2]>b[2]); return o
func loads()->void:
	var v:=panel(716)
	v.add_child(Kit.heavy(tr("Load game"),22))
	var list:=VBoxContainer.new()
	for s in saves():
		var m:ConfigFile=s[1]; var id:=str(s[0])
		var title_:=tr("Autosave") if id.begins_with("auto") else (tr("Slot %s")%id.substr(4) if id.begins_with("save") else id)
		var detail:="%s   ·   %s   ·   %s    /    %s"%[title_,m.get_value("m","name","?"),tr("Day %d")%(int(m.get_value("m","day",0))+1),m.get_value("m","when","")]
		detail+="   ·   "+tr(Atlas.LABELS[clampi(int(m.get_value("m","atlas",0)),0,5)])
		var b:=Kit.button(detail,func(): app.load_game(s[0]))
		b.clip_text=true; b.tooltip_text=detail; b.custom_minimum_size.y=43
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT; b.size_flags_horizontal=SIZE_EXPAND_FILL
		list.add_child(Kit.hbox([b,Kit.button(tr("Delete"),_del.bind(s[0]))]))
	v.add_child(Kit.scroll(list,Vector2(669,396)))
	v.add_child(Kit.button(tr("Back"),_back))
var _arm:=""
func _del(s:String)->void:
	if _arm!=s: _arm=s; app.toast(tr("Press Delete again to erase this save for good.")); return
	DirAccess.remove_absolute(Game.save_path(s)); DirAccess.remove_absolute(Game.save_path(s)+".meta"); _arm=""; loads()
func _back()->void:
	if app.game and app.game.player: app.hide_menu()
	else: title()
func credits()->void:
	var v:=panel(620); v.add_child(Kit.label(tr("Credits"),18,Color("dccf9e"))); var l:=Kit.label(FileAccess.get_file_as_string("res://CREDITS.txt"),12); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x=580; v.add_child(Kit.scroll(l,Vector2(600,420))); v.add_child(Kit.button(tr("Back"),title))
const Atlas=preload("res://src/world/atlas.gd")
const Guide=preload("res://src/ui/region_preview.gd")
var selected_world:=5
var selected_site:=0
func _map_site(i:int)->void:
	selected_site=i
	app.sfx.ui("page")
	presets()
func _world(index:int)->void:
	if selected_world!=index:
		if selected_site not in Atlas.sites_for(index): selected_site=0
		selected_world=index; app.sfx.ui("page"); presets()
func presets()->void:
	var v:=panel(1080)
	v.add_child(Kit.hbox([Kit.icon("map",21,Kit.WARN),Kit.heavy(tr("Choose your county"),21),Kit.spacer(),Kit.label(tr("Every scenario can be adjusted before you begin."),13,Kit.DIM)],10))
	var maps:=HBoxContainer.new()
	for i in [5,1,2,3,4,0]:
		var btn:=Kit.button(tr(Atlas.LABELS[i]),_world.bind(i))
		btn.custom_minimum_size.y=38
		btn.size_flags_horizontal=SIZE_EXPAND_FILL
		btn.icon=Kit.line_icon("pin" if selected_world==i else ["time","compass","drop","brick","signal","map"][i],17,Atlas.COLORS[i])
		if selected_world==i:
			btn.add_theme_stylebox_override("normal",Kit.box(Atlas.COLORS[i].darkened(.74),Atlas.COLORS[i],7))
			btn.add_theme_color_override("font_color",Atlas.COLORS[i])
		maps.add_child(btn)
	v.add_child(maps); v.add_child(HSeparator.new())
	var w:=selected_world
	var county:=VBoxContainer.new(); county.custom_minimum_size.x=380; county.add_theme_constant_override("separation",6)
	var preview:=Guide.new(); preview.index=w; preview.custom_minimum_size=Vector2(380,300)
	preview.set_sites(selected_site,_map_site)
	county.add_child(preview)
	county.add_child(Kit.hbox([Kit.heavy(tr(Atlas.THEMES[w]),15,Atlas.COLORS[w]),Kit.spacer(),Kit.label("1600 × 1600 m" if w==5 else ("640 × 640 m" if w else "320 × 320 m"),13,Kit.INK)]))
	var reset:=Kit.button(tr("Random"),_map_site.bind(0))
	if selected_site==0: Kit.highlight(reset)
	var location:=tr(Atlas.SITES[selected_site][0]) if selected_site else tr("Pick a pin on the map")
	county.add_child(Kit.hbox([Kit.icon("pin",16,Kit.AMBER),Kit.heavy(location,15,Kit.AMBER),Kit.spacer(),reset]))
	var info:=Kit.label(tr(Atlas.SITES[selected_site][6]) if selected_site else tr(Atlas.DESCRIPTIONS[w]),13,Kit.INK)
	info.custom_minimum_size.x=378; info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	county.add_child(info)
	var modes:=VBoxContainer.new(); modes.add_theme_constant_override("separation",7)
	modes.add_child(Kit.heavy(tr("Choose a scenario"),17,Kit.INK))
	var art:=["compass","heart","drop","brick","food","craft","signal"]
	var i:=0
	for r in DB.table("presets"):
		var b:=Kit.button(tr(r[1]),_pick.bind(r)); b.custom_minimum_size=Vector2(219,46)
		b.icon=Kit.line_icon(art[i%art.size()],20,Kit.AMBER); i+=1
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_constant_override("h_separation",11)
		b.add_theme_font_size_override("font_size",15)
		var detail:=Kit.label(tr(r[2]),13,Kit.DIM); detail.custom_minimum_size.x=388
		detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; detail.size_flags_vertical=SIZE_SHRINK_CENTER
		modes.add_child(Kit.hbox([b,detail],12))
	v.add_child(Kit.hbox([county,VSeparator.new(),modes],16)); v.add_child(HSeparator.new())
	v.add_child(Kit.hbox([Kit.button(tr("Back"),multi if mode=="host" else title),Kit.spacer(),Kit.icon("time",16,Kit.GOOD),Kit.label(tr("One day to prepare by default. You can also start a year later."),13,Kit.GOOD)]))
func _pick(r:PackedStringArray)->void:
	preset=r[0]; cfg=Game.DEF.duplicate(); cfg.world=selected_world; cfg.spawn_site=selected_site
	cfg.npcs=[38,76,62,106,44,168][selected_world]
	if selected_world==4: cfg.season=3; cfg.weather=1.24
	for kv in r[3].split(";",false): cfg[kv.get_slice("=",0)]=float(kv.get_slice("=",1))
	if preset=="recovery": cfg.npcs=mini(240,int([38,76,62,106,44,168][selected_world]*1.3))
	for k in ["season","infect","permadeath","kit","start","npcs","zmax"]: cfg[k]=int(cfg[k])
	sandbox()
func sandbox()->void:
	var v:=panel(700); v.add_child(Kit.label(tr("Sandbox settings")+"    /    "+tr(Atlas.LABELS[int(cfg.world)]),18,Color("dccf9e"))); var g:=GridContainer.new(); g.columns=3; g.add_theme_constant_override("h_separation",14)
	var site:=int(cfg.get("spawn_site",0))
	var choices:=Kit.hbox([Kit.label(tr("Birthplace"),14,Kit.WARN)])
	for i in Atlas.sites_for(cfg.world):
		var btn:=Kit.button(tr(Atlas.SITES[i][0]),_select_site.bind(i))
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if i==site: Kit.highlight(btn)
		choices.add_child(btn)
	v.add_child(choices)
	var prefix:=tr(Atlas.LABELS[Atlas.BLOCKS[(site-1)%4]])+"  /  " if site>0 and cfg.world==5 else ""
	var intro:=Kit.label(prefix+tr(Atlas.SITES[site][6]),14)
	intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size=Vector2(650,42)
	v.add_child(intro)
	if cfg.world==5 and site==0:
		var origin:=OptionButton.new()
		origin.add_item(tr("Random"))
		for i in range(1,5): origin.add_item(tr(Atlas.LABELS[i]))
		origin.selected=int(cfg.origin)
		origin.item_selected.connect(func(i): cfg.origin=i)
		g.add_child(Kit.label(tr("Starting region"),13,Kit.WARN)); g.add_child(origin); g.add_child(Control.new())
	var when:=OptionButton.new()
	var ages:=[0,7,30,90,180,365]
	for label in ["Before outbreak","One week later","One month later","Three months later","Six months later","One year later"]: when.add_item(tr(label))
	when.selected=maxi(0,ages.find(cfg.age_days))
	when.item_selected.connect(func(i): cfg.age_days=ages[i]; sandbox())
	g.add_child(Kit.label(tr("Starting time"),13,Kit.WARN)); g.add_child(when); g.add_child(Control.new())
	for s in SAND:
		if s[0]=="grace" and cfg.age_days>0: continue
		var sl:=HSlider.new(); sl.min_value=s[2]; sl.max_value=s[3]; sl.step=s[4]; sl.value=cfg[s[0]]; sl.custom_minimum_size=Vector2(260,18); var l:=Kit.label(_f(cfg[s[0]]),12); l.custom_minimum_size.x=50; sl.value_changed.connect(func(q): cfg[s[0]]=int(q) if s[0] in ["npcs","zmax"] else q; l.text=_f(q)); g.add_child(Kit.label(tr(s[1]),12)); g.add_child(sl); g.add_child(l)
	for s in [["season","Starting season",["Spring","Summer","Autumn","Winter"]],["infect","Infection",["None","Bites only","Bites and wounds"]],["start","Starting place",["Suburban house","Random house","Apartment","Farm","Wilderness cabin","Factory","Warehouse","Auto shop"]],["permadeath","Permadeath",["Off","On"]],["kit","Starting supplies",["Clothes only","Basic kit"]]]:
		if site>0 and s[0]=="start": continue
		var o:=OptionButton.new(); for q in s[2]: o.add_item(tr(q))
		o.selected=int(cfg[s[0]]); o.item_selected.connect(func(q): cfg[s[0]]=q); g.add_child(Kit.label(tr(s[1]),12)); g.add_child(o); g.add_child(Control.new())
	var e:=LineEdit.new(); e.placeholder_text=tr("Random"); e.text="" if int(cfg.seed)==0 else str(cfg.seed); e.text_changed.connect(func(t): cfg.seed=int(t) if t.is_valid_int() else (absi(hash(t))%99999 if t!="" else 0)); g.add_child(Kit.label(tr("World seed"),12)); g.add_child(e); g.add_child(Control.new()); v.add_child(Kit.scroll(g,Vector2(680,390))); v.add_child(Kit.hbox([Kit.button(tr("Back"),presets),_next(tr("Create character"),character)]))
func _select_site(i:int)->void:
	selected_site=i; cfg.spawn_site=i
	sandbox()
func _next(title_:String,f:Callable)->Button:
	var b:=Kit.button(title_,f); Kit.highlight(b); b.custom_minimum_size=Vector2(175,38); return b
func _f(v)->String: return str(snappedf(v,.01))
const SKIN:=["d2a988","b88866","96684a","70482f","4c3226"]; const HAIR:=["17130f","3a2a1c","6a4a2a","9a7a46","8a3f22","9c9a94"]; const TINT:=["6f7a80","6a3a34","34445a","4a5a40","7a7468","2c2c30","7a5a34"]
var trait_page:=0
var free_pick:=false
var trait_scroll:ScrollContainer
var occ_scroll:ScrollContainer
const EXTRA_LABELS:={"bow":"Bow draw","recovery":"Stamina recovery","craftspeed":"Craft speed","stride":"Running cost","swing":"Swing cost","noise":"Footstep radius","sight":"Vision range","panic":"Panic buildup","learn":"Skill XP","carry":"Carrying limit","belly":"Safe digestion","skin":"Wound defence","heal":"Healing rate","hunger":"Food use","cold":"Cold tolerance","sleep":"Fatigue buildup","thirst":"Water use","smoker":"Nicotine dependence"}
func _effects(spec:String)->String:
	var list:=[]
	for e in spec.split(",",false):
		var key:=e.get_slice(":",0); var amount:=float(e.get_slice(":",1))
		var label:=tr(EXTRA_LABELS.get(key,key.capitalize()))
		if key in Player.SKILLS: list.append(label+" %+d"%int(amount))
		elif key=="carry": list.append(label+" +%d kg"%int(amount))
		elif key=="smoker": list.append(label)
		else: list.append(label+" %+.0f%%"%(amount*100.*(-1. if key in ["stride","swing"] else 1.)))
	return "  ·  ".join(list)
func _page(i:int)->void:
	trait_page=i; character(true)
func character(reset:=false)->void:
	var scroll_y:=trait_scroll.scroll_vertical if not reset and is_instance_valid(trait_scroll) else 0
	var occ_y:=occ_scroll.scroll_vertical if is_instance_valid(occ_scroll) else 0
	if ch.is_empty(): ch={"name":"Alex Moran","fem":false,"head":"casual","skin":Color(SKIN[1]),"hair":Color(HAIR[1]),"occ":"unemployed","traits":[]}
	var v:=panel(1090); v.add_child(Kit.label(tr("Who were you?"),21,Kit.INK)); var e:=LineEdit.new(); e.text=ch.name; e.text_changed.connect(func(t): ch.name=t); e.custom_minimum_size.x=190
	pv=SubViewportContainer.new(); pv.stretch=true; pv.stretch_shrink=1; pv.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST; pv.custom_minimum_size=Vector2(230,330); var vp:=SubViewport.new(); vp.own_world_3d=true; vp.size=Vector2i(76,110); pv.add_child(vp); var cam:=Camera3D.new(); cam.projection=Camera3D.PROJECTION_ORTHOGONAL; cam.size=2.2; cam.position=Vector3(0,1.6,4); cam.rotation.x=-.16; vp.add_child(cam); var l:=DirectionalLight3D.new(); l.rotation=Vector3(-.7,.5,0); vp.add_child(l); var we:=WorldEnvironment.new(); we.environment=Environment.new(); we.environment.background_mode=Environment.BG_COLOR; we.environment.background_color=Color("1a292c"); we.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; we.environment.ambient_light_color=Color.WHITE; we.environment.ambient_light_energy=.6; vp.add_child(we); hum=Humanoid.new(); vp.add_child(hum); hum.rotation.y=.35; hum.play("stand")
	var heads:={false:["casual","casual2","adventurer","suit","worker","farmer","punk","beach"],true:["casual","formal","suit","worker","adventurer","punk"]}
	var left:=Kit.vbox([e,pv,Kit.hbox([Kit.button(tr("Body"),func(): ch.fem=not ch.fem; ch.head="casual"; _dress()),Kit.button(tr("Head and hair"),func(): var H:Array=heads[ch.fem]; ch.head=H[(H.find(ch.head)+1)%H.size()]; _dress()),Kit.button(tr("Turn"),func(): hum.rotation.y+=PI*.25)]),_swatch("skin",SKIN),_swatch("hair",HAIR),_swatch("tint",TINT)])
	var P:Dictionary=app.people(); var oc:=VBoxContainer.new(); var tl:=VBoxContainer.new(); var pts:=int(P.o[ch.occ][2]) 
	for t in ch.traits: pts-=int(P.t[t][2])
	for o in P.o: var b:=Kit.button(tr(P.o[o][1])+("    "+tr("%d trait points")%int(P.o[o][2]) if not free_pick else ""),func(): ch.occ=o; character(),tr(P.o[o][5])+"\n"+_sk(P.o[o][3])); b.alignment=HORIZONTAL_ALIGNMENT_LEFT; b.modulate=Color("ffe08a") if o==ch.occ else Color.WHITE; oc.add_child(b)
	var pane:=VBoxContainer.new(); pane.custom_minimum_size.x=479
	var tabs:=HBoxContainer.new()
	for i in 4:
		var label:=tr(["Advantages","Training","Drawbacks","Selected"][i])
		var button:=Kit.button(label+(" (%d)"%ch.traits.size() if i==3 else ""),_page.bind(i))
		button.size_flags_horizontal=SIZE_EXPAND_FILL
		if i==trait_page: button.add_theme_color_override("font_color",Kit.WARN)
		tabs.add_child(button)
	pane.add_child(tabs)
	for t in P.t:
		var row:Array=P.t[t]; var on:bool=t in ch.traits; var cost:=int(row[2])
		var page:=2 if cost<0 else (1 if str(row[3]).get_slice(":",0) in Player.SKILLS and t not in ["strong","athletic"] else 0)
		if (trait_page==3 and not on) or (trait_page!=3 and page!=trait_page): continue
		var txt:=tr(row[1])+"    "+_effects(row[3])
		var button:=Kit.button(("✓  " if on else "")+txt+("    %+d"%-cost if not free_pick else ""),_trait.bind(t),tr(row[4])+"\n"+_effects(row[3]))
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT; button.clip_text=true; button.custom_minimum_size.y=34
		if on:
			button.add_theme_stylebox_override("normal",Kit.box(Color("423323"),Kit.WARN,6))
			button.add_theme_color_override("font_color",Kit.WARN)
		elif cost<0: button.add_theme_color_override("font_color",Kit.BAD)
		tl.add_child(button)
	if not tl.get_child_count(): tl.add_child(Kit.label(tr("No traits in this list."),14,Kit.DIM))
	trait_scroll=Kit.scroll(tl,Vector2(468,296)); pane.add_child(trait_scroll)
	trait_scroll.set_deferred("scroll_vertical",scroll_y)
	var stats:={"strength":3,"fitness":3,"carry":0,"melee":0,"firearms":0}
	var specs:=[P.o[ch.occ][3]]
	for t in ch.traits: specs.append(P.t[t][3])
	for spec in specs:
		for pair in spec.split(",",false):
			var key:String=pair.get_slice(":",0)
			if stats.has(key): stats[key]=clampi(stats[key]+int(pair.get_slice(":",1)),0,10)
	pane.add_child(Kit.heavy("%s %d    %s %d    %s %d    %s %d"%[tr("Strength"),stats.strength,tr("Fitness"),stats.fitness,tr("Melee"),stats.melee,tr("Firearms"),stats.firearms],14,Kit.CYAN))
	pane.add_child(Kit.label(tr("Carrying limit")+"  %.1f kg"%(11.+stats.strength*1.7+stats.carry),13,Kit.DIM))
	var free:=Kit.button(("✓  " if free_pick else "")+tr("Free selection"),func(): free_pick=not free_pick; character())
	if free_pick: free.add_theme_color_override("font_color",Kit.GOOD)
	pane.add_child(Kit.hbox([free,Kit.button(tr("Clear picks"),func(): ch.traits=[]; character(true))]))
	var d:=Kit.label(tr(P.o[ch.occ][5])+"\n"+_sk(P.o[ch.occ][3]),13); d.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; d.custom_minimum_size.x=224
	occ_scroll=Kit.scroll(oc,Vector2(235,326)); occ_scroll.set_deferred("scroll_vertical",occ_y)
	v.add_child(Kit.hbox([left,Kit.vbox([Kit.label(tr("Occupation") if free_pick else tr("Job and starting points"),13,Kit.WARN),occ_scroll,d]),pane],16))
	var go:=_next(tr("Join") if mode=="join" else tr("Begin"),_go); go.disabled=pts<0 and not free_pick
	v.add_child(Kit.hbox([Kit.button(tr("Back"),multi if mode=="join" else sandbox),go,Kit.label(tr("Unlimited") if free_pick else tr("Points left: %d")%pts,14,Kit.GOOD if pts>=0 or free_pick else Kit.BAD)])); _dress()
func _go()->void:
	if mode=="join": app.join_game(addr,ch); return
	app.net.stop_looking()
	if int(cfg.get("grace",1))==0 and int(cfg.get("age_days",0))==0: cfg.fresh_outbreak=true
	if mode=="host": app.host_new(preset,cfg,ch)
	else: app.start_game(preset,cfg,ch)
func _swatch(k:String,a:Array)->Control:
	var h:=HBoxContainer.new(); h.add_child(Kit.label(tr({"skin":"Skin","hair":"Hair","tint":"Shirt"}[k]),12))
	for c in a: var b:=ColorRect.new(); b.color=Color(c); b.custom_minimum_size=Vector2(22,18); b.gui_input.connect(_sw.bind(k,c)); h.add_child(b)
	return h
func _sw(e:InputEvent,k:String,c:String)->void: if e is InputEventMouseButton and e.pressed: ch[k]=Color(c); _dress()
func _sk(s:String)->String: return ", ".join(Array(s.split(",",false)).map(func(q): return "%s +%s"%[tr(str(q).get_slice(":",0).capitalize()),str(q).get_slice(":",1)]))
func _trait(t:String)->void:
	var X:={"thrifty":"highthirst","rested":"sleepy","secondwind":"winded","grip":"stiff","quickhands":"fumbler","strong":"weak","athletic":"unfit","graceful":"clumsy","keen":"shortsighted","brave":"cowardly","fastlearner":"slowlearner","thickskin":"thinskin","fasthealer":"slowhealer","lighteater":"heartyeater"}
	if t in ch.traits: ch.traits.erase(t)
	else:
		for a in X: if t==a: ch.traits.erase(X[a])
		for a in X: if t==X[a]: ch.traits.erase(a)
		ch.traits.append(t)
	character()
func _dress()->void:
	if hum==null: return
	hum.female=ch.fem; hum.head=ch.head; hum.skin=ch.skin; hum.hair=ch.hair; var eq:={}
	for i in str(app.people().o[ch.occ][4]).split(",",false): var id:=i.get_slice("*",0); if DB.items[id].has("slot"): eq[DB.items[id].slot]=Item.make(id)
	if ch.has("tint") and eq.has("top"): eq.top.tint=ch.tint
	hum.dress(eq)
func _process(dt:float)->void:
	if hum and is_instance_valid(hum): hum.tick(dt)
	ft-=dt
	if ft<=0:
		ft=.45; _rooms()
		if is_instance_valid(waiting_state) and waiting_state.is_inside_tree():
			waiting_state.text=(tr("Receiving the world...") if app.net.waiting_for_world else tr("Contacting the host..."))+"   %d s"%int(app.net.since)
var wait_key:=""
func settings()->void:
	var v:=panel(874); v.add_child(Kit.heavy(tr("Settings"),22))
	if app.updater:
		var auto_check:=CheckBox.new(); auto_check.text=tr("Automatic updates"); auto_check.button_pressed=app.updater.enabled
		var mirror:=CheckBox.new(); mirror.text=tr("Prefer mirror"); mirror.button_pressed=app.updater.preferred
		auto_check.toggled.connect(func(on): app.updater.configure(on,mirror.button_pressed))
		mirror.toggled.connect(func(on): app.updater.configure(auto_check.button_pressed,on))
		v.add_child(Kit.hbox([auto_check,mirror]))
	var left:=GridContainer.new(); var g:=GridContainer.new()
	for grid in [left,g]:
		grid.columns=2; grid.add_theme_constant_override("h_separation",14)
		grid.add_theme_constant_override("v_separation",6)
		grid.size_flags_horizontal=SIZE_EXPAND_FILL
	for s in [["master","Master volume"],["sfx","Effects volume"],["amb","Ambience volume"],["music","Music volume"]]: var sl:=HSlider.new(); sl.max_value=1; sl.step=.02; sl.value=app.sfx.vol[s[0]]; sl.custom_minimum_size=Vector2(192,30); sl.value_changed.connect(func(q): app.sfx.vol[s[0]]=q; app.sfx.apply(); Keys.set_opt("vol_"+s[0],q)); left.add_child(Kit.label(tr(s[1]),14)); left.add_child(sl)
	_opt(g,"Pixel size",["Ultra · 900","Delicate · 720","Fine · 540","Classic · 450","Chunky · 360","Retro · 300"],[900,720,540,450,360,300].find(int(Keys.opt("rows",720))),func(q): Keys.set_opt("rows",[900,720,540,450,360,300][q]); app.apply_video(); _menu_rows())
	_opt(g,"Camera angle",["30° · Classic","37° · Balanced","45° · High"],int(Keys.opt("tilt",1)),func(q): Keys.set_opt("tilt",q); app.apply_video())
	_opt(g,"Pan while aiming",["Off","On"],int(Keys.opt("pan",1)),func(q): Keys.set_opt("pan",q); app.apply_video())
	_opt(g,"Window",["Windowed","Borderless fullscreen"],int(Keys.opt("full",0)),func(q): Keys.set_opt("full",q); app.apply_video()); _opt(g,"Vertical sync",["Off","On"],int(Keys.opt("vsync",1)),func(q): Keys.set_opt("vsync",q); app.apply_video()); _opt(g,"Shadows",["Off","On"],int(Keys.opt("shadow",1)),func(q): Keys.set_opt("shadow",q); app.apply_video()); _opt(left,"Screen shake",["Off","On"],int(Keys.opt("shake",0)),func(q): Keys.set_opt("shake",q); app.apply_video()); _opt(g,"Interface size",["100%","125%","150%"],app.ui_step(),func(q): Keys.set_opt("ui",q); app.apply_video())
	_opt(left,"Key hints on screen",["Off","On"],int(Keys.opt("keybar",1)),func(q): Keys.set_opt("keybar",q))
	_opt(left,"Bird calls",["Off","On"],int(app.sfx.birds_enabled),func(q): app.sfx.birds_enabled=q==1; Keys.set_opt("birds",q==1))
	_opt(left,"Language",["English","中文"],1 if TranslationServer.get_locale().begins_with("zh") else 0,func(q): app.set_lang(["en","zh"][q]); settings())
	v.add_child(Kit.hbox([left,g],24)); v.add_child(HSeparator.new())
	v.add_child(Kit.label(tr("Controls — click, then press a key"),15,Kit.WARN))
	var k:=GridContainer.new(); k.columns=4; k.add_theme_constant_override("h_separation",14)
	for a in Keys.DEF: var b:=Kit.button("..." if wait_key==a else Keys.name_of(a),func(): wait_key=a; settings()); b.custom_minimum_size.x=130; var desc:=Kit.label(tr(Keys.LABEL[a]),14); desc.custom_minimum_size.x=209; k.add_child(desc); k.add_child(b)
	v.add_child(Kit.scroll(k,Vector2(820,205))); v.add_child(Kit.hbox([Kit.button(tr("Reset controls"),_reset_keys),Kit.button(tr("Back"),func(): Keys.save(); _back())]))
func _reset_keys()->void:
	for a in Keys.DEF: Keys.bind(a,Keys.DEF[a])
	Keys.save(); settings()
func _opt(g:GridContainer,t:String,a:Array,cur:int,f:Callable)->void:
	var o:=OptionButton.new()
	for q in a: o.add_item(tr(q))
	o.custom_minimum_size.x=192; o.selected=maxi(0,cur); o.item_selected.connect(f); var l:=Kit.label(tr(t),14); l.custom_minimum_size.x=178; g.add_child(l); g.add_child(o)
func _input(e:InputEvent)->void:
	if wait_key!="" and e is InputEventKey and e.pressed:
		if e.physical_keycode!=KEY_ESCAPE: Keys.bind(wait_key,e.physical_keycode); Keys.save()
		wait_key=""; accept_event(); settings()
func _menu_rows()->void:
	for c in background.get_children():
		if c.has_method("apply_resolution"): c.apply_resolution()
