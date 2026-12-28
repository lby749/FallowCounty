extends Node
## Asset library: lazily turns the baked archives into meshes, texture arrays and shared materials.
var idx:={}
var raw:PackedByteArray
var base:=0
var meshes:={}
var mats:={}
var humans:={}
var anim_tex:ImageTexture
var noise_img:Image
## OpenGL fallback for machines without Vulkan or D3D12. It allows only 256 objects with per-instance parameters, so there they become cached materials.
var gl:=RenderingServer.get_current_rendering_method()=="gl_compatibility"

func _ready()->void:
	raw=FileAccess.get_file_as_bytes("res://assets/models/props.bin"); var hl:=raw.decode_u32(0)
	idx=JSON.parse_string(raw.slice(4,4+hl).get_string_from_utf8()); base=4+hl
	_make_key(); _make_archery(); _make_target(); _make_power(); _make_racks(); _make_field_kit()
	for k in ["surf_a","surf_n"]: RenderingServer.global_shader_parameter_set("g_"+k,_array(k)); 
	noise_img=Image.create(256,256,false,Image.FORMAT_RGBA8); var n:=FastNoiseLite.new(); var ch:=[]
	for i in 4:
		n.seed=i*7+1; n.frequency=[.02,.05,.012,.35][i]; n.fractal_octaves=[4,3,5,1][i]; ch.append(n.get_seamless_image(256,256))
	for y in 256: for x in 256: noise_img.set_pixel(x,y,Color(ch[0].get_pixel(x,y).r,ch[1].get_pixel(x,y).r,ch[2].get_pixel(x,y).r,ch[3].get_pixel(x,y).r))
	noise_img.generate_mipmaps(); RenderingServer.global_shader_parameter_set("g_noise",hold(ImageTexture.create_from_image(noise_img)))
	var f:=FileAccess.open_compressed("res://assets/anim/humans.bin",FileAccess.READ,FileAccess.COMPRESSION_ZSTD); humans=f.get_var()
	_bow_poses()
	_push_poses()
	_hop_poses()
	var rows:PackedFloat32Array=humans.rows; var hgt:int=rows.size()/240
	# about 4200 rows fit a single texture: 60 texels wide (20 bones x 3)
	anim_tex=ImageTexture.create_from_image(Image.create_from_data(60,hgt,false,Image.FORMAT_RGBAF,rows.to_byte_array()))

var _held:=[]
func hold(t): _held.append(t); return t

func _array(k:String)->Texture2DArray:
	var f:=FileAccess.open_compressed("res://assets/tex/%s.bin"%k,FileAccess.READ,FileAccess.COMPRESSION_ZSTD); var d:Dictionary=f.get_var(); var L:Array[Image]=[]
	for b in d.d: L.append(Image.create_from_data(512,512,true,d.fmt,b))
	var t:=Texture2DArray.new(); t.create_from_images(L); return hold(t)

func mat(sh:String,key:="")->ShaderMaterial:
	var k:=sh+key
	if not mats.has(k): var m:=ShaderMaterial.new(); m.shader=_shader(sh); mats[k]=m
	return mats[k]
var _sh:={}
func _shader(sh:String)->Shader:
	var s:Shader=load("res://shaders/%s.gdshader"%sh)
	if not gl or not "instance uniform" in s.code: return s
	if not _sh.has(sh): var q:=Shader.new(); q.code=s.code.replace("instance uniform","uniform").replace('#include "','#include "res://shaders/'); _sh[sh]=q
	return _sh[sh]
var _var:={}
## Per-object shader parameter; use these two instead of set/get_instance_shader_parameter.
func par(mi:GeometryInstance3D,k:String,v)->void:
	if not gl: mi.set_instance_shader_parameter(k,v); return
	if v is Color: v=v.srgb_to_linear() # source_color is not converted by the OpenGL renderer
	var d:Dictionary=mi.get_meta("par",{}).duplicate(); d[k]=v; mi.set_meta("par",d)
	if mi.has_meta("own"): mi.material_override.set_shader_parameter(k,v); return
	if not mi.has_meta("base"): mi.set_meta("base",mi.material_override if mi.material_override else mi.mesh.surface_get_material(0))
	var b:ShaderMaterial=mi.get_meta("base"); var ks:=d.keys(); ks.sort(); var key:=str(b.get_instance_id())
	for q in ks: key+="|%s=%s"%[q,d[q]]
	if not _var.has(key):
		var m:ShaderMaterial=b.duplicate(); for q in d: m.set_shader_parameter(q,d[q])
		_var[key]=m
	mi.material_override=_var[key]
func getp(mi:GeometryInstance3D,k:String): return mi.get_meta("par",{}).get(k) if gl else mi.get_instance_shader_parameter(k)

