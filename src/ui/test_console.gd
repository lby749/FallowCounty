extends RefCounted
var ui
var g:Game
var page:=0
var query:LineEdit
var results:ItemList
var quantity:SpinBox
var status:Label
var running:=false
var cancel:=false
var tabs:=["物品库","时间与天气","角色与技能","世界参数","居民与生产","车辆","事件与工具"]
func _init(owner_ui)->void:
	ui=owner_ui; g=ui.G
func note(s:String)->void:
	if is_instance_valid(status): status.text=s
func row(b:VBoxContainer,list:Array)->void: b.add_child(Kit.hbox(list,7))
func btn(text:String,action:Callable)->Button: return Kit.button(text,action)
func number(value:float,low:float,high:float,step:=1.)->SpinBox:
	var s:=SpinBox.new(); s.min_value=low; s.max_value=high; s.step=step; s.value=value; s.custom_minimum_size.x=97
	return s
func jump_tab(i:int)->void:
	if running: return
	page=i; ui.wins.debug.refresh()
func render(b:VBoxContainer)->void:
	var choices:=HBoxContainer.new()
	for i in tabs.size():
		var button:=btn(tabs[i],jump_tab.bind(i)); button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if page==i: Kit.highlight(button)
		choices.add_child(button)
	b.add_child(choices); b.add_child(HSeparator.new())
	var pane:=VBoxContainer.new(); pane.custom_minimum_size=Vector2(764,370); pane.add_theme_constant_override("separation",8)
	b.add_child(pane)
	status=Kit.label("",13,Kit.CYAN); status.clip_text=true
	b.add_child(HSeparator.new()); b.add_child(status)
	note("第 %d 天  %02d:%02d     坐标 %d, %d     幸存者 %d     丧尸 %d     F3 关闭"%[int(g.sim.day())+1,int(g.sim.hour()),int(g.time)%60,g.player.x,g.player.z,g.npcs.L.size(),g.zeds.total()])
	match page:
		0: items(pane)
		1: clock_page(pane)
		2: character(pane)
		3: sandbox(pane)
		4: people(pane)
		5: vehicles(pane)
		6: ui._legacy_debug(pane)
func items(b:VBoxContainer)->void:
	query=LineEdit.new(); query.placeholder_text="输入物品名、英文名、类别或 ID，回车领取"; query.custom_minimum_size.x=382
	quantity=number(1,1,999)
	row(b,[query,Kit.label("数量"),quantity,btn("放入背包",give.bind(false)),btn("放在脚边",give.bind(true))])
	results=ItemList.new(); results.custom_minimum_size=Vector2(758,290); results.fixed_icon_size=Vector2i(26,26)
	results.max_columns=2; results.fixed_column_width=350; results.add_theme_font_size_override("font_size",13)
	b.add_child(results); b.add_child(Kit.label("双击物品领取 · 重物建议放在脚边 · 搜索范围涵盖全部 %d 种物品"%DB.items.size(),12,Kit.DIM))
	query.text_changed.connect(filter_items); query.text_submitted.connect(func(_s): give(false))
	results.item_activated.connect(func(_idx): give(false))
	filter_items(""); query.grab_focus.call_deferred()
func filter_items(term:String)->void:
	results.clear()
	for id in DB.items:
		var d:Dictionary=DB.items[id]; var name_:=tr(d.name)
		if not term.strip_edges().is_empty() and not term.strip_edges().to_lower() in (name_+" "+d.name+" "+str(id)+" "+str(d.get("cat",""))).to_lower(): continue
		var i:=results.add_item(name_+"   ·   "+str(id),Kit.icons.get(id))
		results.set_item_metadata(i,id)
		if term!="" and (term==name_ or term.to_lower()==id): results.select(i)
	if results.item_count and results.get_selected_items().is_empty(): results.select(0)
	results.ensure_current_is_visible()
func give(drop:bool)->void:
	var indices:=results.get_selected_items()
	if indices.is_empty(): note("找不到对应物品"); return
	var id:String=results.get_item_metadata(indices[0]); var count:=int(quantity.value)
	var stack:bool=DB.items[id].has("stack")
	for i in (1 if stack else count):
		var item:=Item.make(id,count if stack else 1)
		if item.cat()=="water": item.water=float(item.g("cap"))
		if item.has("gas"): item.gas=float(item.g("gas"))
		if drop: g.drop(item,int(g.player.x),int(g.player.z),g.player.l)
		else: g.player.give(item)
	note(("已放在脚边" if drop else "已领取")+"   "+tr(DB.items[id].name)+" × "+str(count))
