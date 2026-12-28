extends RefCounted
## The recipe browser keeps one selection. Details are fed by Workshop's
## allocation for the current room, with direct links to parts and suppliers.
var ui
var G:Game
var selected:="shortbow"
var from_item:=""
var stack:=[]
var chosen:=""
var stock:={}
var rendered:={}
var suggested:=""
func _init(owner_ui)->void:
	ui=owner_ui; G=ui.G
func tab(group:String)->void:
	ui.cgroup=group; ui.ctext=""; from_item=""; chosen=""; selected=""; stack.clear()
	ui.wins.craft.refresh()
func show(id:String)->void:
	if not G.workshop.book.has(id): return
	selected=id; ui.ctext=""; from_item=""; chosen=""
	ui.cgroup=G.workshop.book[id][2]
	ui.open("craft")
func jump(id:String)->void:
	if selected!="" and selected!=id: stack.append(selected)
	show(id)
func reverse(id:String)->void:
	from_item=id; ui.ctext=""; selected=""; chosen=""; stack.clear()
	ui.open("craft")
func pick(id:String)->void:
	selected=id; chosen=""; ui.wins.craft.refresh()
func tracking(id:String)->void:
	G.workshop.pin("" if G.workshop.goal()==id else id)
	ui.wins.craft.refresh()
func image(id:String,sz:int)->TextureRect:
	if id.begins_with("build/"): return Kit.icon("brick",sz-5,Kit.WARN)
	var t:=TextureRect.new(); t.texture=Kit.icons.get(id)
	t.custom_minimum_size=Vector2(sz,sz); t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	t.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST; t.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return t
func label(text:String,sz:int,col:Color,width:int)->Label:
	var l:=Kit.label(text,sz,col); l.custom_minimum_size.x=width
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return l
func chip(t:String,f:Callable,active:=false,tip:="")->Button:
	var q:=Kit.button(t,f,tip); q.add_theme_font_size_override("font_size",13)
	if active:
		q.add_theme_color_override("font_color",Kit.WARN)
		q.add_theme_stylebox_override("normal",Kit.box(Color("413327"),Color("bd8043"),6))
	return q
func render(body:VBoxContainer)->void:
	var wk:=G.workshop; var id:=wk.goal()
	stock=wk.snapshot(); rendered.clear()
	suggested=wk.next_step(id,stock) if id!="" else ""
	var tabs:=HFlowContainer.new()
	for group in [""]+wk.groups:
		tabs.add_child(chip(tr("Available" if group=="" else group),tab.bind(group),from_item=="" and ui.ctext=="" and ui.cgroup==group))
	body.add_child(tabs)
	var search:=LineEdit.new(); search.placeholder_text=tr("Find by item, tool or recipe"); search.text=ui.ctext
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.text_submitted.connect(func(s): ui.ctext=s.strip_edges(); from_item=""; selected=""; stack.clear(); search.release_focus(); ui.wins.craft.refresh())
	var head:=Kit.hbox([search])
	if from_item!="": head.add_child(chip(tr("Uses for %s")%tr(DB.items[from_item].name)+"   ×",tab.bind("Weapons"),true))
	if not stack.is_empty(): head.add_child(chip("‹  "+tr(wk.book[stack.back()][1]),func(): show(stack.pop_back())))
	if id!="": head.add_child(chip(tr("Tracking · %s")%tr(wk.book[id][1]),show.bind(id),true))
	body.add_child(head)
	var listing:=[]; var keyword:String=ui.ctext.to_lower()
	for r in wk.book.values():
		if from_item!="":
			if not r[0] in wk.uses[from_item]: continue
		elif keyword!="":
			var words:=[tr(r[1]),tr(r[2]),r[6]]
			if not r[0].begins_with("build/"): words.append(tr(DB.items[r[7].get_slice("*",0)].name))
			if r[5]!="-":
				for tag in r[5].split(","): words.append(tr(str(tag).capitalize()))
			if r[6]!="-":
				for q in r[6].split(","): words.append(G.ing_name(q))
			if not " ".join(words).to_lower().contains(keyword): continue
		elif ui.cgroup!="" and r[2]!=ui.cgroup: continue
		var p:=wk.plan(r,stock)
		if from_item=="" and keyword=="" and ui.cgroup=="" and p.why!="": continue
		listing.append(r[0]); rendered[r[0]]=p
	listing.sort_custom(func(a,b): return _rank(a)<_rank(b))
	if selected not in listing: selected=listing[0] if not listing.is_empty() else ""; chosen=""
	var v:=VBoxContainer.new(); v.add_theme_constant_override("separation",3)
	var height:=clampf(ui.size.y-257.,364.,508.)
	for key in listing:
		var r:PackedStringArray=wk.book[key]; var p:Dictionary=rendered[key]
		var t:=chip("",pick.bind(key),key==selected,p.why)
		t.custom_minimum_size=Vector2(308,54)
		var avail:bool=p.why==""
		var subtitle:String=tr("Next step") if key==suggested and avail else tr("Ready to make") if avail else (tr("%d missing types")%p.short if p.short>0 else p.why)
		var nm:=Kit.heavy(tr(r[1]),14,Kit.INK); nm.clip_text=true
		var desc:=Kit.label(subtitle,12,Kit.GOOD if avail else Kit.DIM); desc.clip_text=true
		var text:=Kit.vbox([nm,desc],0); text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row:=Kit.hbox([image(r[7].get_slice("*",0),37),text,Kit.icon("check" if avail else "arrow",15,Kit.GOOD if avail else Kit.DIM)],10)
		t.add_child(row); row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left=9; row.offset_right=-11; row.offset_top=5; row.offset_bottom=-5
		for el in [row,text,nm,desc]: el.mouse_filter=Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
	var details:=VBoxContainer.new(); details.add_theme_constant_override("separation",8)
	if selected!="": _detail(details,wk.book[selected],rendered[selected])
	else:
		v.add_child(label(tr("Nothing here yet. Pick a category to see what each recipe needs. Materials in reach count too."),13,Kit.DIM,280))
		details.add_child(Kit.heavy(tr("Start with what you found"),19,Kit.WARN))
		for key in ["flake","shortbow","spear","bandages","planks"]: details.add_child(chip(tr(wk.book[key][1]),show.bind(key)))
	var sheet:=Kit.surface(Kit.WELL,12); sheet.add_child(Kit.scroll(details,Vector2(561,height-24)))
	body.add_child(Kit.hbox([Kit.scroll(v,Vector2(337,height)),sheet],14))
	# Do not retain references to contents of a shelf after leaving the window.
	stock={}; rendered={}