func has(n:String)->bool: return idx.has(n)
func aabb(n:String)->AABB:
	var e:Dictionary=idx[n]; var lo:=Vector3(e.lo[0],e.lo[1],e.lo[2]); return AABB(lo,Vector3(e.hi[0],e.hi[1],e.hi[2])-lo)

## Kenney kits ship candy colours: pull them toward the grounded palette of the rest of the set.
func _grade(c:Color,pre:String)->Color:
	if pre in ["kf_","ks_","kc_","fd_"]:
		var l:=c.get_luminance(); c=c.lerp(Color(l,l,l),.42 if pre!="fd_" else .2); c=Color(c.r*.72,c.g*.68,c.b*.62) if pre!="fd_" else Color(c.r*.85,c.g*.82,c.b*.78)
	if pre in ["zk_","fb_","uc_"]: var l:=c.get_luminance(); c=c.lerp(Color(l,l,l),.32)
	return c

func mesh(n:String)->ArrayMesh:
	if meshes.has(n): return meshes[n]
	if not idx.has(n): push_warning("no prop "+n); n="kf_cardboardBoxClosed"
	var e:Dictionary=idx[n]; var o:int=base+int(e.o); var nv:=int(e.nv); var ni:=int(e.ni); var A:=[]; A.resize(Mesh.ARRAY_MAX)
	A[Mesh.ARRAY_VERTEX]=raw.slice(o,o+nv*12).to_vector3_array(); o+=nv*12
	A[Mesh.ARRAY_NORMAL]=raw.slice(o,o+nv*12).to_vector3_array(); o+=nv*12
	var c:=PackedColorArray(); c.resize(nv); var pre:=n.left(3)
	for i in nv:
		var j:=o+i*4; var q:=_grade(Color(raw[j]/255.0,raw[j+1]/255.0,raw[j+2]/255.0),pre); q.a=raw[j+3]/255.0; c[i]=q
	A[Mesh.ARRAY_COLOR]=c; o+=nv*4; A[Mesh.ARRAY_INDEX]=raw.slice(o,o+ni*4).to_int32_array()
	var m:=ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,A); m.surface_set_material(0,mat("prop")); meshes[n]=m; return m