func clock_page(b:VBoxContainer)->void:
	var day:=number(int(g.sim.day())+1,1,36500); var hour:=number(int(g.sim.hour()),0,23)
	row(b,[Kit.label("生存日"),day,Kit.label("时刻"),hour,btn("跳到指定日期",func(): jump(int(day.value),int(hour.value)))])
	var presets:=HBoxContainer.new()
	for d in [1,2,7,30,90,180,365,730]: presets.add_child(btn("第 %d 天"%d,jump.bind(d,8)))
	b.add_child(presets)
	b.add_child(Kit.label("一天从 08:00 开始。跳转只更新日期、危机和供电供水，倒拨时间不会复活死者或还原物资。",12,Kit.DIM))
	b.add_child(HSeparator.new())
	var hours:=number(24,1,8760)
	row(b,[Kit.label("逐步模拟"),hours,Kit.label("小时"),btn("开始模拟",func(): simulate(int(hours.value)*60)),btn("停止",func(): cancel=true)])
	b.add_child(Kit.label("逐分钟推进饥渴、居民、农业、机器与危机。关闭面板可停止。模拟不自动保存，建议先另存。",12,Kit.WARN))
	var weather:=HBoxContainer.new()
	for t in ["clear","rain","storm","fog","snow"]:
		weather.add_child(btn(tr(t.capitalize()),set_weather.bind(t)))
	b.add_child(weather)
	var speed:=number(g.cfg.day_len,1,240)
	row(b,[Kit.label("现实分钟 / 游戏日"),speed,btn("应用",func(): g.cfg.day_len=speed.value; note("已调整一天长度")),btn("切换供电",power.bind("power")),btn("切换供水",power.bind("water"))])
	b.add_child(btn("保存独立测试副本",snapshot))
func snapshot()->void:
	if running or g.online(): note("请在单机且停止模拟后保存"); return
	var slot:="test_"+str(Time.get_ticks_msec())+"_"+str(int(Time.get_unix_time_from_system()))
	note(("已保存 "+slot) if g.save_game(slot) else "保存失败")
func power(key:String)->void:
	var enabled:=g.sim.grid_on() if key=="power" else g.sim.water_on()
	if enabled: g.sim.restored.erase(key)
	else: g.sim.restored[key]=true
	if key=="power": g.sim.power_day=-1.; g.sim.out_till=-1.
	else: g.sim.water_day=-1.
	g.relight(); note("供电 %s    供水 %s"%[g.sim.grid_on(),g.sim.water_on()])
func set_weather(t:String)->void:
	ui._wx(t)
	if t=="snow": g.sim.snow=.9; g.sim.tnoise=-24.; g.sim.temp=-4.
	else: g.sim.snow=0.; g.sim.tnoise=0.
	note("当前天气  "+tr(t.capitalize()))
func jump(day:int,hour:int)->void:
	if running: return
	g.time=(day-1)*1440.+posmod(hour-8,24)*60.
	g.outbreak.last_hour=-1; g.outbreak.update(); g.sim.over=clampf(g.sim.day()*.013,0,1); g.relight()
	g.zeds.stream(g.net.points() if g.online() else [Vector2(g.player.x,g.player.z)])
	ui.wins.debug.refresh()
	note("第 %d 天  %02d:00    %s    供电 %s    供水 %s"%[day,hour,g.outbreak.caption(),g.sim.grid_on(),g.sim.water_on()])
func simulate(minutes:int)->void:
	if running or g.online(): note("逐分钟模拟仅限单机，或已有模拟正在运行"); return
	running=true; cancel=false
	var count:=0
	while count<minutes and not cancel and not g.over and ui.wins.has("debug"):
		var end:=Time.get_ticks_usec()+8000
		while count<minutes and not g.over and Time.get_ticks_usec()<end:
			g.tick_minute(true); count+=1
		note("模拟 %d / %d 分钟   ·   第 %d 天   ·   幸存者 %d   ·   随时可以停止"%[count,minutes,int(g.sim.day())+1,g.npcs.L.size()])
		await ui.get_tree().process_frame
		if not is_instance_valid(g) or not is_instance_valid(ui): return
	running=false; note("已推进 %d 分钟，当前第 %d 天"%[count,int(g.sim.day())+1])
func character(b:VBoxContainer)->void:
	var p:=g.player
	row(b,[btn("恢复健康",func():
		var fx:=p.body.fx; p.body=Body.new(); p.body.fx=fx; note("状态已恢复")
	),btn("无敌 "+str(g.god),func(): g.god=not g.god; ui.wins.debug.refresh()),btn("全视野 "+str(g.god_eye),func():
		g.god_eye=not g.god_eye; g.stage.overlay.set_shader_parameter("reveal",1. if g.god_eye else 0.); ui.wins.debug.refresh()
	),btn("全技能 10",func():
		for k in Player.SKILLS: p.lv[k]=10
		ui.wins.debug.refresh()
	)])
	grid(b,Player.SKILLS,func(k): return p.level(k),func(k,v): p.lv[k]=int(v),0,10)
func grid(b:VBoxContainer,keys:Array,read:Callable,write:Callable,lo:float,hi:float)->void:
	var grid_:=GridContainer.new(); grid_.columns=6; grid_.add_theme_constant_override("h_separation",9)
	for k in keys:
		var field:=number(float(read.call(k)),lo,hi)
		field.value_changed.connect(func(v): write.call(k,v))
		var label:=Kit.label(tr(str(k).capitalize()),12); label.custom_minimum_size.x=104
		grid_.add_child(label); grid_.add_child(field)
	b.add_child(grid_)
