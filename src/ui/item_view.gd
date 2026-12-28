class_name ItemView extends PanelContainer
## One row for an item. Drag it to another list, a worn slot, the hotbar or the world; double-click moves it across.
var item:Item
var box:ItemBox
var ui
static func make(u,i:Item,b:ItemBox)->ItemView:
	var v:=ItemView.new(); v.ui=u; v.item=i; v.box=b; v.mouse_filter=Control.MOUSE_FILTER_STOP; var s:=StyleBoxFlat.new(); s.bg_color=Color(1,1,1,.05) if u.sel==i else Color(1,1,1,.0); s.set_content_margin_all(1); v.add_theme_stylebox_override("panel",s)
	var t:=TextureRect.new(); t.texture=Kit.icons.get(i.id); t.custom_minimum_size=Vector2(29,29); t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; t.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST; t.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var worn:bool=u.G.player.eq.values().has(i); var l:=Kit.label(i.title()+(" ●" if worn else ""),14,Kit.BAD if i.stage()==2 else (Kit.WARN if i.stage()==1 or i.cond<.25 else (Color("e8dcb0") if worn else Kit.INK))); l.size_flags_horizontal=SIZE_EXPAND_FILL; l.clip_text=true; l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var w:=Kit.label("%.1f"%i.weight(),12,Kit.DIM); w.mouse_filter=Control.MOUSE_FILTER_IGNORE; var h:=Kit.hbox([t,l,w],5); h.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var uses:Array=u.G.workshop.uses.get(i.id,[])
	if not uses.is_empty() and i.stage()<2:
		var need:bool=u.wanted.has(i.id) and u.G.workshop.usable(i) and b not in u.G.player.carried()
		var q:=Kit.button(("◆ " if need else "")+u.tr("Uses"),u.bench.reverse.bind(i.id),u.describe(i))
		q.add_theme_font_size_override("font_size",12)
		q.add_theme_stylebox_override("normal",Kit.box(Color("413427" if need else "1b2a2d"),Kit.AMBER if need else Kit.LINE,4))
		q.add_theme_color_override("font_color",Kit.WARN if need else Kit.CYAN)
		h.add_child(q)
	v.add_child(h); v.tooltip_text=u.describe(i)
	v.mouse_entered.connect(func(): s.bg_color=Color("344648"))
	v.mouse_exited.connect(func(): s.bg_color=Color(1,1,1,.05) if u.sel==i else Color.TRANSPARENT)
	return v
func _gui_input(e:InputEvent)->void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if box in ui.G.player.carried(): ui.menu(ui.G.inter.item(item),item.title())
			else:
				var actions:=[ui.G.inter.a(tr("Take"),func(): ui.swap(item,box))]
				if (item.has("note") or item.has("map") or item.n>1) and not (ui.G.online() and box.holder is WObj and box.holder.has("field")):
					for a in ui.G.inter.item(item):
						if a.t in [tr("Read"),tr("Study map"),tr("Split stack")] and (item.has("note") or item.has("map") or a.t==tr("Split stack")):
							actions.append(a)
				ui.menu(actions,item.title())
			accept_event()
		elif e.button_index==MOUSE_BUTTON_LEFT:
			ui.sel=item
			if e.double_click or e.shift_pressed: ui.swap(item,box)
func _get_drag_data(_p:Vector2):
	var t:=TextureRect.new(); t.texture=Kit.icons.get(item.id); t.custom_minimum_size=Vector2(40,40); t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; set_drag_preview(t); return {"item":item,"box":box}
