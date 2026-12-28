extends Control
## The always-on part of the interface. No gameplay mutations except button callbacks.
var ui
var vitals:PanelContainer
var title:Label
var motion:Label
var values:={}
var menu_buttons:={}
var clock_panel:PanelContainer
var date:Label
var phase:Label
var broadcast:Button
var tracker:Button
var goal:Button
var goal_time:=-1.
var goal_sig:=""
var track_title:Label
var track_tip:Label
var track_icon:TextureRect
var track_arrow:Control
var track_dir:=Vector2.ZERO
var nav:=VBoxContainer.new()
var modes:=[]
var mode_idle:=Kit.box(Color("233237"),Kit.LINE,3)
var active_style:=Kit.box(Color("584331f2"),Kit.AMBER,6)
var idle_style:=Kit.box(Color("0f1d20e9"),Color("465652bf"),6)
func mount(u)->void:
	ui=u; set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter=MOUSE_FILTER_IGNORE
	vitals=Kit.surface(Color("0f1d20d8"),6)
	vitals.position=Vector2(10,10)
	var contents:=VBoxContainer.new(); contents.add_theme_constant_override("separation",1)
	title=Kit.heavy("",13); title.custom_minimum_size.x=91; title.clip_text=true
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	motion=Kit.heavy("",12,Kit.WARN)
	var id_line:=Kit.hbox([title,Kit.spacer(),motion],7); contents.add_child(id_line)
	contents.add_child(_gauge("hp","heart","Health",Kit.BAD,99))
	contents.add_child(_gauge("stamina","speed","Stamina",Kit.GOOD,99))
	var lower:=Kit.hbox([_gauge("food","food","Satiety",Kit.WARN,32,true),Kit.spacer(),_gauge("water","drop","Hydration",Kit.CYAN,32,true)],5)
	contents.add_child(lower)
	vitals.add_child(contents); add_child(vitals)
	nav.position=Vector2(10,111); nav.add_theme_constant_override("separation",2)
	add_child(nav)
	for e in [["bag","inv","Inventory"],["heart","health","Health"],["head","skills","Skills"],["craft","craft","Crafting"],["brick","build","Construction"],["people","settle","Settlement"],["map","map","Map"],["compass","view","Cycle camera"],["book","help","Survival Guide"],["gear","pause","Menu"]]:
		var key:String=e[1]; var b:=Kit.button("",ui.switch_camera if key=="view" else ui.toggle.bind(key))
		b.icon=Kit.line_icon(e[0],15,Kit.INK)
		b.add_theme_constant_override("h_separation",3); b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.alignment=HORIZONTAL_ALIGNMENT_RIGHT; b.custom_minimum_size=Vector2(46,26)
		b.add_theme_font_size_override("font_size",11); b.add_theme_color_override("font_color",Kit.DIM)
		for state in ["normal","hover","pressed","focus"]:
			b.add_theme_stylebox_override(state,Kit.box(Color("101c20b0") if state=="normal" else Color("35403eef"),Color("56747460"),3))
		menu_buttons[key]=[b,e[2]]
		nav.add_child(b)
	_clock()
	_tracker()
func _gauge(id:String,glyph:String,label:String,col:Color,length:int,compact:=false)->Control:
	var bar:=Kit.bar(100,100,col,length) as ProgressBar
	bar.custom_minimum_size.y=4 if compact else 5; bar.size_flags_horizontal=SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("background",Kit.box(Color("354247"),Kit.LINE,0,0,2))
	var amount:=Kit.label("100",12,col if compact else Kit.INK)
	amount.custom_minimum_size.x=23; amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var row:=Kit.hbox([Kit.icon(glyph,13,col)],3)
	if not compact:
		var name_label:=Kit.label(tr(label),12,Kit.DIM); name_label.custom_minimum_size.x=25; row.add_child(name_label)
	row.add_child(bar); row.add_child(amount)
	row.tooltip_text=tr(label); row.mouse_filter=MOUSE_FILTER_STOP
	values[id]=[bar,amount,col,label,row]
	return row
func _clock()->void:
	clock_panel=Kit.surface(Color("101d20d8"),6)
	clock_panel.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT); clock_panel.grow_horizontal=GROW_DIRECTION_BEGIN
	clock_panel.offset_right=-10; clock_panel.offset_top=10
	ui.clock=Kit.heavy("",16)
	date=Kit.label("",13,Kit.WARN)
	ui.weather=Kit.label("",13,Kit.DIM)
	var top:=Kit.hbox([Kit.icon("time",18,Kit.WARN),ui.clock,Kit.spacer(),date],8)
	for e in [["II",0,"Pause"],["1×",1,"Normal speed"],["3×",3,"Fast (3x)"],["10×",10,"Very fast (10x)"]]:
		var b:=Kit.button(e[0],ui.set_speed.bind(e[1]),tr(e[2]))
		b.custom_minimum_size=Vector2(37,22); b.add_theme_font_size_override("font_size",13)
		b.size_flags_horizontal=SIZE_EXPAND_FILL; ui.spd.add_child(b); modes.append(b)
	phase=Kit.heavy("",13,Kit.GOOD)
	clock_panel.add_child(Kit.vbox([top,ui.weather,phase,ui.spd],1)); add_child(clock_panel)

