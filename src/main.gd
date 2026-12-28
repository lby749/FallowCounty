extends Control
## Application shell: boots services, switches between menu and game, applies settings.
const Updater=preload("res://src/core/updater.gd")
var updater:Updater
var shutting_down:=false
var game:Game; var ui:UI; var menu:Menu; var sfx:Sfx; var zh:Translation; var net:Net
func _ready()->void:
	get_tree().auto_accept_quit=false
	var a:=OS.get_cmdline_user_args(); mouse_filter=MOUSE_FILTER_IGNORE; set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if a.size()==2 and a[0]=="--apply-fallow-update":
		get_tree().quit(Updater.install(int(a[1]))); return
	if "--check" in a: _check("res://src"); return
	if "--look" in a: var l:Node=load("res://src/dev/look.gd").new(); add_child(l); return
	if _placed(): AudioServer.set_bus_mute(0,true) # test runs are silent
	Keys.init(); theme=Kit.init_theme(); _lang(); sfx=Sfx.new(); sfx.name="Sfx"
	for k in sfx.vol: sfx.vol[k]=float(Keys.opt("vol_"+k,sfx.vol[k]))
	add_child(sfx); net=Net.new(); net.app=self; net.name="Net"; add_child(net); _first_window(); apply_video(); get_window().size_changed.connect(ui_fit); await Kit.forge(self); var t:=""
	for s in a: if s.begins_with("--test"): t=s
	if t!="": var b:Node=load("res://src/dev/bot_net.gd").new(); b.app=self; add_child(b); return
	if OS.has_feature("windows") and not OS.has_feature("editor") and OS.get_executable_path().get_file()==Updater.NAME:
		updater=Updater.new(); add_child(updater)
	to_menu()
	if updater:
		updater.cleanup()
		updater.automatic()
func _check(d:String)->void:
	for f in DirAccess.get_files_at(d): if f.ends_with(".gd"): load(d+"/"+f)
	for s in DirAccess.get_directories_at(d): _check(d+"/"+s)
func _lang()->void:
	zh=Translation.new(); zh.locale="zh"
	if FileAccess.file_exists("res://data/zh.txt"):
		for l in FileAccess.get_file_as_string("res://data/zh.txt").split("\n"):
			var i:=l.find("=>"); if i>0: zh.add_message(l.left(i).c_unescape(),l.substr(i+2).strip_edges(false,true).c_unescape())
	TranslationServer.add_translation(zh); TranslationServer.set_locale(str(Keys.opt("lang","zh" if OS.get_locale_language()=="zh" else "en")))
func set_lang(l:String)->void: Keys.set_opt("lang",l); TranslationServer.set_locale(l)
func people()->Dictionary:
	if not has_meta("ppl"):
		var o:={"o":{},"t":{}}
		for r in DB.table("people"): o[r[0]][r[1]]=Array(r).slice(1)
		set_meta("ppl",o)
	return get_meta("ppl")
## Test runs choose their own window; the engine swallows --position, so look at our own arguments.
func _placed()->bool: return Array(OS.get_cmdline_user_args()).any(func(q): return q.begins_with("--test") or q=="--look")
## Opens at a size that suits the monitor: larger on high-density screens, maximised when 1600x900 does not fit.
func _first_window()->void:
	if _placed() or DisplayServer.get_name()=="headless": return
	var w:=get_window(); var a:=DisplayServer.screen_get_usable_rect(w.current_screen); var s:=Vector2i(Vector2(1600,900)*clampf(DisplayServer.screen_get_dpi(w.current_screen)/96.0,1.0,2.0)); w.min_size=Vector2i(1024,600)
	if s.x>a.size.x-16 or s.y>a.size.y-48: w.size=Vector2i(mini(1280,a.size.x-40),mini(720,a.size.y-80)); w.position=a.position+(a.size-w.size)/2; w.mode=Window.MODE_MAXIMIZED
	else: w.size=s; w.position=a.position+(a.size-s)/2
## Interface size: the player's choice, else whatever keeps text readable at this window height.
func ui_step()->int:
	var h:=get_window().size.y; return int(Keys.opt("ui",2 if h>=1350 else (1 if h>=1200 else 0)))
