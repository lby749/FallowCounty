extends Control
## Draw the selected county with the actual street and water definitions.
const Atlas=preload("res://src/world/atlas.gd")
var index:=1
var chosen:=0
var pins:Array[Button]=[]
var ids:Array[int]=[]
var points:Array[Vector2]=[]
func set_sites(site:int,choose:Callable)->void:
	chosen=site
	for i in Atlas.sites_for(index):
		if i==0: continue
		ids.append(i)
		var b:=Kit.button(tr(Atlas.SITES[i][0]),choose.bind(i),tr(Atlas.SITES[i][6]))
		b.add_theme_font_size_override("font_size",13)
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		if i==chosen: Kit.highlight(b)
		else:
			b.add_theme_stylebox_override("normal",Kit.box(Color("112123"),Color("ffd39b"),5,1,4))
			b.add_theme_stylebox_override("hover",Kit.box(Color("65462d"),Kit.AMBER,5,1,4))
		add_child(b); pins.append(b)
	resized.connect(_layout_sites)
	_layout_sites()
func _layout_sites()->void:
	if size.x<100: return
	var unit:=minf(size.y,size.x)-32.
	var left:=(size-Vector2.ONE*unit)*.5-Vector2(0,12)
	var side:=1600. if index==5 else (640. if index else 320.)
	points.clear()
	for j in pins.size():
		var delta:Vector2=[Vector2(6,8),Vector2(9,7),Vector2(8,9),Vector2(10,29),Vector2.ZERO,Vector2.ZERO][j]
		var pt:=left+(Atlas.site_anchor(index,ids[j])+delta)*(unit/side)
		var b:=pins[j]; b.reset_size()
		var to_left:=pt.x<size.x*.5 or (index==3 and j==1)
		if index==3 and j==3: to_left=false
		var x:=pt.x-b.size.x-11 if to_left else pt.x+11
		b.position=Vector2(clampf(x,2,size.x-b.size.x-2),clampf(pt.y-b.size.y*.5+({2:22,6:-32}.get(ids[j],0) if index==5 else 0),2,unit-b.size.y+3)).round()
		points.append(pt)
	queue_redraw()
func _gui_input(event:InputEvent)->void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		for i in points.size():
			if points[i].distance_to(event.position)<10:
				accept_event(); pins[i].pressed.emit(); return
func _draw()->void:
	var paper:=Color("b4b899").lerp(Atlas.COLORS[index],.35)
	var ink:=Color("233839"); var road:=Color("f1ddb2")
	draw_rect(Rect2(Vector2.ZERO,size),Color("0b1518"))
	var unit:=minf(size.y,size.x)-32.
	var left:=(size-Vector2.ONE*unit)*.5-Vector2(0,12)
	var map:=Rect2(left,Vector2.ONE*unit)
	draw_rect(map,paper)
	var side:=1600. if index==5 else (640. if index else 320.)
	var scale_:=unit/side
	var im:=Image.create(192,192,false,Image.FORMAT_RGB8)
	for y in 192:
		for x in 192:
			var n:=hash([index,x>>1,y>>1])%60
			var v:=sin(.117*x+.062*y)+cos(.126*y-.06*x)+.4*sin(x*.4+y*.32)
			var col:=paper.darkened(n*.00078)
			if v>[.70,1.,.33,1.2,-.10,.55][index]: col=col.lerp(Color("527667") if index!=4 else Color("809d98"),.62)
			if (Atlas.county_water(side*x/192.,side*y/192.) if index==5 else Atlas.water(index,side*x/192.,side*y/192.)):  col=Color("54808b")
			im.set_pixel(x,y,col)
	var texture:=ImageTexture.create_from_image(im)
	set_meta("base",texture)
	draw_texture_rect(texture,map,false)
	for i in range(1,8):
		var d:=i*unit/8.
		draw_line(left+Vector2(d,0),left+Vector2(d,unit),Color(ink,.19))
		draw_line(left+Vector2(0,d),left+Vector2(unit,d),Color(ink,.19))
	if index!=0:
		var roads:=Atlas.county_roads() if index==5 else Atlas.network(index)
		var shift:=Vector2(Atlas.SHIFT) if index==5 else Vector2.ZERO
		for key in roads:
			var start:=left+(Vector2(Atlas.corner(key.x,key.y))+Vector2(4,4))*scale_
			var end:=start+(Vector2(52,0) if key.z==0 else Vector2(0,48))*scale_
			draw_line(start,end,Color("817a63"),3.)
			draw_line(start,end,road,1.8)
		var plan:=Atlas.rows(index)
		for row in plan.size():
			var cells:String=plan[row]
			for x in cells.length():
				var t:=cells[x]
				if t==".": continue
				var pt:=left+(Atlas.centre(x,row)+shift)*scale_
				var tone:=Color("915834") if t in ["D","I","T","W","P"] else (Color("546745") if t in ["B","X","K","L","J"] else Color("6d6050"))
				for j in (2 if t in ["K","B","L","X"] else 4):
					var k:=.50 if index==5 else 1.
					draw_rect(Rect2(pt+Vector2(-8+9*(j%2),-7+8*(j/2))*k,Vector2(7,5)*k),tone)
		if index==5:
			for pos in Atlas.RURAL: draw_rect(Rect2(left+Atlas.centre(pos.x,pos.y)*scale_-Vector2(3,2),Vector2(6,4)),Color("734627"))
		for area in Atlas.areas(index):
			var pt:=left+(Atlas.centre(area[1],area[2])+shift)*scale_
			draw_circle(pt,5.,ink); draw_circle(pt,3.,Color("fbb268"))
	else:
		for x in WorldGen.SX:
			var start:=Vector2(x+3.5,0. if x==140 else 44.)
			draw_line(left+start*scale_,left+Vector2(start.x,320. if x==140 else 243.)*scale_,road,5.)
		for y in WorldGen.SY:
			var start:=Vector2(0. if y==140 else 36.,y+3.5)
			draw_line(left+start*scale_,left+Vector2(320. if y==140 else 251.,start.y)*scale_,road,5.)
	draw_rect(map,ink,false,2.)
	var font:=Kit.theme.default_font
	draw_rect(Rect2(left+Vector2(0,unit),Vector2(unit,26)),Color(ink,.95))
	draw_string(font,left+Vector2(9,unit+18),Atlas.TITLES[index],HORIZONTAL_ALIGNMENT_LEFT,-1,13,Kit.INK)
	draw_string(font,left+Vector2(unit-57,unit+18),"FC / %02d"%index,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Kit.WARN)
	draw_string(font,left+Vector2(unit+10,17),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Kit.INK)
	draw_colored_polygon([left+Vector2(unit+14,24),left+Vector2(unit+10,37),left+Vector2(unit+18,37)],Kit.WARN)
	for j in points.size():
		var pt:=points[j]; var active:=chosen==ids[j]
		var col:=Kit.AMBER if active else Color("fff1c8")
		draw_line(pt,pins[j].get_rect().get_center(),ink,4)
		draw_line(pt,pins[j].get_rect().get_center(),col,2)
		draw_circle(pt,8 if active else 6,ink)
		draw_circle(pt,6 if active else 4,col)
		draw_circle(pt,2,ink)