func _tracker()->void:
	tracker=Kit.button("",ui.toggle.bind("map"))
	tracker.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	tracker.grow_horizontal=GROW_DIRECTION_BEGIN; tracker.offset_top=130; tracker.offset_right=-10
	tracker.custom_minimum_size=Vector2(220,52); tracker.add_theme_stylebox_override("normal",idle_style)
	track_icon=Kit.icon("signal",16,Kit.WARN)
	track_title=Kit.heavy("",13); track_tip=Kit.label("",12,Kit.DIM)
	var text:=Kit.vbox([track_title,track_tip],2)
	for l in [track_title,track_tip]:
		l.clip_text=true; l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; l.mouse_filter=MOUSE_FILTER_IGNORE
	text.mouse_filter=MOUSE_FILTER_IGNORE; text.size_flags_horizontal=SIZE_EXPAND_FILL
	track_arrow=Control.new(); track_arrow.custom_minimum_size=Vector2(24,28); track_arrow.mouse_filter=MOUSE_FILTER_IGNORE
	track_arrow.draw.connect(_arrow)
	var row:=Kit.hbox([track_icon,text,track_arrow],9); row.mouse_filter=MOUSE_FILTER_IGNORE
	tracker.add_child(row); row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left=12; row.offset_right=-12; row.offset_top=4; row.offset_bottom=-4
	add_child(tracker); tracker.visible=false
	goal=Kit.button("",func(): ui.bench.show(ui.G.workshop.goal()))
	goal.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	goal.grow_horizontal=GROW_DIRECTION_BEGIN; goal.offset_top=188; goal.offset_right=-10
	goal.custom_minimum_size=Vector2(220,48); goal.add_theme_stylebox_override("normal",idle_style)
	goal.add_theme_font_size_override("font_size",13); goal.clip_text=true
	goal.add_theme_color_override("font_color",Kit.CYAN)
	add_child(goal); goal.visible=false
	broadcast=Kit.button("",func():
		ui.open("map")
		if ui.chart: ui.chart.news())
	broadcast.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	broadcast.grow_horizontal=GROW_DIRECTION_BEGIN; broadcast.offset_right=-10
	broadcast.custom_minimum_size=Vector2(220,48); broadcast.clip_text=true
	broadcast.add_theme_stylebox_override("normal",idle_style); broadcast.add_theme_font_size_override("font_size",13)
	add_child(broadcast); broadcast.visible=false
func _arrow()->void:
	var mid:=track_arrow.size*.5
	track_arrow.draw_arc(mid,11,0,TAU,32,Color("506160"),1.4,true)
	if track_dir==Vector2.ZERO: track_arrow.draw_circle(mid,3.8,Kit.WARN); return
	var right:=Vector2(-track_dir.y,track_dir.x)
	track_arrow.draw_colored_polygon([mid+track_dir*9,mid-track_dir*5+right*5,mid-track_dir*2,mid-track_dir*5-right*5],Kit.WARN)
func track(name_:String,detail:String,to:Vector2,tooltip:String)->void:
	tracker.visible=name_!="" and not ui.wins.has("map") and not ui.G.build and not ui.G.over
	if not tracker.visible: return
	track_title.text=name_; track_tip.text=detail; tracker.tooltip_text=tooltip
	var p:Player=ui.G.player
	var origin:=Vector3(p.x,p.y,p.z)
	var end:=Vector3(to.x,p.y,to.y)
	var d:Vector2=ui.G.stage.to_screen(end)-ui.G.stage.to_screen(origin)
	track_dir=d.normalized() if origin.distance_to(end)>2 else Vector2.ZERO
	track_arrow.queue_redraw()