## Skinned body part as a mesh whose bone data lives in CUSTOM0/1; `parts` are merged into one surface.
func human_mesh(parts:Array)->ArrayMesh:
	var key:="H"+",".join(parts)
	if meshes.has(key): return meshes[key]
	var V:=PackedVector3Array();var N:=PackedVector3Array();var C:=PackedColorArray();var B:=PackedFloat32Array();var Wt:=PackedFloat32Array();var I:=PackedInt32Array()
	for p in parts:
		var d:Dictionary=humans.parts[p]; var b:=V.size(); V.append_array(d.v); N.append_array(d.n); B.append_array(d.b); Wt.append_array(d.w)
		var part:=0.0 if p.ends_with("body") or p.ends_with("backpack") else (1.0 if p.ends_with("legs") or p.ends_with("pants") else (2.0 if p.ends_with("feet") else 3.0))
		for c in d.c: C.append(Color(c.r,c.g,c.b,(roundf(c.a*8.0)+part*8.0)/40.0))
		for i in d.i: I.append(b+i)
	var A:=[]; A.resize(Mesh.ARRAY_MAX); A[Mesh.ARRAY_VERTEX]=V; A[Mesh.ARRAY_NORMAL]=N; A[Mesh.ARRAY_COLOR]=C; A[Mesh.ARRAY_CUSTOM0]=B; A[Mesh.ARRAY_CUSTOM1]=Wt; A[Mesh.ARRAY_INDEX]=I
	var m:=ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,A,[],{},(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)|(Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	m.custom_aabb=AABB(Vector3(-1.4,-.4,-1.4),Vector3(2.8,2.8,2.8)); meshes[key]=m; return m

func clip(n:String)->Array: return humans.clips[n]
func row(n:String,t:float)->float:
	var c:Array=humans.clips[n]; var f:=int(t*60.0); return float(c[0]+(posmod(f,c[1]) if c[2] else clampi(f,0,c[1]-1)))
func bone(r:float,b:int)->Transform3D:
	var o:=(int(r)*20+b)*12; var a:PackedFloat32Array=humans.rows
	return Transform3D(Vector3(a[o],a[o+4],a[o+8]),Vector3(a[o+1],a[o+5],a[o+9]),Vector3(a[o+2],a[o+6],a[o+10]),Vector3(a[o+3],a[o+7],a[o+11]))

## Original small brass ignition key with an oxide-red fob. The item atlas and
## dropped world object share the same 3D mesh and bounding box.
func _make_key()->void:
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal:=Color("d9b46b"); var tag:=Color("9f4226")
	for part in [[Vector3(-.41,.12,0),Vector3(.35,.23,.11),tag],[Vector3(-.25,.12,0),Vector3(.25,.31,.1),tag],[Vector3(-.36,.16,.064),Vector3(.09,.06,.01),Color("392e24")],[Vector3(.15,.14,0),Vector3(.62,.093,.055),metal],[Vector3(.27,.07,0),Vector3(.06,.085,.052),metal],[Vector3(.40,.05,0),Vector3(.08,.114,.056),metal]]:
		var shape:=BoxMesh.new(); shape.size=part[1]
		var data:=shape.get_mesh_arrays()
		for v in data[Mesh.ARRAY_INDEX]:
			st.set_color(part[2]); st.set_normal(data[Mesh.ARRAY_NORMAL][v]); st.add_vertex(data[Mesh.ARRAY_VERTEX][v]+part[0])
	var result:=st.commit()
	result.surface_set_material(0,mat("prop"))
	var bounds:=result.get_aabb(); var lo:=bounds.position; var hi:=bounds.end
	meshes["fc_key"]=result
	idx["fc_key"]={"lo":[lo.x,lo.y,lo.z],"hi":[hi.x,hi.y,hi.z]}

func _rod(st:SurfaceTool,a:Vector3,b:Vector3,r:float,c:Color)->void:
	var axis:=(b-a).normalized()
	var side:=axis.cross(Vector3.RIGHT).normalized()
	var B:=Basis(side,axis,side.cross(axis))
	var shape:=BoxMesh.new()
	shape.size=Vector3(r,(b-a).length()+r*.31,r)
	var data:=shape.get_mesh_arrays()
	for index in data[Mesh.ARRAY_INDEX]:
		st.set_color(c); st.set_normal(B*data[Mesh.ARRAY_NORMAL][index])
		st.add_vertex(B*data[Mesh.ARRAY_VERTEX][index]+(a+b)*.5)
func _make_archery()->void:
	var choices:=["fc_bow","fc_longbow","fc_arrow","fc_broad","fc_club","fc_string","fc_grip"]
	for i in range(1,13): choices.append("fc_bow/"+str(i)); choices.append("fc_longbow/"+str(i))
	for key in choices:
		var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wood:=Color("bc8847"); var binding:=Color("ffe3a2"); var dark:=Color("593322")
		if key.begins_with("fc_bow") or key.begins_with("fc_longbow"):
			var hunting:bool=key.begins_with("fc_longbow")
			var draw:=float(key.get_slice("/",1))/12. if "/" in key else .0
			for side in [-1.,1.]:
				var prev:=Vector3.ZERO
				for point in [[.16,.00,.048],[.33,-.044,.037],[.49,-.138,.029],[.61,-.23,.023],[.68,-.21 if hunting else -.27,.018]]:
					var end:=Vector3(0,point[0]*side*(1.-draw*.045),point[1]*(1.+draw*.18))
					_rod(st,prev,end,point[2],wood.darkened(.29) if hunting else wood)
					if hunting: _rod(st,prev+Vector3(0,0,.023),end+Vector3(0,0,.014),point[2]*.54,binding)
					prev=end
				_rod(st,prev,Vector3(0,0,lerpf(-.21 if hunting else -.27,-.40 if hunting else -.51,draw)),.011,Color("decda1"))
				_rod(st,prev,prev+Vector3(0,-.045*side,.006),.028,dark)
				_rod(st,Vector3(0,.117*side,.00),Vector3(0,.151*side,.00),.056,binding)
			_rod(st,Vector3(0,-.118,0),Vector3(0,.118,0),.054,dark)
		elif key=="fc_string":
			for i in 26:
				for q in 3:
					var a:=TAU*i/26.; var b:=TAU*(i+1)/26.; var z:=.064*q
					_rod(st,Vector3(.31*cos(a),.39*sin(a),z),Vector3(.31*cos(b),.39*sin(b),z),.052,binding.darkened(.1*q))
			_rod(st,Vector3(.21,-.16,0),Vector3(.4,-.5,0),.049,binding)
			_rod(st,Vector3(-.13,.38,.093),Vector3(.13,.38,.093),.18,Color("a24f38"))
		elif key=="fc_grip":
			_rod(st,Vector3(0,-.46,0),Vector3(0,.46,0),.21,dark)
			for q in 8:
				_rod(st,Vector3(0,-.32+q*.08,0),Vector3(0,-.26+q*.08,0),.25,binding.darkened(.16 if q%2 else .02))
		elif key=="fc_club":
			_rod(st,Vector3(0,0,-.14),Vector3(0,0,.67),.071,dark)
			_rod(st,Vector3(0,0,.35),Vector3(0,0,.69),.116,wood)
			for q in 6: _rod(st,Vector3(0,0,-.12+.043*q),Vector3(0,0,-.084+.043*q),.081,binding)
		else:
			_rod(st,Vector3(0,0,-.36),Vector3(0,0,.36),.022,wood)
			for sign_ in [-1.,1.]:
				_rod(st,Vector3(0,sign_*.032,-.342),Vector3(0,0,-.18),.029,Color("ce4d32") if key=="fc_broad" else binding)
				_rod(st,Vector3(0,sign_*.041,.265),Vector3(0,0,.39),.03,Color("92b4b7") if key=="fc_broad" else wood.lightened(.2))
		var result:=st.commit(); result.surface_set_material(0,mat("prop"))
		var bounds:=result.get_aabb(); var lo:=bounds.position; var hi:=bounds.end
		meshes[key]=result
		idx[key]={"lo":[lo.x,lo.y,lo.z],"hi":[hi.x,hi.y,hi.z]}

func _make_target()->void:
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		_rod(st,Vector3(.39*side,.055,.21),Vector3(.105*side,1.23,.0),.083,Color("936944"))
		_rod(st,Vector3(.29*side,.055,-.31),Vector3(.105*side,1.23,.0),.07,Color("705031"))
	_rod(st,Vector3(-.3,.53,.12),Vector3(.3,.53,.12),.054,Color("66462f"))
	# Reversible painted straw face with a raised rim and hand-bound stand.
	for ring in 6:
		var shape:=CylinderMesh.new()
		shape.radial_segments=22; shape.rings=1
		shape.height=.15+.013*ring
		shape.top_radius=[.50,.458,.367,.267,.154,.073][ring]; shape.bottom_radius=shape.top_radius
		var color:Color=[Color("82613a"),Color("d4ac70"),Color("fff0cf"),Color("284044"),Color("e4c087"),Color("ca452a")][ring]
		var data:=shape.get_mesh_arrays()
		var rot:=Basis(Vector3.RIGHT,PI*.5)
		for v in data[Mesh.ARRAY_INDEX]:
			st.set_color(color); st.set_normal(rot*data[Mesh.ARRAY_NORMAL][v]); st.add_vertex(rot*data[Mesh.ARRAY_VERTEX][v]+Vector3(0,1.17,0))
	var result:=st.commit(); result.surface_set_material(0,mat("prop"))
	var bounds:=result.get_aabb(); var lo:=bounds.position; var hi:=bounds.end
	meshes.fc_target=result
	idx.fc_target={"lo":[lo.x,lo.y,lo.z],"hi":[hi.x,hi.y,hi.z]}

## Generate a short upper-body draw from the character's own arm lengths.
## Each bow pose is an indexed animation row, so it also works on guests.
func _bow_poses()->void:
	var data:PackedFloat32Array=humans.rows
	var first:=data.size()/240
	var source:=int(humans.clips.pistol_idle[0])
	var joints:Array=humans.joints
	var base:=[]
	for b in 20: base.append(bone(source,b))
	for frame in 73:
		var weight:=frame/60. if frame<=60 else pow(1.-(frame-60)/11.,2.)
		var poses:=base.duplicate()
		for top in [7,11]:
			var bow:bool=top==7
			var shoulder:Vector3=base[top]*joints[top]
			var wrist:=Vector3(.022,1.39,.464) if bow else Vector3(-.058,1.40+.048*weight,.249-.223*weight)
			if frame==72: wrist=Vector3(-.035,1.385,.442) if bow else Vector3(-.126,1.369,.205)
			var upper:Vector3=joints[top+1]-joints[top]
			var lower:Vector3=joints[top+2]-joints[top+1]
			var axis:=(wrist-shoulder).normalized()
			var span:=clampf(wrist.distance_to(shoulder),absf(upper.length()-lower.length())+.001,lower.length()+upper.length()-.001)
			wrist=shoulder+axis*span
			var along:=(upper.length_squared()-lower.length_squared()+span*span)/(2.*span)
			var height:=sqrt(maxf(0.,upper.length_squared()-along*along))
			var pole:=Vector3(.72,-.88,.05) if bow else Vector3(-.95,-.26+weight*.57,-.72)
			var elbow:=shoulder+axis*along+pole.slide(axis).normalized()*height
			var A:=Basis(Quaternion(upper.normalized(),(elbow-shoulder).normalized()))
			var B:=Basis(Quaternion(lower.normalized(),(wrist-elbow).normalized()))
			var C:=Basis(Quaternion(Vector3.RIGHT if bow else Vector3.LEFT,Vector3(0.,0.,1.) if bow else Vector3(.78,-.1,.62).normalized()))
			poses[top]=Transform3D(A,shoulder-A*joints[top])
			poses[top+1]=Transform3D(B,elbow-B*joints[top+1])
			poses[top+2]=Transform3D(C,wrist-C*joints[top+2])
		for t in poses:
			var b:Basis=t.basis; var o:Vector3=t.origin
			data.append_array([b.x.x,b.y.x,b.z.x,o.x,b.x.y,b.y.y,b.z.y,o.y,b.x.z,b.y.z,b.z.z,o.z])
	humans.rows=data; humans.clips.bow_draw=[first,61,true]; humans.clips.bow_release=[first+60,12,false]; humans.clips.shoulder=[first+72,1,true]

func _slab(st:SurfaceTool,at:Vector3,sz:Vector3,color:Color,pitch:=0.)->void:
	var box:=BoxMesh.new(); box.size=sz
	var data:=box.get_mesh_arrays()
	var orientation:=Basis(Vector3.RIGHT,pitch)
	for v in data[Mesh.ARRAY_INDEX]:
		st.set_color(color); st.set_normal(orientation*data[Mesh.ARRAY_NORMAL][v]); st.add_vertex(orientation*data[Mesh.ARRAY_VERTEX][v]+at)
func _make_power()->void:
	for id in ["fc_array","fc_bank"]:
		var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steel:=Color("91a1aa"); var coal:=Color("25363c")
		if id=="fc_array":
			for x in [-.68,.68]:
				_slab(st,Vector3(x,.06,0),Vector3(.18,.12,.8),coal)
				_slab(st,Vector3(x,.4,0),Vector3(.095,.75,.095),steel)
			var center:=Vector3(0,.76,0)
			_slab(st,center,Vector3(1.95,.064,.94),steel,.4)
			for col in 10:
				for row in 5:
					var at:=center+Basis(Vector3.RIGHT,.4)*Vector3((col-4.5)*.19,.04,(row-2)*.18)
					_slab(st,at,Vector3(.177,.018,.166),Color("234570") if (col+row)%2 else Color("315883"),.4)
		else:
			_slab(st,Vector3(0,.47,0),Vector3(.83,.92,.54),Color("425963"))
			for h in [.18,.41,.64]:
				_slab(st,Vector3(0,h,.276),Vector3(.74,.195,.04),coal)
				for x in [-.25,.25]: _slab(st,Vector3(x,h,.31),Vector3(.13,.049,.035),steel)
			_slab(st,Vector3(0,.84,.28),Vector3(.5,.10,.035),Color("101d23"))
			for i in 4: _slab(st,Vector3(-.14+i*.09,.84,.305),Vector3(.05,.06,.014),Color("90d9a1"))
			for x in [-.26,.26]: _slab(st,Vector3(x,.96,0),Vector3(.13,.07,.12),Color("d05732") if x>0 else coal)
		var m:=st.commit(); m.surface_set_material(0,mat("prop"))
		var bounds:=m.get_aabb(); var lo:=bounds.position; var hi:=bounds.end
		meshes[id]=m; idx[id]={"lo":[lo.x,lo.y,lo.z],"hi":[hi.x,hi.y,hi.z]}
func _make_racks()->void:
	for key in ["fc_rack","fc_double","fc_books"]:
		var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var w:=1.92 if key=="fc_double" else .96
		var metal:=Color("855839") if key=="fc_books" else Color("72818a")
		for sign_ in [-1.,1.]:
			for side in [-1.,1.]: _slab(st,Vector3((w*.5-.026)*side,.99,.29*sign_),Vector3(.052,1.98,.052),metal.darkened(.22))
		for i in 5:
			_slab(st,Vector3(0,.10+i*.45,0),Vector3(w,.058,.63),metal)
			for sign_ in [-1.,1.]: _slab(st,Vector3(0,.10+i*.45,.318*sign_),Vector3(w,.024,.012),Color("c59755"))
		var m:=st.commit(); m.surface_set_material(0,mat("prop"))
		var a:=m.get_aabb()
		meshes[key]=m; idx[key]={"lo":[a.position.x,a.position.y,a.position.z],"hi":[a.end.x,a.end.y,a.end.z]}

func _round(st:SurfaceTool,at:Vector3,sz:Vector3,color:Color)->void:
	var sphere:=SphereMesh.new(); sphere.radial_segments=14; sphere.rings=8; sphere.radius=.5; sphere.height=1.
	var data:=sphere.get_mesh_arrays()
	for idx in data[Mesh.ARRAY_INDEX]:
		st.set_color(color); st.set_normal((data[Mesh.ARRAY_NORMAL][idx]/sz).normalized()); st.add_vertex(at+data[Mesh.ARRAY_VERTEX][idx]*sz)
func _make_field_kit()->void:
	var rubber:=Color("222829"); var steel:=Color("576269"); var trim:=Color("b5ada0")
	for id in ["fc_rifle","fc_cabin","fc_pack","fc_collar","fc_hand","fc_support"]:
		var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if id=="fc_rifle": _hunting_mesh(st)
		elif id=="fc_cabin":
			_slab(st,Vector3(0,-.485,-.77),Vector3(2.4,.35,.32),rubber)
			_slab(st,Vector3(0,-.33,-.8),Vector3(2.4,.026,.31),steel)
			for side in [-1,1]:
				_slab(st,Vector3(.88*side,-.04,-.81),Vector3(.055,.92,.09),rubber)
			for x in [-.12,.12]:
				for j in 24:
					var angle:=TAU*j/24.
					_slab(st,Vector3(x+.077*sin(angle),-.331+.077*cos(angle),-.587),Vector3(.012,.012,.013),trim)
			for j in 8: _slab(st,Vector3(.42,-.344+.009*j,-.588),Vector3(.164,.004,.012),steel)
		elif id=="fc_pack":
			for x in [-.127,.127]:
				_rod(st,Vector3(x,1.155,-.141),Vector3(x,1.44,-.033),.034,Color("655546"))
				_rod(st,Vector3(x,1.44,-.033),Vector3(x,1.41,.128),.034,Color("655546"))
				_rod(st,Vector3(x,1.41,.128),Vector3(x,1.19,.142),.029,Color("655546"))
				_slab(st,Vector3(x,1.34,.15),Vector3(.045,.029,.019),steel)
			_slab(st,Vector3(0,1.26,-.255),Vector3(.217,.134,.064),Color("474e58"))
			_slab(st,Vector3(0,1.31,-.29),Vector3(.22,.012,.01),trim)
			_slab(st,Vector3(.069,1.29,-.30),Vector3(.015,.042,.007),trim)
		elif id=="fc_collar":
			for j in 22:
				var a:=j*TAU/22.
				_slab(st,Vector3(.092*sin(a),1.448,.04+.086*cos(a)),Vector3(.033,.044,.025),Color("4d504e"))
		else:
			_glove(st,id=="fc_support")
		var result:=st.commit(); result.surface_set_material(0,mat("prop")); meshes[id]=result
		var a:=result.get_aabb()
		idx[id]={"lo":[a.position.x,a.position.y,a.position.z],"hi":[a.end.x,a.end.y,a.end.z]}

# Connected polygon strips. Each section specifies position, half-height,
# half-width and centre offset. Flat faces form seams and knuckle creases.
func _loft(st:SurfaceTool,sections:Array,color:Color,axes:=Basis.IDENTITY,origin:=Vector3.ZERO,rounds:=0)->void:
	var ring:=[]
	for point in sections:
		var rim:=[]
		var profile:=[Vector2(.7,1),Vector2(-.7,1),Vector2(-1,.67),Vector2(-1,-.67),Vector2(-.7,-1),Vector2(.7,-1),Vector2(1,-.67),Vector2(1,.67)]
		if rounds>0:
			profile.clear()
			for j in rounds: profile.append(Vector2.from_angle(j*TAU/rounds))
		for p in profile:
			rim.append(origin+axes*Vector3(point[0],point[1]+p.x*point[2],point[4]+p.y*point[3]))
		if not ring.is_empty():
			for j in rim.size():
				var k:=(j+1)%rim.size()
				var a:Vector3=ring[j]; var b:Vector3=ring[k]; var c:Vector3=rim[k]; var d:Vector3=rim[j]
				var normal:Vector3=(b-a).cross(d-a).normalized()
				var tint:=color.darkened(.045 if j%3==0 else 0.)
				for v in [a,d,c,a,c,b]: st.set_normal(normal); st.set_color(tint); st.add_vertex(v)
		else:
			for j in range(1,rim.size()-1):
				for v in [rim[0],rim[j],rim[j+1]]: st.set_normal(-axes.x); st.set_color(color); st.add_vertex(v)
		ring=rim
	for j in range(1,ring.size()-1):
		for v in [ring[0],ring[j+1],ring[j]]: st.set_normal(axes.x); st.set_color(color); st.add_vertex(v)
func _glove(st:SurfaceTool,support:bool)->void:
	var leather:=Color("493f35"); var edge:=Color("241f1b"); var seam:=Color("937b57")
	var s:float=-1. if support else 1.
	var frame:=Basis(Vector3.FORWARD,Vector3.UP,Vector3.RIGHT)
	var cuff:=[[-.87,-.32,.094,.094,.32*s],[-.52,-.176,.086,.086,.21*s],[-.29,-.105,.066,.065,.125*s],[-.18,-.072,.061,.061,.09*s],[-.159,-.071,.065,.06,.084*s],[-.105,-.051,.05,.052,.064*s],[-.083,-.045,.045,.044,.054*s]]
	_loft(st,cuff,Color("384436"))
	_loft(st,[[-.126,-.061,.057,.055,.073*s],[-.104,-.052,.056,.054,.066*s],[-.081,-.044,.049,.049,.052*s]],edge)
	_loft(st,[[-.112,-.054,.056,.056,.069*s],[-.106,-.053,.057,.056,.067*s]],Color("7a8066"))
	_loft(st,[[-.095,-.05,.041,.042,.06*s],[-.06,-.033,.044,.041,.045*s],[-.031,-.023,.046,.036,.039*s],[.015,-.015,.046,.029,.04*s],[.055,-.008,.036,.022,.038*s]],leather)
	_loft(st,[[-.072,-.032,.03,.006,.081*s],[-.012,-.016,.035,.007,.072*s],[.022,-.012,.024,.006,.064*s]],edge)
	for j in 4:
		var along:=.044-j*.024
		var size_:=1.-.055*j
		var pos:=Vector3(along,-.012,0)
		var basis_:=Basis(Vector3.RIGHT,Vector3.UP,Vector3.BACK)
		if support:
			basis_=Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT)
		else:
			pos=Vector3(0,.019-j*.022,0)
			basis_=Basis(Vector3.FORWARD,Vector3.RIGHT,Vector3.DOWN)
		var reach:=.045*size_
		var finger:=[[-.051,-.012,.016,.011,0.],[-.031,-.029,.014,.011,0.],[.009,-.031,.013,.011,0.],[.029,-.025,.012,.0105,0.],[.043,-.009,.011,.01,0.],[.045,reach*.54,.010,.009,0.],[.039,reach,.006,.007,0.]]
		if not support:
			for pt in finger: pt[1]+=.055
		_loft(st,finger,Color("5b4d3e") if j%2==0 else leather,basis_,pos)
		_loft(st,[[.022,-.026+(.055 if not support else .0),.013,.011,0.],[.026,-.025+(.055 if not support else .0),.013,.011,0.]],edge,basis_,pos)
		_slab(st,Vector3(-.03+j*.012,-.005+j*.002,.078*s),Vector3(.006,.0025,.003),seam)
	_loft(st,[[-.055,-.018,.021,.018,.041*s],[-.024,.012,.02,.018,.046*s],[.012,.03,.017,.015,.039*s],[.04,.042,.014,.015,.034*s],[.056,.045,.009,.012,.027*s]],Color("60503e"))
