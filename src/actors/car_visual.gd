class_name CarVisual extends Node3D
## Body, wheels and lamps of one vehicle model, scaled to its real length.
var wheels:=[]
var body:MeshInstance3D
var beams:=[]
var k:=1.0
var half:=Vector3.ONE
static func defs()->Dictionary:
	if DB.has_meta("veh"): return DB.get_meta("veh")
	var o:={}
	for r in DB.table("vehicles"): var d:Dictionary=DB._row(r,["name","model","len","mass","power","top","tank","trunk","seats"],10); d.id=r[0]; o[r[0]]=d
	DB.set_meta("veh",o); return o
func setup(id:String,colour:int,dirt:float)->CarVisual:
	var d:Dictionary=defs()[id]; var m:String=d.model; var e:Dictionary=Lib.idx[m]; var lo:Array=e.full[0]; var hi:Array=e.full[1]
	var alongx:bool=hi[0]-lo[0]>hi[2]-lo[2]; k=float(d.len)/((hi[0]-lo[0]) if alongx else (hi[2]-lo[2])); half=Vector3((hi[2]-lo[2]) if alongx else (hi[0]-lo[0]),hi[1]-lo[1],float(d.len)/k)*k*.5
	var r:=Node3D.new(); add_child(r); if alongx: r.rotation.y=PI*.5
	var tint:=Color(1,1,1,0)
	if d.has("colors"): var c:PackedStringArray=str(d.colors).split(","); tint=Color(Color.html(c[colour%c.size()]),.9)
	body=MeshInstance3D.new(); body.mesh=Lib.mesh(m); body.scale=Vector3.ONE*k; r.add_child(body); Lib.par(body,"tint",tint); Lib.par(body,"fx",Vector4(0,dirt,0,0))
	for w in e.wheels: var p:=Node3D.new(); p.position=Vector3(w[1],w[2],w[3])*k; var mi:=MeshInstance3D.new(); mi.mesh=Lib.mesh(w[0]); mi.scale=Vector3.ONE*k; Lib.par(mi,"tint",Color(.09,.09,.095,.85)); p.add_child(mi); r.add_child(p); wheels.append(p)
	_trim(id)
	return self
func roll(a:float,steer:float)->void:
	for i in wheels.size(): var w:Node3D=wheels[i]; w.rotation.y=steer if w.position.z>0 else 0.0; w.get_child(0).rotation.x=a
func lights(on:bool,brake:bool)->void:
	var f:Vector4=Vector4(1.0 if on else (.45 if brake else 0.0),Lib.getp(body,"fx").y,0,0); Lib.par(body,"fx",f)
	if on and beams.is_empty():
		for s in [-1.0,1.0]:
			var l:=SpotLight3D.new(); l.position=Vector3(s*half.x*.6,1.5,half.z*1.02); l.rotation=Vector3(-.2,PI,0); l.spot_range=32; l.spot_angle=32; l.spot_attenuation=.5; l.light_energy=26.0; l.light_color=Color(1,.9,.7); l.light_specular=0; l.shadow_enabled=s>0; add_child(l); beams.append(l)
	for l in beams: l.visible=on

# Shared trim for a vehicle family. One extra draw per nearby body.
func _trim(id:String)->void:
	if id=="tractor": return
	var key:="detail_"+id
	if not Lib.meshes.has(key):
		var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dark:=Color("161e22"); var chrome:=Color("95a2a2")
		var x:=half.x; var z:=half.z; var h:=half.y*2.
		var bumper:=clampf(h*.31,.36,.69)
		var lamp:=bumper+.19
		for side in [-1.,1.]:
			Lib._slab(st,Vector3(0,bumper,side*z),Vector3(x*1.78,.091,.105),dark)
			Lib._slab(st,Vector3(0,bumper+.043,side*(z+.05)),Vector3(x*1.64,.024,.024),chrome)
			Lib._slab(st,Vector3(0,bumper-.024,side*(z+.065)),Vector3(.364,.112,.017),Color("e2cf9b"))
			for j in 6:
				Lib._slab(st,Vector3(.05*j-.129,bumper-.022,side*(z+.077)),Vector3(.029,.061 if j%2==0 else .041,.005),dark)
			Lib._slab(st,Vector3(side*x*.945,bumper-.072,0),Vector3(.068,.065,z*.86),dark)
			Lib._slab(st,Vector3(side*x*.955,h*.58,z*.30),Vector3(.19,.034,.064),dark)
			Lib._round(st,Vector3(side*x*1.055,h*.604,z*.31),Vector3(.21,.119,.13),dark)
			Lib._round(st,Vector3(side*x*1.055,h*.604,z*.31-.058),Vector3(.164,.086,.031),chrome)
			for front in [-1.,1.]:
				Lib._slab(st,Vector3(side*x*.655,lamp,front*z*.976),Vector3(x*.399,.176,.143),dark)
				for j in 3:
					var col:=Color("dd8b3a") if j==2 else (Color("f4e5bb") if front>0 else Color("b43f32"))
					Lib._slab(st,Vector3(side*x*(.526+j*.126),lamp,front*(z+.04)),Vector3(.108*x,.123,.024),col)
		Lib._slab(st,Vector3(0,lamp,z-.01),Vector3(x*.89,.208,.102),dark)
		for j in 5: Lib._slab(st,Vector3(0,lamp-.077+j*.038,z+.046),Vector3(x*.84,.012,.014),chrome)
		Lib._slab(st,Vector3(0,lamp,z+.06),Vector3(.106,.059,.02),dark)
		for w in wheels:
			var c:Vector3=w.position; var radius:=c.y*.67
			var sign_:=signf(c.x)
			Lib._round(st,Vector3(sign_*x*.989,c.y,c.z),Vector3(.064,radius*2.,radius*2.),dark)
			for j in 8:
				var a:=TAU*j/8.
				Lib._round(st,Vector3(sign_*(x+.022),c.y+cos(a)*radius*.57,c.z+sin(a)*radius*.57),Vector3(.029,radius*.48,radius*.48),chrome)
			Lib._round(st,Vector3(sign_*(x+.034),c.y,c.z),Vector3(.035,radius*.63,radius*.63),Color("73797a"))
		var m:=st.commit(); m.surface_set_material(0,Lib.mat("prop")); Lib.meshes[key]=m
	var detail:=MeshInstance3D.new(); detail.mesh=Lib.meshes[key]; detail.visibility_range_end=29.; detail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(detail)