func sandbox(b:VBoxContainer)->void:
	b.add_child(Kit.label("即时调整当前世界。生成时选定的地形、初始物资和历史事件不会重置。",12,Kit.DIM))
	var grid_:=GridContainer.new(); grid_.columns=6
	for row_ in Menu.SAND:
		var k:String=row_[0]
		if k in ["grace","npcs","power","water","zpop"]: continue
		var box:=number(g.cfg[k],row_[2],row_[3],row_[4]); var title:=Kit.label(tr(row_[1]),12); title.custom_minimum_size.x=129
		box.value_changed.connect(func(v): g.cfg[k]=int(v) if k=="zmax" else v)
		grid_.add_child(title); grid_.add_child(box)
	b.add_child(grid_)
	var count:=number(10,1,200)
	row(b,[count,btn("生成丧尸",func(): ui.spawn_z(int(count.value))),btn("清除附近丧尸",func(): g.zeds.L.clear()),btn("显示密度",func(): ui.density=not ui.density; ui.draw_dbg.queue_redraw())])
	var x:=number(g.player.x,1,Grid.W-2); var y:=number(g.player.z,1,Grid.H-2)
	row(b,[Kit.label("位置 X / Y"),x,y,btn("传送到附近空地",func():
		if g.player.car: note("请先下车"); return
		var pos:=g.free_near(x.value,y.value)
		if pos==Vector2.ZERO: note("附近没有安全落点"); return
		g.player.cancel(); g.player.x=pos.x; g.player.z=pos.y; g.player.l=0; g.player.y=g.g.ground_y(pos.x,pos.y,0)
		g.player.vx=0; g.player.vz=0; note("已传送")
	)])
func people(b:VBoxContainer)->void:
	var count:=number(3,1,50)
	row(b,[count,btn("生成幸存者",func():
		for i in int(count.value): g.npcs.spawn(g.player.x+3+i%6,g.player.z+2+i/6,false)
		note("幸存者 %d"%g.npcs.L.size())
	),btn("推进营地建设",func(): g.npcs._settle_hour(); ui.wins.debug.refresh())])
	row(b,[btn("农业物资",func(): ui.kit(["shovel","wateringcan","hen"],["seed_wheat","seed_corn","animalfeed"])),btn("生产线物资",func(): ui.kit(["hammer","saw","wrench","enginepart"],["nails","plank","scrapmetal","screws","electronics","sheetmetal","wire"])),btn("运行一轮生产",func():
		var made:=0
		for o in g.sim.all("machine"):
			if WorldSim.Industry.batch(g,o): made+=1
		note("已完成 %d 批"%made)
	)])
	var list:=VBoxContainer.new()
	for tent in g.npcs.hubs:
		list.add_child(Kit.label("营地 %d    居民 %d    防线 %d/8    坐标 %d, %d"%[tent.st.camp,tent.st.get("residents",0),tent.st.get("fortified",0),tent.x,tent.y]))
	for o in g.sim.all("machine"):
		list.add_child(Kit.label("Lv.%d   %s   %s"%[WorldSim.Industry.tier(o),WorldSim.Industry.recipe(g,WorldSim.Industry.job(o)),WorldSim.Industry.issue(g,o)]))
	b.add_child(Kit.scroll(list,Vector2(748,240)))
func vehicles(b:VBoxContainer)->void:
	var list:=VBoxContainer.new()
	for id in CarVisual.defs():
		list.add_child(btn(tr(CarVisual.defs()[id].name)+"  ·  "+id,spawn_car.bind(id)))
	b.add_child(Kit.scroll(list,Vector2(745,282)))
	b.add_child(btn("当前车辆加满油并修复",func():
		var c=g.player.car
		if not c: note("先进入驾驶位"); return
		c.fuel=c.d().tank; c.batt=1.; c.key=true; c.body=1.
		for k in c.parts: c.parts[k]=1.
		note("车辆已修复")
	))
func spawn_car(id:String)->void:
	for offset in [Vector2(5,0),Vector2(-5,0),Vector2(0,5),Vector2(0,-5)]:
		var pos:Vector2=Vector2(g.player.x,g.player.z)+offset
		var ok:=true
		for x in range(-2,3):
			for y in range(-4,5):
				if not Grid.inside(int(pos.x)+x,int(pos.y)+y) or not g.nav.star.has_point(Grid.ci(int(pos.x)+x,int(pos.y)+y)): ok=false
		if not ok: continue
		var c:=g.cars.add(id,pos.x,pos.y,0.,1.); c.locked=false; c.key=true; c.fuel=c.d().tank; c.batt=1.; note("车辆已放置"); return
	note("附近空间不足，请到开阔处重试")