func _rank(id:String)->int:
	var p:Dictionary=rendered[id]
	if id==suggested: return -2
	if id==G.workshop.goal(): return -1
	return 0 if p.why=="" else (1 if p.short==0 else 1+p.short)
func _detail(b:VBoxContainer,r:PackedStringArray,p:Dictionary)->void:
	var wk:=G.workshop; var output:=r[7].get_slice("*",0)
	var building:=output.begins_with("build/")
	var item:Dictionary=DB.items.get(output,{"name":r[1],"cat":"building"}); var first:=r[7].get_slice(",",0)
	var text:=tr(item.name)+("" if building else "  ×"+first.get_slice("*",1))
	if "," in r[7]: text+="   +   "+G.ing_name(r[7].get_slice(",",1))
	var skill:=r[4].get_slice(":",0); var lvl:=G.player.level(skill)
	var work:=tr(skill.capitalize())+("  Lv.%d"%(lvl))+(" / Lv."+r[4].get_slice(":",1) if int(r[4].get_slice(":",1))>0 else "")+"     ·     %.1f s     ·     +%s XP"%[float(r[3])*(1.2-lvl*.06)/G.player.body.arm_factor()/(1.+G.player.body.f("craftspeed")),r[9]]
	var name_:=Kit.vbox([label(text,18,Kit.INK,272),Kit.label(work,12,Kit.DIM)],4)
	name_.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pin:=chip(tr("Untrack" if wk.goal()==r[0] else "Track recipe"),tracking.bind(r[0]),wk.goal()==r[0])
	b.add_child(Kit.hbox([image(output,58),name_,pin],12))
	var tip:=""
	if item.cat=="melee": tip=tr("Damage %d  Reach %.1f m")%[int(item.dmg),float(item.rng)]+"   ·   "+tr("Thrust" if item.kind=="pierce" else ("Sweep" if item.kind=="blunt" else "Quiet cut"))
	elif item.has("bow"): tip=tr("Damage %d  Range %d m  Heard at %d m")%[int(item.dmg),int(item.rng),int(item.noise)]+"   ·   "+tr("Hold aim to draw. Fire to release.")
	elif output in ["arrow","broadhead"]: tip=tr("R switches arrows. Retrieve surviving shafts where they land.")
	elif output=="build/range": tip=tr("Practice from at least three metres. The first six hits each day train your aim. Pick arrows up at the base.")
	elif building: tip=tr("Choose a spot to build. Turn with Z or X, right-click to stop.")
	elif not wk.uses[output].is_empty():
		var names:=[]
		for ref in wk.uses[output].slice(0,4): names.append(tr(wk.book[ref][1]))
		tip=tr("Used for · %s")%"  /  ".join(names)
	if tip!="": b.add_child(label(tip,13,Kit.CYAN,528))
	var tools:=[]
	for tool in p.tools: tools.append(tr(str(tool[0]).capitalize())+("  ✓" if tool[1] else "  ×"))
	if r[8]!="-": tools.append(tr("Workbench" if r[8]=="bench" else "Stove")+("  ✓" if stock[r[8]] else "  ×"))
	if tools.size()>0: b.add_child(label(tr("Tools: %s")%"     ".join(tools),13,Kit.DIM,530))
	b.add_child(HSeparator.new())
	var line:=Kit.hbox([Kit.heavy(tr("Materials"),14),Kit.spacer(),Kit.label(tr("Pack  /  Nearby  /  Needed"),12,Kit.DIM)])
	b.add_child(line)
	if chosen=="" and not p.needs.is_empty():
		chosen=p.needs[0].key
		for row in p.needs:
			if row.left>0: chosen=row.key; break
	for row in p.needs:
		var title:=str(row.label)
		if title.length()>27: title=title.left(25)+"…"
		var control:=chip(title,_select.bind(row.key),chosen==row.key,row.label)
		control.alignment=HORIZONTAL_ALIGNMENT_LEFT; control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var nums:=Kit.heavy("%s     +     %s     /     %d"%[str(snappedf(row.own,.1)) if row.key=="water" else str(int(row.own)),str(snappedf(row.near,.1)) if row.key=="water" else str(int(row.near)),row.n],14,Kit.GOOD if row.left<=0 else Kit.WARN)
		nums.custom_minimum_size.x=150; nums.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(Kit.hbox([control,nums],10))
	if chosen!="":
		var possible:=wk.sources(chosen)
		var note:=wk.hint(chosen)
		var held:=false
		for it in G.player.eq.values():
			if it and G._match(it,chosen): held=true
		if held: note=tr("Put equipped ingredients away before using them.")
		if note!="": b.add_child(label(note,13,Kit.WARN if held else Kit.DIM,526))
		var actions:=HFlowContainer.new()
		for part in possible:
			var sub:PackedStringArray=wk.book[part]
			var ready:bool=wk.plan(sub,stock).why==""
			actions.add_child(chip(("✓  " if ready else "›  ")+tr(sub[1]),jump.bind(part),ready))
		var place:=wk.site(chosen)
		if not place.is_empty():
			var where:=chip(tr("Mark · %s (%d m)")%[str(place.name).left(25),place.d],_mark.bind(place),false,tr("Likely source. Contents vary."))
			where.add_theme_color_override("font_color",Kit.CYAN); actions.add_child(where)
		if actions.get_child_count(): b.add_child(actions)
		else: actions.free()
	if r[5]!="-" and G.player.tool("knife")==null and "knife" in r[5]:
		b.add_child(chip("›  "+tr("Chip a Knife"),jump.bind("flake")))
	b.add_child(HSeparator.new())
	var next:=wk.next_step(r[0],stock)
	if next!="" and r[0]!=next:
		var mid:PackedStringArray=wk.book[next]
		b.add_child(chip(tr("First · %s")%tr(mid[1]),G.craft.bind(mid),true,tr("Keeps the final recipe pinned.")))
	var consume:=[]
	for debit in p.take:
		if debit[0]!=null and debit[1].cat()!="water": consume.append(tr(debit[1].d().name)+" ×"+str(roundi(debit[2])))
	if not consume.is_empty() and p.why=="": b.add_child(label(tr("Will use · %s")%"   ".join(consume),12,Kit.DIM,510))
	var q:=chip(tr("Build" if building else "Make"),G.craft.bind(r),p.why=="")
	var five:=chip("×5",_batch.bind(r))
	q.disabled=p.why!=""; five.disabled=q.disabled; five.visible=not building
	q.custom_minimum_size.x=96
	var why:=label(p.why if q.disabled else tr("Ready to make"),13,Kit.WARN if q.disabled else Kit.GOOD,285)
	why.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_child(Kit.hbox([why,q,five]))
	if p.short>0: b.add_child(label(tr("Track this recipe to highlight missing supplies while searching."),12,Kit.DIM,495))
func _select(key:String)->void:
	chosen=key; ui.wins.craft.refresh()
func _mark(place:Dictionary)->void:
	G.workshop.mark(place)
	ui.shut(ui.wins.craft)
	if ui.wins.has("inv"): ui.shut(ui.wins.inv)
func _batch(r:PackedStringArray)->void:
	for q in 5: G.craft(r)
