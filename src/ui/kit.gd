class_name Kit extends RefCounted
## Fallow County field kit. Graphite, warm paper, oxide orange and faded teal.
static var theme:Theme
static var icons:={}
static var icon_tex:ViewportTexture
const INK:=Color("f4efdf")
const DIM:=Color("b4c0bc")
const LINE:=Color("455453")
const WARN:=Color("ffb160")
const BAD:=Color("ff8266")
const GOOD:=Color("97d7b1")
const CYAN:=Color("87c8db")
const PANEL:=Color("101c20f6")
const WELL:=Color("0b1418ee")
const AMBER:=Color("f4a158")
const PATHS:={
	"bag":"M8 6V4Q8 2 10 2H14Q16 2 16 4V6 M5 11V9Q5 6 8 6H16Q19 6 19 9V20Q19 22 17 22H7Q5 22 5 20Z M8 19V14H16V19 M9 10H15 M2 12V18 M22 12V18",
	"heart":"M12 21L3 12Q-1 5 6 3Q10 2 12 7Q15 1 20 4Q24 7 21 12Z M3 12H8L10 9L13 15L15 12H21",
	"head":"M7 7A5 5 0 1 0 17 7A5 5 0 1 0 7 7 M3 21V19Q4 15 9 15H15Q20 15 21 19V21 M11 15L12 18L13 15 M12 18V21",
	"craft":"M4 3L18 17 M3 5L5 3L9 5L6 8Z M18 17L21 20L20 21L17 18 M10 14L5 20Q3 22 2 19L8 12 M13 8L15 6Q15 2 20 2L17 5L19 7L22 4Q23 9 18 9L16 11",
	"brick":"M2 12L12 3L22 12 M5 10V21H19V10 M10 21V14H14V21 M16 6V4H19V9",
	"people":"M6 9A3 3 0 1 0 12 9A3 3 0 1 0 6 9 M2 20V18Q3 15 7 15H11Q15 15 16 18V20 M16 5Q20 5 20 9Q20 12 17 12 M18 15Q22 16 22 19V20",
	"map":"M2 6L9 3L15 6L22 3V18L15 21L9 18L2 21Z M9 3V18 M15 6V21",
	"book":"M6 3H20V21H6Q3 21 3 18V6Q3 3 6 3Z M4 17H20 M8 7H16 M8 11H13",
	"gear":"M10 2H14L15 5L18 6L20 5L22 9L20 11V13L22 15L20 19L17 18L15 19L14 22H10L9 19L6 18L4 19L2 15L4 13V11L2 9L4 5L7 6L9 5Z M9 12A3 3 0 1 0 15 12A3 3 0 1 0 9 12",
	"signal":"M12 11V21 M8 21H16 M10 11A2 2 0 1 0 14 11A2 2 0 1 0 10 11 M8 6Q3 11 8 16 M16 6Q21 11 16 16 M5 3Q-3 11 5 19 M19 3Q27 11 19 19",
	"pin":"M12 22Q4 14 4 9A8 8 0 0 1 20 9Q20 14 12 22Z M9 9A3 3 0 1 0 15 9A3 3 0 1 0 9 9",
	"speed":"M14 2L4 14H11L10 22L20 9H13Z",
	"food":"M5 3V10L8 12L11 10V3 M8 3V21 M18 3Q14 6 15 14H18 M18 3V21",
	"drop":"M12 2Q5 11 5 15A7 7 0 0 0 19 15Q19 11 12 2Z M9 15Q9 18 12 18",
	"time":"M2 12A10 10 0 1 0 22 12A10 10 0 1 0 2 12 M12 6V12L16 14",
	"plus":"M12 4V20 M4 12H20",
	"load":"M3 7H9L11 9H21L19 20H3Z M3 8V4H10L12 6H18V8",
	"quit":"M10 3H4V21H10 M10 12H22 M17 7L22 12L17 17",
	"globe":"M2 12A10 10 0 1 0 22 12A10 10 0 1 0 2 12 M2 12H22 M12 2Q4 12 12 22Q20 12 12 2",
	"arrow":"M3 12H20 M13 5L20 12L13 19",
	"check":"M3 12L9 18L21 5",
	"compass":"M3 12A9 9 0 1 0 21 12A9 9 0 1 0 3 12 M8 16L11 11L16 8L13 13Z",
	"sound":"M3 10H6L11 5V19L6 14H3Z M15 8Q19 12 15 16 M18 5Q25 12 18 19"
}
static var vectors:={}
static func line_icon(id:String,sz:=20,col:=INK)->Texture2D:
	var key:=id+str(sz)+col.to_html()
	if not vectors.has(key):
		var s:='<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#%s" stroke-width="1.9" stroke-linejoin="round" stroke-linecap="round"/></svg>'%[PATHS.get(id,PATHS.compass),col.to_html(false)]
		var im:=Image.new(); im.load_svg_from_string(s,sz/24.0)
		vectors[key]=ImageTexture.create_from_image(im)
	return vectors[key]
