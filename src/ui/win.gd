class_name Win extends PanelContainer
## Draggable window with a title strip. `fill` rebuilds the body; the owner calls refresh() when game state changes.
var body:=VBoxContainer.new()
var fill:Callable
var drag:=false
var off:=Vector2.ZERO
var title:Label
var ui
var live:=false       # rebuild on state changes
func setup(u,t:String,f:Callable,pos:Vector2,mn:=Vector2(260,80))->Win:
	ui=u; fill=f; custom_minimum_size=mn; position=pos; title=Kit.heavy(t,17,Kit.WARN); title.mouse_filter=Control.MOUSE_FILTER_PASS; title.size_flags_horizontal=SIZE_EXPAND_FILL; var x:=Kit.button("×",func(): ui.shut(self)); x.custom_minimum_size=Vector2(22,18); var top:=Kit.hbox([title,x]); top.mouse_filter=Control.MOUSE_FILTER_PASS; add_child(Kit.vbox([top,HSeparator.new(),body],3)); mouse_filter=Control.MOUSE_FILTER_STOP; refresh(); return self
func refresh()->void:
	var sc:=0.0; var old:=_scroller(body); if old: sc=old.scroll_vertical
	for c in body.get_children(): body.remove_child(c); c.queue_free()
	fill.call(body); var n:=_scroller(body)
	if n and sc>0: n.set_deferred("scroll_vertical",int(sc))
	_fit.call_deferred()
func _fit()->void:
	if not is_inside_tree(): return
	reset_size()
	position=position.clamp(Vector2(5,5),(get_parent().size-size-Vector2(5,5)).max(Vector2(5,5)))
func _scroller(n:Node)->ScrollContainer:
	if n is ScrollContainer: return n
	for c in n.get_children(): var r:=_scroller(c); if r: return r
	return null
func _gui_input(e:InputEvent)->void:
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		drag=e.pressed and e.position.y<34; off=e.position
		if e.pressed: move_to_front()
	elif e is InputEventMouseMotion and drag: position=(position+e.position-off).clamp(Vector2.ZERO,(get_parent().size-size).max(Vector2.ZERO))