## Never let the interface outgrow the window: every panel needs about 1180x690.
func ui_fit()->void:
	var w:=get_window(); if w.size.y<200: return
	w.content_scale_factor=maxf(.6,minf([1.0,1.25,1.5][ui_step()],minf(w.size.x/1180.0,w.size.y/690.0)))
func apply_video()->void:
	var w:=get_window(); var f:=int(Keys.opt("full",0)); if not _placed():
		if f==1: w.mode=Window.MODE_FULLSCREEN
		elif w.mode==Window.MODE_FULLSCREEN: w.mode=Window.MODE_WINDOWED; _first_window()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if int(Keys.opt("vsync",1))==1 else DisplayServer.VSYNC_DISABLED); ui_fit()
	if game and game.stage:
		game.stage.pixel_rows=clampi(int(Keys.opt("rows",720)),300,900)
		game.stage.sun.shadow_enabled=int(Keys.opt("shadow",1))==1
		game.stage.tilt=clampi(int(Keys.opt("tilt",1)),0,2)
		game.stage.pan=int(Keys.opt("pan",1))==1
		game.shake_k=float(Keys.opt("shake",0))
func toast(t:String)->void: var l:=Kit.label(t,15,Kit.WARN); l.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM); l.grow_horizontal=GROW_DIRECTION_BOTH; l.offset_top=-60; add_child(l); create_tween().tween_callback(l.queue_free).set_delay(4)
func _drop()->void:
	if game and net.G==game: net.stop()
	if ui: ui.queue_free(); ui=null
	if game: game.close(); game.queue_free(); game=null
	if menu: menu.queue_free(); menu=null
func to_menu()->void:
	_drop(); Grid.configure(Grid.CLASSIC)
	menu=Menu.new(); add_child(menu); menu.setup(self)
func show_load()->void: _over(); menu.loads()
func show_settings()->void: _over(); menu.settings()
func _over()->void:
	if menu==null: menu=Menu.new(); add_child(menu); menu.setup(self)
func hide_menu()->void:
	if menu: menu.queue_free(); menu=null
var load_bar:ProgressBar
var load_text:Label
var load_start:=0
var loading:=false
var last_phase:=""
func _progress(amount:int,phase:String)->void:
	if not is_instance_valid(load_bar): return
	if _placed() and last_phase!=phase: print("LOAD ",Time.get_ticks_msec()-load_start," ms  ",amount,"  ",phase)
	last_phase=phase
	load_bar.value=maxf(load_bar.value,amount)
	load_text.text=tr(phase)+"     "+str(int(load_bar.value))+"%"
func _loading()->Control:
	loading=true; load_start=Time.get_ticks_msec(); last_phase=""
	var c:=ColorRect.new(); c.color=Color("0d191c"); c.set_anchors_and_offsets_preset(PRESET_FULL_RECT); c.z_index=50
	var center:=CenterContainer.new(); center.set_anchors_and_offsets_preset(PRESET_FULL_RECT); c.add_child(center)
	var box:=VBoxContainer.new(); box.add_theme_constant_override("separation",12); center.add_child(box)
	box.add_child(Kit.heavy("F A L L O W    C O U N T Y",20,Kit.AMBER))
	load_text=Kit.label("",15,Kit.INK); box.add_child(load_text)
	load_bar=ProgressBar.new(); load_bar.show_percentage=false; load_bar.custom_minimum_size=Vector2(452,10)
	load_bar.add_theme_stylebox_override("background",Kit.box(Color("283b3d"),Color("283b3d"),0,0))
	load_bar.add_theme_stylebox_override("fill",Kit.box(Kit.AMBER,Kit.AMBER,0,0))
	box.add_child(load_bar); add_child(c); _progress(1,"Preparing world")
	return c
func _boot()->Game:
	game=Game.new(); game.sfx=sfx; game.set_process(false); add_child(game); move_child(game,0); ui=UI.new(); add_child(ui); game.ui=ui; ui.setup(game,self); ui.process_mode=Node.PROCESS_MODE_DISABLED; game.loading_step.connect(_progress); return game
## These live here because the menu is freed as soon as the world starts loading.
func host_new(p:String,cfg:Dictionary,ch:Dictionary,public_room:=false)->void:
	await start_game(p,cfg,ch)
	if game: open_room(true,public_room)
func host_save(s:String)->void:
	await load_game(s)
	if game: open_room(true)