static func icon(id:String,sz:=20,col:=INK)->TextureRect:
	var t:=TextureRect.new(); t.texture=line_icon(id,sz,col); t.stretch_mode=TextureRect.STRETCH_KEEP_CENTERED
	t.mouse_filter=Control.MOUSE_FILTER_IGNORE; return t
static func box(bg:Color,bd:=LINE,m:=7,w:=1,r:=3)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=bg; s.border_color=bd; s.set_border_width_all(w); s.set_content_margin_all(m)
	s.set_corner_radius_all(r); s.anti_aliasing=r>1
	return s
static func surface(bg:=PANEL,margin:=10,col:=LINE)->PanelContainer:
	var p:=PanelContainer.new(); p.add_theme_stylebox_override("panel",box(bg,col,margin))
	return p
static func spacer()->Control:
	var c:=Control.new(); c.size_flags_horizontal=Control.SIZE_EXPAND_FILL; c.mouse_filter=Control.MOUSE_FILTER_IGNORE; return c
static func heavy(t:String,sz:=18,col:=INK,space:=0)->Label:
	var l:=label(t,sz,col); var f:=FontVariation.new(); f.base_font=load("res://assets/fonts/NotoSansSC.ttf")
	f.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):860}
	f.spacing_glyph=space; l.add_theme_font_override("font",f); return l
static func highlight(b:Button)->void:
	for state in ["normal","hover","pressed","focus"]:
		var col:Color={"normal":AMBER,"hover":Color("ffc783"),"pressed":Color("da8342"),"focus":AMBER}[state]
		b.add_theme_stylebox_override(state,box(col,col,6,0))
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("172327"))
const GL:={"hand":"081c1e3e7e7e3c18","bag":"3c247effe7ff7e00","heart":"66ffffff7e3c1800","head":"3c7eff99ff7e3c24","hammer":"7c7c7c1010101000","brick":"fe92fe00ef29ef00","map":"e7a5a5a5a5a5e700","people":"6c6c00ee ee ee4400","gear":"5a7ee7c3e77e5a00","hunger":"5454547c10101000","fed":"0024007e7e3c0000","thirst":"10383c7e7e7e3c00","tired":"1e06 0c1ef0306 0f0","exhausted":"183c3c18 7e3c2466","bleeding":"1018387c7c7c3800","pain":"1038fe7c7c fe3810","sick":"3c42a581bd a5423c","cold":"925438fe38549200","hot":"9254387c385492 00","wet":"4042 1012 4802 4810","panic":"1818181818001818","stress":"fe820c7010000000","bored":"3c428181996642 3c","sad":"3c42a5819966423c","hurt":"183c7e7e3c 181800","dirty":"0044103811440810","infect":"99423c3c3c3c4299","eye":"003c42995a3c0000","book":"7e4242427e427e00","clock":"3c428a8b8142 3c00","save":"fe8282fec6c6fe00","play":"406070787060 4000","ff":"9 0d8fcfed8900000","ff2":"a4f6ffff f6a40000","pause":"6666666666660000","craft":"0c1e3c7cf8706000"}
static func init_theme()->Theme:
	if theme: return theme
	theme=Theme.new(); var f:=FontVariation.new(); f.base_font=load("res://assets/fonts/NotoSansSC.ttf"); f.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):560}; theme.default_font=f; theme.default_font_size=14
	theme.set_stylebox("panel","PanelContainer",box(PANEL,LINE,8))
	theme.set_stylebox("panel","Panel",box(PANEL,LINE))
	theme.set_stylebox("panel","PopupMenu",box(Color("101a1efe"),Color("546564"),6))
	theme.set_stylebox("panel","TooltipPanel",box(Color("101b1efc"),LINE,8))
	for t in ["Button","OptionButton","CheckBox","MenuButton"]:
		theme.set_stylebox("normal",t,box(Color("243337"),Color("435453"),5))
		theme.set_stylebox("hover",t,box(Color("3d4038"),WARN,5))
		theme.set_stylebox("pressed",t,box(Color("594435"),AMBER,5))
		theme.set_stylebox("disabled",t,box(Color("182327bf"),Color("293536"),5))
		theme.set_stylebox("focus",t,StyleBoxEmpty.new())
		for k in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]: theme.set_color(k,t,INK)
		theme.set_color("font_disabled_color",t,Color("80908e"))
		theme.set_font_size("font_size",t,14)
	for k in ["normal","hover","pressed"]: theme.set_stylebox(k,"CheckBox",StyleBoxEmpty.new())
	theme.set_stylebox("normal","LineEdit",box(WELL,LINE,5))
	theme.set_stylebox("focus","LineEdit",box(WELL,WARN,5))
	theme.set_color("font_color","LineEdit",INK); theme.set_color("font_placeholder_color","LineEdit",DIM)
	theme.set_color("font_color","Label",INK)
	theme.set_stylebox("separator","HSeparator",box(LINE,LINE,0,0,0))
	theme.set_constant("separation","HSeparator",1)
	theme.set_color("font_color","PopupMenu",INK); theme.set_color("font_hover_color","PopupMenu",WARN)
	theme.set_font_size("font_size","PopupMenu",14)
	theme.set_color("font_disabled_color","PopupMenu",Color("818b89")); theme.set_color("font_separator_color","PopupMenu",GOOD)
	theme.set_stylebox("hover","PopupMenu",box(Color("2f3e40"),LINE,3,0))
	theme.set_constant("v_separation","PopupMenu",7); theme.set_color("default_color","RichTextLabel",INK)
	theme.set_stylebox("background","ProgressBar",box(WELL,LINE,0,0,2))
	theme.set_stylebox("fill","ProgressBar",box(AMBER,LINE,0,0,2)); theme.set_font_size("font_size","ProgressBar",11)
	for t in ["VScrollBar","HScrollBar"]:
		theme.set_stylebox("scroll",t,box(WELL,LINE,4,0)); theme.set_stylebox("grabber",t,box(Color("506462"),LINE,4,0))
		theme.set_stylebox("grabber_highlight",t,box(Color("88a5a3"),LINE,4,0)); theme.set_stylebox("grabber_pressed",t,box(AMBER,LINE,4,0))
	theme.set_stylebox("tab_selected","TabBar",box(Color("394748"),AMBER,6))
	theme.set_stylebox("tab_unselected","TabBar",box(WELL,LINE,6)); theme.set_stylebox("tab_hovered","TabBar",box(LINE,DIM,6))
	theme.set_stylebox("panel","TabContainer",box(WELL,LINE,6))
	return theme
