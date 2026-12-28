class_name Humanoid extends Node3D
## Player / survivor body: modular clothing parts, two-layer animation and items attached to baked bones.
var mi:=MeshInstance3D.new()
var female:=false
var head:="casual"
var skin:=Color("b88866"); var hair:=Color("3a2a1c")
var clip:="stand"; var ct:=0.0; var rate:=1.0
var old:=""; var ot:=0.0; var bl:=1.0
var over:=""; var overt:=0.0; var ow:=0.0; var over_len:=0.0; var over_loop:=false; var over_full:=false; var over_rate:=1.0
var att:={}          # slot -> [MeshInstance3D, bone, local Transform3D]
var fade:=0.0
var blood:=0.0
var done:=0          # counts one-shot actions, so other computers can replay them
var sway:=0.0
var draw_strength:=0.
var held_bow:=""
var shaft:MeshInstance3D
var nocked:=false
func _init()->void:
	var m:=Lib.mat("human"); m.set_shader_parameter("anim",Lib.anim_tex)
	if Lib.gl: m=m.duplicate(); mi.set_meta("own",true)
	mi.material_override=m
var local_player:=false
var occlusion:ShaderMaterial
func track_local()->void:
	if local_player: return
	local_player=true
	occlusion=ShaderMaterial.new()
	occlusion.shader=preload("res://shaders/silhouette.gdshader")
	occlusion.set_shader_parameter("anim",Lib.anim_tex)
	occlusion.render_priority=126
	mi.material_overlay=occlusion
func _ready()->void:
	add_child(mi)
func dress(eq:Dictionary)->void:
	var s:="w_" if female else "m_"; var top:Item=eq.get("top"); var legs:Item=eq.get("legs"); var feet:Item=eq.get("feet"); var k:=1 if female else 0
	var b:=str(top.g("mesh")).get_slice(",",k) if top else ("casual" if female else "beach"); var l:=str(legs.g("mesh")).get_slice(",",k) if legs else ("formal" if female else "beach"); var f:=str(feet.g("mesh")).get_slice(",",k) if feet else ("formal" if female else "beach")
	var lp:=s+l+("_pants" if l=="farmer" and not female else "_legs"); mi.mesh=Lib.human_mesh([s+b+"_body",lp,s+f+"_feet",s+head+"_head"])
	Lib.par(mi,"c_top",_c(top,Color("8a8478"))); Lib.par(mi,"c_leg",_c(legs,Color("5a5650"))); Lib.par(mi,"c_shoe",_c(feet,skin)); Lib.par(mi,"c_skin",skin); Lib.par(mi,"c_hair",hair)
	attach("back",eq.get("back"),3); attach("hand",eq.get("primary"),9 if eq.get("primary") and eq.primary.has("bow") else 13); attach("light",eq.get("light") if eq.get("light") else null,9); _hat(eq.get("head"))
	_detail("collar","fc_collar",top!=null)
	_detail("straps","fc_pack",eq.get("back")!=null)
func _detail(key:String,model:String,enabled:bool)->void:
	if att.has(key): att[key][0].queue_free(); att.erase(key)
	if not enabled or not local_player: return
	var part:=MeshInstance3D.new(); part.mesh=Lib.mesh(model); add_child(part); att[key]=[part,3,Transform3D.IDENTITY]
func _c(i,d:Color)->Color: return Color(i.colour(),1) if i and i.colour().a>0.0 else d
func _hat(i)->void:
	attach("hat",null,5)
	if i==null: return
	var m:=MeshInstance3D.new(); var s:=SphereMesh.new(); var r:float=i.g("hat"); s.radius=r*.86; s.height=r*.95; s.radial_segments=10; s.rings=5; s.is_hemisphere=true; m.mesh=s; m.material_override=Lib.mat("prop"); Lib.par(m,"tint",Color(i.colour(),1)); add_child(m); att.hat=[m,5,Transform3D(Basis(),Vector3(0,1.735,.02))]