var preparing_room:Game
func open_room(show_invite:=false,public_room:=false)->void:
	if not game or preparing_room==game: return
	if not game.gen.pending.is_empty():
		var owner:=game
		preparing_room=owner
		ui.message(tr("Preparing the shared map. You can keep playing."),"radio")
		while is_instance_valid(owner) and game==owner and not owner.gen.pending.is_empty():
			await get_tree().process_frame
		if preparing_room==owner: preparing_room=null
		if not is_instance_valid(owner) or owner!=game or shutting_down: return
	var e=net.host(game,Net.PORT,public_room); ui.message(tr("The room is open. Friends can join now; press Esc to see the address.") if e=="" else e,"good" if e=="" else "bad")
	if ui.wins.has("pause"): ui.wins.pause.refresh()
	if show_invite and e=="" and not _placed(): ui.invite()
func join_game(addr:String,ch:Dictionary)->void:
	var e=net.join(addr,ch)
	if e!="":
		if menu: menu.join_error=e; menu.multi()
		else: toast(e)
		return
	if menu: menu.addr=addr; menu.waiting()
func join_world(m:Array,generation:int)->void: # the host sent the world
	if net.epoch!=generation or net.state!="loading": return
	if Grid.saved_size(m[2])==0:
		net.stop(tr("That save could not be read.")); return
	var who:Array=m[4]; var pend=net.pend; _drop(); var l:=_loading(); await get_tree().process_frame; await get_tree().process_frame
	if net.epoch!=generation or net.state!="loading": loading=false; l.queue_free(); return
	_boot(); _progress(10,"Reading world"); await game.unpack(m[2],"",net.keep_alive)
	if net.epoch!=generation or net.state!="loading": loading=false; l.queue_free(); return
	game.fresh_player(); var p:=game.player
	if m[3] is Dictionary: p.load_from(m[3]); p.pname=net.me
	else: game.make_char(net.my_ch); p.stats.born=game.time; p.x=m[5][0]; p.z=m[5][1]; p.l=clampi(int(m[5][2]),0,Grid.LV-1) if m[5].size()>2 else 0
	game.net=net; net.G=game; p.dress(); game._begin(); apply_video(); await _settle(); l.queue_free()
	if net.epoch==generation and net.state=="loading" and game: net.joined(game,who)
func start_game(p:String,cfg:Dictionary,ch:Dictionary)->void:
	_drop(); var l:=_loading(); await get_tree().process_frame; await get_tree().process_frame; _boot(); game.preset=p; game.slot=Game.next_slot()
	await game.new_game(cfg,ch); apply_video(); await _settle(); l.queue_free(); ui.message(tr("%s  Map and leads     %s  Crafting · Pin a recipe to mark supplies")%[Keys.name_of("map"),Keys.name_of("craft")],"radio")
func load_game(s:String)->void:
	_drop(); var l:=_loading(); await get_tree().process_frame; await get_tree().process_frame; _boot()
	_progress(8,"Reading world"); await get_tree().process_frame
	if not await game.load_game(s): loading=false; l.queue_free(); to_menu(); toast(tr("That save could not be read.")); return
	apply_video(); await _settle(); l.queue_free()
func _settle()->void:
	_progress(95,"Drawing surroundings")
	for q in 90:
		_progress(95+mini(4,int(q/10)),"Drawing surroundings")
		await get_tree().process_frame
		if game==null or (game.view.chunks.size()>=60 and game.view.pending()==0): break
	_progress(100,"Ready"); loading=false
	if ui: ui.process_mode=Node.PROCESS_MODE_INHERIT
	await get_tree().process_frame
func _notification(w:int)->void:
	if w==NOTIFICATION_WM_CLOSE_REQUEST:
		if shutting_down: return
		if loading:
			if game: game._join()
			get_tree().quit(); return
		if game and game.player and not game.over and not game.save_game("autosave"):
			toast(tr("Saving failed.")); return
		shutdown()

func shutdown()->void:
	if shutting_down: return
	shutting_down=true
	if updater: updater.finish()
	if net: net.stop()
	if sfx: sfx.shutdown()
	if net: _drop()
	# Retire all queued nodes and release the final audio mix before the renderer.
	for i in 4: await get_tree().process_frame
	await get_tree().create_timer(.085,true,false,true).timeout
	get_tree().quit()