static var gcache:={}
static func glyph(n:String,c:=Color.WHITE)->ImageTexture:
	var k:=n+c.to_html()
	if gcache.has(k): return gcache[k]
	var h:String=str(GL.get(n,GL.gear)).replace(" ","").rpad(16,"0"); var im:=Image.create(10,10,false,Image.FORMAT_RGBA8)
	for y in 8:
		var v:=h.substr(y*2,2).hex_to_int()
		for x in 8: if v&(128>>x): im.set_pixel(x+1,y+1,c if y<5 else c.darkened(.16))
	for y in 10: for x in 10: # one pixel drop shadow
		if im.get_pixel(x,y).a==0 and x>0 and y>0 and im.get_pixel(x-1,y-1).a==1.0: im.set_pixel(x,y,Color(0,0,0,.75))
	gcache[k]=ImageTexture.create_from_image(im); return gcache[k]
## renders every item model once into one sheet
static func forge(root:Node)->void:
	var ids:=DB.items.keys(); var n:=int(ceil(sqrt(ids.size()))); var vp:=SubViewport.new(); vp.size=Vector2i(n*48,n*48); vp.transparent_bg=true; vp.own_world_3d=true; vp.render_target_update_mode=SubViewport.UPDATE_ONCE; root.add_child(vp)
	var cam:=Camera3D.new(); cam.projection=Camera3D.PROJECTION_ORTHOGONAL; cam.size=n; cam.position=Vector3(0,0,20); cam.far=60; vp.add_child(cam); var l:=DirectionalLight3D.new(); l.rotation=Vector3(-.8,-.5,0); l.light_energy=1.5; vp.add_child(l); var we:=WorldEnvironment.new(); we.environment=Environment.new(); we.environment.background_mode=Environment.BG_COLOR; we.environment.background_color=Color(0,0,0,0); we.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; we.environment.ambient_light_color=Color.WHITE; we.environment.ambient_light_energy=.85; vp.add_child(we)
	var mt:=ShaderMaterial.new(); var sh:=Shader.new(); sh.code="shader_type spatial;\nrender_mode specular_disabled,cull_disabled;\ninstance uniform vec4 tint:source_color=vec4(1.,1.,1.,0.);\ninstance uniform float cloth=0.;\nvoid fragment(){ vec3 c=pow(COLOR.rgb,vec3(2.2)); float l=dot(c,vec3(.3,.59,.11)); if(cloth>.5){ float s=mod(floor(COLOR.a*40.+.5),8.); if(s>.5&&s<1.5) discard; if(s>2.5&&s<3.5&&tint.a>0.) c=tint.rgb; } else c=mix(c,tint.rgb*clamp(l*1.4+.35,.35,1.1),tint.a); ALBEDO=c*1.15+.012; }"; mt.shader=sh
	for i in ids.size():
		var d:Dictionary=DB.items[ids[i]]; var m:=MeshInstance3D.new(); m.mesh=Lib.mesh(d.model); m.material_override=mt; var cl:bool=d.cat=="cloth" and str(d.get("slot","")) in ["top","legs","feet"]; var a:=Lib.aabb(d.model)
		if cl:
			var pn="m_"+str(d.mesh).get_slice(",",0)+{"top":"_body","legs":"_legs","feet":"_feet"}[d.slot]
			if not Lib.humans.parts.has(pn): pn=pn.replace("_legs","_pants")
			m.mesh=Lib.human_mesh([pn]); a=AABB(Lib.humans.parts[pn].v[0],Vector3.ZERO)
			for q in Lib.humans.parts[pn].v: a=a.expand(q)
		var s:=.80/maxf(a.size.x,maxf(a.size.y,a.size.z)); var p:=Node3D.new(); p.position=Vector3((i%n)+.5-n*.5,n*.5-(i/n)-.5,0); var B:=Basis.from_euler(Vector3(.5,-.6,0))
		if a.size.z>a.size.x*2.2 and a.size.z>a.size.y*1.5: B=Basis.from_euler(Vector3(.35,1.05,0))*Basis(); B=Basis(Vector3(0,0,1),.6)*Basis(Vector3.UP,PI*.5)
		elif a.size.y>a.size.x*2.6: B=Basis(Vector3(0,0,1),-.7)*Basis(Vector3.UP,-.4)
		if d.has("bow"): B=Basis(Vector3.BACK,-.65)*Basis(Vector3.UP,PI*.5)
		if cl: B=Basis.from_euler(Vector3(.15,.25 if d.slot!="feet" else .7,0))
		m.basis=B.scaled(Vector3.ONE*s); m.position=-(m.basis*a.get_center()); p.add_child(m); vp.add_child(p)
		m.set_instance_shader_parameter("cloth",1.0 if cl else 0.0)
		if d.has("tint"): m.set_instance_shader_parameter("tint",Color(d.tint,.8))
		var t:=AtlasTexture.new(); t.region=Rect2((i%n)*48,(i/n)*48,48,48); icons[ids[i]]=t
	if DisplayServer.get_name()=="headless": vp.queue_free(); return
	await root.get_tree().process_frame; await root.get_tree().process_frame; await RenderingServer.frame_post_draw
	var tx:=ImageTexture.create_from_image(vp.get_texture().get_image())
	for k in icons: icons[k].atlas=tx
	vp.queue_free()
