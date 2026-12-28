class_name Fx extends Node3D
## Short-lived visuals and persistent stains: blood, muzzle flash, precipitation, lightning, build ghost, markers.
var G
var stains:MultiMesh
var ns:=0
var data:=[]
var drops:GPUParticles3D
var rain:GPUParticles3D
var snow:GPUParticles3D
var flash:OmniLight3D
var ghost:MeshInstance3D
var bolt:=0.0
var glow:MeshInstance3D
func _ready()->void:
	stains=MultiMesh.new(); stains.transform_format=MultiMesh.TRANSFORM_3D; stains.mesh=Lib.mesh("zk_Blood_1"); stains.instance_count=700; stains.visible_instance_count=0
	var m:=MultiMeshInstance3D.new(); m.multimesh=stains; m.custom_aabb=AABB(Vector3.ZERO,Vector3(Grid.W,40,Grid.H)); m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.material_override=_flat(Color(.10,.012,.01)); add_child(m)
	flash=OmniLight3D.new(); flash.omni_range=9; flash.light_color=Color(1,.8,.45); flash.light_energy=0; add_child(flash)
	drops=_parts(26,.55,.05,Color(.22,.02,.015)); drops.one_shot=true; drops.emitting=false; var dm:ParticleProcessMaterial=drops.process_material; dm.direction=Vector3(0,.6,0); dm.spread=55; dm.initial_velocity_min=1.2; dm.initial_velocity_max=3.2; dm.gravity=Vector3(0,-9,0)
	rain=_precip(2600,Vector3(.02,.75,.02),Color(.55,.62,.72,.42),-21,1.0); snow=_precip(1700,Vector3(.06,.06,.06),Color(.85,.88,.94,.9),-2.6,6.0)
	ghost=MeshInstance3D.new(); ghost.visible=false; add_child(ghost)
func _flat(c:Color,tr:=false)->ShaderMaterial:
	var m:=ShaderMaterial.new(); var s:=Shader.new(); s.code="shader_type spatial;\nrender_mode specular_disabled,cull_disabled%s;\n#include \"res://shaders/common.gdshaderinc\"\nuniform vec4 col; uniform float inside=0.; varying vec3 w; void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; } void fragment(){ if(inside>.5&&indoor(vec3(w.x,.5,w.z))>.5) discard; ALBEDO=enc(col.rgb); ALPHA=col.a; }"%(",unshaded,shadows_disabled" if tr else ""); if not tr: s.code=s.code.replace(" ALPHA=col.a;","")
	m.shader=s; m.set_shader_parameter("col",Vector4(c.r,c.g,c.b,c.a)); return m
func _parts(n:int,life:float,sz:float,c:Color)->GPUParticles3D:
	var p:=GPUParticles3D.new(); p.amount=n; p.lifetime=life; p.explosiveness=.95; var b:=BoxMesh.new(); b.size=Vector3.ONE*sz; p.draw_pass_1=b; p.material_override=_flat(c); p.process_material=ParticleProcessMaterial.new(); add_child(p); return p
func _precip(n:int,sz:Vector3,c:Color,vy:float,life:float)->GPUParticles3D:
	var p:=_parts(n,life,.1,c); p.explosiveness=0; var b:=BoxMesh.new(); b.size=sz; p.draw_pass_1=b; var mt:=_flat(c,true); mt.set_shader_parameter("inside",1.0); p.material_override=mt; var m:ParticleProcessMaterial=p.process_material; m.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents=Vector3(32,1,32); m.direction=Vector3(.12,-1,.05); m.spread=2; m.initial_velocity_min=absf(vy)*.85; m.initial_velocity_max=absf(vy)*1.1; m.gravity=Vector3.ZERO; p.visibility_aabb=AABB(Vector3(-40,-24,-40),Vector3(80,30,80)); p.emitting=false; p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; return p
func stain(x:float,y:float,z:float,s:float)->void:
	var t:=Transform3D(Basis(Vector3.UP,randf()*TAU).scaled(Vector3(s,1,s)),Vector3(x,(G.g.altitude(x,z) if G.g.altitude(x,z)>0 else floorf(y/3.0+.1)*3.0)+.045+randf()*.01,z)); var i:=ns%700; stains.set_instance_transform(i,t); ns+=1; stains.visible_instance_count=mini(ns,700); if data.size()<700: data.append(t)
	else: data[i]=t
func restore(a:Array)->void:
	ns=0; data.clear()
	for t in a: stains.set_instance_transform(ns,t); data.append(t); ns+=1
	stains.visible_instance_count=ns
func blood(p:Vector3,dx:float,dz:float,dmg:float)->void:
	if G.net: G.net.blood(p,dx,dz,dmg)
	drops.position=p; drops.process_material.direction=Vector3(dx,.7,dz); drops.restart(); drops.emitting=true
	if dmg>8 and G.g.stair[Grid.ci(clampi(int(p.x),0,Grid.W-1),clampi(int(p.z),0,Grid.W-1),int(p.y/3.0))]==0: stain(p.x+dx*.5+randf_range(-.2,.2),p.y-1.0,p.z+dz*.5+randf_range(-.2,.2),randf_range(.10,.26)*(1.5 if dmg>60 else 1.0))
func muzzle(p)->void: flash.position=Vector3(p.x+sin(p.yaw)*.9,p.y+1.4,p.z+cos(p.yaw)*.9); flash.light_energy=7
func tick(dt:float)->void:
	flash.light_energy=maxf(0,flash.light_energy-dt*70); bolt=maxf(0,bolt-dt*3.5); var s=G.sim; var c:Vector3=G.stage.target; var cold:bool=s.temp<1.0
	rain.position=c+Vector3(0,14,0); snow.position=c+Vector3(0,13,0); rain.emitting=s.gr>.08 and not cold; snow.emitting=s.gr>.05 and cold; rain.amount_ratio=clampf(s.gr,.1,1); snow.amount_ratio=clampf(s.gr*1.2,.1,1); rain.visible=s.gr>.03; snow.visible=s.gr>.03
