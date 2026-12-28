class_name DropZone extends PanelContainer
## Accepts dragged items and hands them to a callback.
var on_drop:Callable
var on_click:Callable
func _can_drop_data(_p:Vector2,d)->bool: return d is Dictionary and d.has("item")
func _drop_data(_p:Vector2,d)->void: on_drop.call(d.item,d.box)
func _gui_input(e:InputEvent)->void:
	if e is InputEventMouseButton and e.pressed and on_click.is_valid(): on_click.call(e.button_index)