func update_field(g:Game)->void:
	var p:=g.player
	title.text=p.pname
	title.tooltip_text=g.gen.label()+"   ·   "+g.gen.region_name(g.gen.region_id(p.x,p.z))
	var target:=g.workshop.goal()
	goal.visible=target!="" and ui.wins.is_empty() and not g.over and not g.build
	if goal.visible and (goal_sig!=target or g.real>=goal_time or g.ui_dirty):
		goal_sig=target; goal_time=g.real+.6
		var recipe:PackedStringArray=g.workshop.book[target]
		var plan:=g.workshop.plan(recipe,g.workshop.snapshot(false))
		var desc:=tr("In pack") if plan.why=="" else str(plan.why)
		if plan.short>0:
			for row in plan.needs:
				if row.left>0: desc=tr("Still need %s ×%d")%[str(row.label).left(17),int(row.left)]; break
		goal.text=Keys.name_of("craft")+"    "+tr(recipe[1])+"\n"+desc
		goal.tooltip_text=tr("Carried materials only. Open crafting for nearby supplies.")
		goal.add_theme_color_override("font_color",Kit.GOOD if plan.why=="" else Kit.CYAN)
	visible=not ui.wins.has("map") and not ui.wins.has("pause")
	motion.text=tr("In vehicle" if p.car else ("Sneaking" if p.crouch else ("Aiming" if p.aim else ("Sprinting" if p.moving>Player.JOG else ("Running" if p.moving>Player.STROLL else ("Indoors" if g.indoors else "Outdoors"))))))
	if p.quiet_walk and not p.crouch and not p.car and p.moving<=2.4: motion.text=tr("Quiet walk")
	var altitude:=g.g.altitude(p.x,p.z)
	if altitude>.5 and not p.car and not p.crouch and not p.quiet_walk and not p.aim:
		var dir:=Vector2(p.vx,p.vz)
		var grade:=0.
		if dir.length_squared()>.04:
			dir=dir.normalized()
			grade=g.g.altitude(p.x+dir.x,p.z+dir.y)-altitude
		motion.text=("%s %.1f m"%[("↗" if grade>.055 else ("↘" if grade<-.055 else "▲")),altitude])
	if g.inspection>=0: motion.text=tr("Looking inside")
	motion.add_theme_color_override("font_color",Kit.GOOD if p.crouch else Kit.WARN)
	var stats:={"hp":p.body.hp,"stamina":p.body.stamina,"food":100-p.body.hunger,"water":100-p.body.thirst}
	for id in stats:
		var q:Array=values[id]; var val:=clampf(float(stats[id]),0,100)
		q[0].value=val; q[1].text=str(roundi(val))
		q[1].add_theme_color_override("font_color",Kit.BAD if val<24 else (Kit.WARN if val<42 else q[2]))
		q[4].tooltip_text="%s   %.0f / 100"%[tr(q[3]),val]
	nav.position.y=vitals.position.y+vitals.size.y+6
	nav.visible=not ui.wins.has("inv") and not ui.wins.has("map") and not ui.aiming
	for key in menu_buttons:
		var a:Array=menu_buttons[key]; var btn:Button=a[0]; var binding:=Keys.name_of(key) if key!="pause" else Keys.name_of("cancel")
		if key=="view": binding="F2"
		btn.text="Esc" if binding=="Escape" else (binding if binding.length()<=5 else binding.left(4))
		btn.tooltip_text=tr(a[1])+"  ["+binding+"]"
		btn.modulate=Kit.WARN if ui.wins.has(key) else Color.WHITE
	clock_panel.visible=not ui.dbg
	var fm:=g.outbreak
	broadcast.visible=fm.last_report>=0 and ui.wins.is_empty() and not g.over and not g.build and not ui.aiming and not ui.dbg
	if broadcast.visible:
		var index:=fm.last_report
		broadcast.offset_top=242 if goal.visible else 188; broadcast.offset_bottom=broadcast.offset_top+48
		broadcast.text="FM 91.4   ·   "+fm.headline(index)+"\n"+fm.location(index)+"   /   "+fm.stamp(index)
		broadcast.tooltip_text=fm.report(index)
		broadcast.add_theme_color_override("font_color",Kit.CYAN if index<4 else (Kit.WARN if index<7 else Kit.BAD))
	phase.text=g.gen.label() if fm.safe() and fm.last_report in [0,1,2,3,4,5] else g.outbreak.caption(); phase.add_theme_color_override("font_color",Kit.GOOD if g.outbreak.safe() else (Kit.BAD if g.outbreak.layer>=3 else Kit.WARN))
	phase.tooltip_text=g.outbreak.caption()+" · "+tr(g.outbreak.HEADLINES[g.outbreak.layer]); phase.mouse_filter=MOUSE_FILTER_STOP
	date.text=tr("Survival day %d")%(1+floori((g.time-float(p.stats.born))/1440.0))
	for n in modes.size():
		var active:bool=(g.paused and n==0) or (not g.paused and g.speed==[0,1,3,10][n])
		modes[n].add_theme_stylebox_override("normal",active_style if active else mode_idle)
		modes[n].add_theme_color_override("font_color",Kit.WARN if active else Kit.DIM)
		modes[n].disabled=g.online()
	ui.spd.visible=not g.online()
