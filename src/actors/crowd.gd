class_name Crowd extends Node3D
## Draws every zombie through one MultiMesh per outfit. Poses come from the animation texture, so crowds cost no skeletons.
const MAX:=420
const KINDS:=[["m_casual_body","m_casual_feet","m_casual_head","m_casual_legs"],["m_casual2_body","m_casual2_feet","m_casual2_head","m_casual2_legs"],["m_farmer_body","m_farmer_feet","m_farmer_head","m_farmer_pants"],["m_worker_body","m_worker_feet","m_worker_head","m_worker_legs"],["m_suit_body","m_suit_feet","m_suit_head","m_suit_legs"],["m_punk_body","m_punk_feet","m_punk_head","m_punk_legs"],["w_casual_body","w_casual_feet","w_casual_head","w_casual_legs"],["w_formal_body","w_formal_feet","w_formal_head","w_formal_legs"],["w_punk_body","w_punk_feet","w_punk_head","w_punk_legs"],["w_suit_body","w_suit_feet","w_suit_head","w_suit_legs"],["w_worker_body","w_worker_feet","w_worker_head","w_worker_legs"],["m_swat_body","m_swat_feet","m_swat_head","m_swat_legs"],["m_beach_body","m_beach_feet","m_beach_head","m_beach_legs"]]
var mms:=[]
var bufs:=[]
var cnt:=[]
func _ready()->void:
	var mt:=Lib.mat("human_batch"); mt.set_shader_parameter("anim",Lib.anim_tex)
	for k in KINDS:
		var mm:=MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D; mm.use_custom_data=true; mm.mesh=Lib.human_mesh(k); mm.instance_count=MAX; mm.visible_instance_count=0
		var mi:=MultiMeshInstance3D.new(); mi.multimesh=mm; mi.material_override=mt; mi.custom_aabb=AABB(Vector3(-10,-5,-10),Vector3(Grid.W+40,45,Grid.H+40)); add_child(mi); mms.append(mm); var b:=PackedFloat32Array(); b.resize(MAX*16); bufs.append(b); cnt.append(0)
func begin()->void: for i in cnt.size(): cnt[i]=0
## seed_blood: integer part = appearance seed, fraction = blood; blend < 0 means dissolve amount
func push(kind:int,p:Vector3,yaw:float,s:float,ra:float,rb:float,blend:float,seed_blood:float)->void:
	var n:int=cnt[kind]
	if n>=MAX: return
	var o:=n*16; var c:=cos(yaw)*s; var q:=sin(yaw)*s; var b:PackedFloat32Array=bufs[kind]
	b[o]=c; b[o+1]=0.0; b[o+2]=q; b[o+3]=p.x; b[o+4]=0.0; b[o+5]=s; b[o+6]=0.0; b[o+7]=p.y; b[o+8]=-q; b[o+9]=0.0; b[o+10]=c; b[o+11]=p.z; b[o+12]=ra; b[o+13]=rb; b[o+14]=blend; b[o+15]=seed_blood
	bufs[kind]=b; cnt[kind]=n+1
func finish()->void:
	for i in mms.size():
		mms[i].visible_instance_count=cnt[i]
		if cnt[i]>0: mms[i].buffer=bufs[i]