func _hunting_mesh(st:SurfaceTool)->void:
	var walnut:=Color("744428"); var blued:=Color("303841"); var matte:=Color("21262c"); var edge:=Color("676e73")
	_loft(st,[[-.532,-.035,.069,.028,0],[-.514,-.034,.071,.032,0]],matte)
	_loft(st,[[-.514,-.034,.071,.032,0],[-.348,-.013,.061,.033,0],[-.246,-.022,.043,.025,0],[-.19,-.039,.034,.022,0],[-.145,-.019,.034,.024,0],[-.081,.003,.041,.031,0],[.078,.004,.036,.031,0],[.191,.007,.029,.028,0],[.253,.013,.021,.021,0],[.269,.015,.016,.014,0]],walnut)
	for side in [-1.,1.]:
		for j in 5:
			var y:=.008-j*.006
			_loft(st,[[-.49,y,.001,.001,.032*side],[-.32,y+.012,.0012,.001,.032*side],[-.25,y,.0006,.001,.025*side]],Color("915536"))
		for j in 16:
			_slab(st,Vector3(.084+j*.006,-.001,.029*side),Vector3(.002,.024,.002),Color("59341f"),.12)
	_loft(st,[[-.116,.041,.028,.025,0],[-.081,.041,.033,.029,0],[.089,.041,.031,.029,0],[.15,.043,.019,.019,0],[.56,.043,.012,.012,0]],blued,Basis.IDENTITY,Vector3.ZERO,24)
	_loft(st,[[-.072,-.028,.016,.021,0],[.031,-.03,.024,.021,0],[.053,-.014,.011,.016,0]],matte)
	_loft(st,[[-.029,.04,.014,.005,-.028],[.056,.04,.014,.005,-.028]],edge)
	for x in [-.064,.058]:
		_slab(st,Vector3(x,.083,0),Vector3(.024,.035,.032),blued)
		_loft(st,[[x-.012,.111,.026,.026,0],[x+.012,.111,.026,.026,0]],edge,Basis.IDENTITY,Vector3.ZERO,24)
	_loft(st,[[-.168,.111,.033,.033,0],[-.116,.111,.033,.033,0],[-.087,.111,.019,.019,0],[.073,.111,.019,.019,0],[.127,.111,.033,.033,0],[.183,.111,.033,.033,0]],matte,Basis.IDENTITY,Vector3.ZERO,40)
	for j in 10:
		var x:=.14+.003*j if j<5 else -.17+.003*(j-5)
		_loft(st,[[x,.111,.034,.034,0],[x+.0016,.111,.034,.034,0]],blued.lightened(.08),Basis.IDENTITY,Vector3.ZERO,32)
	for j in 4:
		var x:=-.171-j*.001
		var r:float=[.031,.028,.026,.023][j]
		_loft(st,[[x,.111,r,r,0],[x+.001,.111,r,r,0]],[Color("101419"),edge,Color("162231"),Color("194658")][j],Basis.IDENTITY,Vector3.ZERO,40)
	_round(st,Vector3(-.175,.117,.005),Vector3(.003,.022,.032),Color("407788"))
	_round(st,Vector3(-.177,.122,.012),Vector3(.002,.005,.011),Color("a4dacc"))
	for j in 5:
		_slab(st,Vector3(0,.132+j*.004,0),Vector3(.031,.004,.034),blued if j%2 else matte)
	_round(st,Vector3(-.055,.032,-.054),Vector3(.026,.023,.031),edge)