static func label(t:String,sz:=13,c:=INK)->Label: var l:=Label.new(); l.text=t; l.add_theme_font_size_override("font_size",sz); l.add_theme_color_override("font_color",c); return l
static func button(t:String,f:Callable,tip:="")->Button: var b:=Button.new(); b.text=t; b.tooltip_text=tip; b.pressed.connect(f); b.focus_mode=Control.FOCUS_NONE; return b
static func bar(v:float,mx:float,c:Color,w:=120.0,txt:="")->Control:
	var p:=ProgressBar.new(); p.max_value=mx; p.value=v; p.show_percentage=false; p.custom_minimum_size=Vector2(w,12); var s:=StyleBoxFlat.new(); s.bg_color=c; s.set_corner_radius_all(2); p.add_theme_stylebox_override("fill",s); p.tooltip_text=txt; p.size_flags_vertical=Control.SIZE_SHRINK_CENTER; return p
static func hbox(a:Array,sep:=6)->HBoxContainer:
	var h:=HBoxContainer.new(); h.add_theme_constant_override("separation",sep)
	for c in a: h.add_child(c)
	return h
static func vbox(a:Array,sep:=4)->VBoxContainer:
	var h:=VBoxContainer.new(); h.add_theme_constant_override("separation",sep)
	for c in a: h.add_child(c)
	return h
static func scroll(c:Control,s:Vector2)->ScrollContainer: var q:=ScrollContainer.new(); q.custom_minimum_size=s; q.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; c.size_flags_horizontal=Control.SIZE_EXPAND_FILL; q.add_child(c); return q