func attach(slot:String,i:Item,bone:int)->void:
	if slot=="hand":
		held_bow=""; shaft=null
	if att.has(slot): att[slot][0].queue_free(); att.erase(slot)
	if i==null: return
	var n:String=i.d().model; var m:=MeshInstance3D.new(); m.mesh=Lib.mesh(n); if i.colour().a>0.0: Lib.par(m,"tint",Color(i.colour(),.8))
	var a:=Lib.aabb(n); var sz:=a.size; var L:=maxf(sz.x,maxf(sz.y,sz.z)); var s:=float(i.g("fit",.3))/L; var X:Transform3D
	if slot=="back":
		var back:=Basis(Vector3.UP,PI).scaled(Vector3.ONE*s)
		X=Transform3D(back,Vector3(0,1.30,-.056-sz.z*s*.44)-back*a.get_center())
	else:
		var hp:Vector3=Lib.humans.joints[bone]+Vector3(-.09 if bone==13 else .09,-.03,0); var h:=str(i.g("hold","z")); var c:=a.get_center(); var B:Basis; var grip:=c
		if i.has("bow"):
			B=Basis.IDENTITY; grip=Vector3.ZERO; held_bow=n
			shaft=MeshInstance3D.new(); shaft.mesh=Lib.mesh("fc_arrow")
			shaft.visible=false; m.add_child(shaft)
		elif i.cat()=="gun": B=Basis(Vector3(-1,0,0),Vector3(0,0,1),Vector3(0,1,0)); grip=Vector3(a.position.x+sz.x*(.12 if sz.x*s<.5 else .34),a.position.y+sz.y*.3,c.z)
		elif h=="y": B=Basis(Vector3(1,0,0),Vector3(0,0,1),Vector3(0,-1,0)); grip.y=a.position.y+sz.y*.14
		elif h=="x": B=Basis(Vector3(0,0,1),Vector3(0,1,0),Vector3(-1,0,0)); grip.x=a.position.x+sz.x*.14
		else:
			B=Basis(); grip.z=a.position.z+sz.z*.16
			if sz.y>sz.z: B=Basis(Vector3(1,0,0),Vector3(0,0,1),Vector3(0,-1,0)); grip=c; grip.y=a.position.y+sz.y*.25
		X=Transform3D(B.scaled(Vector3.ONE*s),hp-(B*(grip*s)))
	add_child(m); att[slot]=[m,bone,X]
func play(c:String,r:=1.0)->void:
	rate=r
	if c==clip: return
	old=clip; ot=ct; clip=c; bl=0.0
	if not Lib.clip(c)[2]: ct=0.0
func act(c:String,r:=1.0,full:=false,loop:=false)->void: over=c; overt=0.0; over_loop=loop; over_full=full; over_rate=r; over_len=Lib.clip(c)[1]/60.0; done+=1
func stop_act()->void: over=""
func tick(dt:float)->void:
	ct+=dt*rate; ot+=dt*rate; bl=minf(1.0,bl+dt*6.5)
	if over!="":
		overt+=dt*over_rate; ow=minf(1.0,ow+dt*10.0)
		if not over_loop and overt>=over_len-.12: over=over if overt<over_len else ""; ow=maxf(0,ow-dt*16.0)
		if over=="push":
			var phase:=overt/over_len
			ow=smoothstep(0.,.20,phase)*(1.-smoothstep(.72,1.,phase))
	else: ow=maxf(0,ow-dt*8.0)
	var ra:=Lib.row(clip,ct); var rb:=ra; var b:=0.0
	if bl<1.0 and old!="": rb=Lib.row(old,ot); b=1.0-bl
	if over!="": _orow=Lib.row(over,overt)
	if over=="bow_draw": _orow=float(Lib.clip("bow_draw")[0])+roundf(draw_strength*60.)
	if over_full and ow>0.0: rb=_orow; b=ow
	if occlusion:
		occlusion.set_shader_parameter("pose",Vector4(ra,rb,b,_orow))
		occlusion.set_shader_parameter("upper_weight",0.0 if over_full else ow)
	Lib.par(mi,"rows",Vector4(ra,rb,b,_orow)); Lib.par(mi,"app",Vector4(0.0 if over_full else ow,blood,0.0,3.0)); Lib.par(mi,"fade",Vector2(fade,0)); mi.visible=fade<.98
	for k in att:
		var e:Array=att[k]; var T:Transform3D=Lib.bone(ra,e[1]) if (ow<.5 and b<.5) else Lib.bone(_orow if ow>=.5 else rb,e[1]); e[0].transform=T*e[2]; e[0].visible=fade<.5 and not (k=="hand" and over=="push")
		if k=="hand" and e[0].mesh==Lib.mesh("fc_rifle") and over in ["shoulder","pistol_shoot"]:
			e[0].transform=Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(-.065,1.435,.407-.04*maxf(.0,1.-overt*8.) if over=="pistol_shoot" else .407))
		if k=="hand" and held_bow!="":
			var m:MeshInstance3D=e[0]; var scale_:float=e[2].basis.x.length()
			var pulling:=over=="bow_draw" or over=="bow_release"
			var strength:=draw_strength if over=="bow_draw" else (pow(maxf(0.,1.-overt*5.45),2.) if over=="bow_release" else 0.)
			var step:=roundi(minf(1.,strength)*12.)
			m.mesh=Lib.mesh(held_bow+("/"+str(step) if step>0 else ""))
			var orientation:=Basis(Vector3.BACK,-.12) if pulling else Basis(Vector3.RIGHT,1.05)*Basis(Vector3.UP,-.4)
			m.basis=orientation.scaled(Vector3.ONE*scale_)
			shaft.visible=over=="bow_draw" and nocked
			if shaft.visible:
				var draw:=lerpf(-.21,-.4,strength) if held_bow=="fc_longbow" else lerpf(-.27,-.51,strength)
				shaft.position=Vector3(-.034,.035,draw+.35/scale_)
				shaft.scale=Vector3.ONE/scale_
var _orow:=0.0