# Keep the neutral spine, pose both palms forward at chest height.
func _push_poses()->void:
	var data:PackedFloat32Array=humans.rows
	var first:=data.size()/240
	var joints:Array=humans.joints
	var base:=[]
	for b in 20: base.append(bone(humans.clips.stand[0],b))
	for frame in 28:
		var phase:=frame/27.
		var extend:=smoothstep(.12,.39,phase)*(1.-smoothstep(.53,.90,phase))
		var poses:=base.duplicate()
		for top in [7,11]:
			var side:=1. if top==7 else -1.
			var shoulder:Vector3=base[top]*joints[top]
			var wrist:=shoulder+Vector3(side*.035,-.17+.073*extend,.19+.30*extend)
			var upper:Vector3=joints[top+1]-joints[top]
			var lower:Vector3=joints[top+2]-joints[top+1]
			var axis:=(wrist-shoulder).normalized()
			var span:=clampf(wrist.distance_to(shoulder),absf(upper.length()-lower.length())+.001,lower.length()+upper.length()-.001)
			wrist=shoulder+axis*span
			var along:=(upper.length_squared()-lower.length_squared()+span*span)/(2.*span)
			var height:=sqrt(maxf(0.,upper.length_squared()-along*along))
			var pole:=Vector3(side*.66,-.96,-.18)
			var elbow:=shoulder+axis*along+pole.slide(axis).normalized()*height
			var A:=Basis(Quaternion(upper.normalized(),(elbow-shoulder).normalized()))
			var B:=Basis(Quaternion(lower.normalized(),(wrist-elbow).normalized()))
			var C:=Basis(Quaternion(Vector3.RIGHT*side,Vector3(side*.06,.93,.37).normalized()))
			poses[top]=Transform3D(A,shoulder-A*joints[top])
			poses[top+1]=Transform3D(B,elbow-B*joints[top+1])
			poses[top+2]=Transform3D(C,wrist-C*joints[top+2])
		for t in poses:
			var b:Basis=t.basis; var o:Vector3=t.origin
			data.append_array([b.x.x,b.y.x,b.z.x,o.x,b.x.y,b.y.y,b.z.y,o.y,b.x.z,b.y.z,b.z.z,o.z])
	humans.rows=data; humans.clips.push=[first,28,false]

# A short knee tuck with a counter-swing at the shoulders.
func _hop_poses()->void:
	var data:PackedFloat32Array=humans.rows
	var first:=data.size()/240
	var joints:Array=humans.joints
	for frame in 33:
		var phase:=frame/32.
		var tuck:=sin(PI*phase)
		var pose:=[]
		for b in 20: pose.append(bone(humans.clips.stand[0],b))
		for chain in [14,17,7,11]:
			var leg:bool=chain>=14
			var weight:=tuck*(1. if chain in [14,11] else .72)
			for part in 2:
				var joint:int=chain+part
				var pivot:Vector3=pose[joint]*joints[joint]
				var angle:=(-.75 if part==0 else 1.18) if leg else (.24 if part==0 else -.72)
				var basis:=Basis(Vector3.RIGHT,angle*weight)
				var rot:=Transform3D(basis,pivot-basis*pivot)
				for child in range(joint,chain+3): pose[child]=rot*pose[child]
		for t in pose:
			var b:Basis=t.basis; var o:Vector3=t.origin
			data.append_array([b.x.x,b.y.x,b.z.x,o.x,b.x.y,b.y.y,b.z.y,o.y,b.x.z,b.y.z,b.z.z,o.z])
	humans.rows=data; humans.clips.hop=[first,33,false]
