# Retargets the Universal Animation Library clips onto the modular characters and writes assets/anim/humans.bin
# godot --headless --path <any> --script bake_humans.gd -- <download dir> <out>
extends SceneTree
const B=["hips","spine1","spine2","chest","neck","head","shoulder_l","uarm_l","larm_l","hand_l","shoulder_r","uarm_r","larm_r","hand_r","thigh_l","shin_l","foot_l","thigh_r","shin_r","foot_r"]
const PAR=[-1,0,1,2,3,4,3,6,7,8,3,10,11,12,0,14,15,0,17,18]
const T=["Hips","Abdomen","Torso","Chest","Neck","Head","Shoulder.L","UpperArm.L","LowerArm.L","Hand.L","Shoulder.R","UpperArm.R","LowerArm.R","Hand.R","UpperLeg.L","LowerLeg.L","Foot.L","UpperLeg.R","LowerLeg.R","Foot.R"]
const S1=["DEF-hips","DEF-spine.001","DEF-spine.002","DEF-spine.003","DEF-neck","DEF-head","DEF-shoulder.L","DEF-upper_arm.L","DEF-forearm.L","DEF-hand.L","DEF-shoulder.R","DEF-upper_arm.R","DEF-forearm.R","DEF-hand.R","DEF-thigh.L","DEF-shin.L","DEF-foot.L","DEF-thigh.R","DEF-shin.R","DEF-foot.R"]
const S2=["pelvis","spine_01","spine_02","spine_03","neck_01","Head","clavicle_l","upperarm_l","lowerarm_l","hand_l","clavicle_r","upperarm_r","lowerarm_r","hand_r","thigh_l","calf_l","foot_l","thigh_r","calf_r","foot_r"]
# out name : [library, clip, start, end(-1 = full), speed]
const CLIPS={"idle":[1,"Idle_Loop"],"walk":[1,"Walk_Loop"],"jog":[1,"Jog_Fwd_Loop"],"sprint":[1,"Sprint_Loop"],"crouch_idle":[1,"Crouch_Idle_Loop"],"crouch_walk":[1,"Crouch_Fwd_Loop"],
"death":[1,"Death01"],"drive":[1,"Driving_Loop"],"fix":[1,"Fixing_Kneeling"],"hit_chest":[1,"Hit_Chest"],"hit_head":[1,"Hit_Head"],"interact":[1,"Interact"],"pickup":[1,"PickUp_Table"],
"pistol_idle":[1,"Pistol_Idle_Loop"],"pistol_shoot":[1,"Pistol_Shoot"],"pistol_reload":[1,"Pistol_Reload"],"punch":[1,"Punch_Cross"],"jab":[1,"Punch_Jab"],"push":[1,"Push_Loop"],
"sit":[1,"Sitting_Idle_Loop"],"swing":[1,"Sword_Attack"],"torch":[1,"Idle_Torch_Loop"],"swim":[1,"Swim_Fwd_Loop"],"talk":[1,"Idle_Talking_Loop"],
"climb":[2,"ClimbUp_1m"],"consume":[2,"Consume"],"harvest":[2,"Farm_Harvest"],"plant":[2,"Farm_PlantSeed"],"watering":[2,"Farm_Watering"],"knockback":[2,"Hit_Knockback"],"getup":[2,"LayToIdle"],
"throw":[2,"OverhandThrow"],"swing_a":[2,"Sword_Regular_A"],"swing_b":[2,"Sword_Regular_B"],"chop":[2,"TreeChopping_Loop"],"carry":[2,"Walk_Carry_Loop"],"z_idle":[2,"Zombie_Idle_Loop"],"z_scratch":[2,"Zombie_Scratch"],"z_walk":[2,"Zombie_Walk_Fwd_Loop"],"chest":[2,"Chest_Open"]}
func fnd(n,c,out):
	if n.is_class(c): out.append(n)
	for k in n.get_children(): fnd(k,c,out)
	return out
func ld(p):
	var d; var s
	if p.ends_with("fbx"): d=FBXDocument.new(); s=FBXState.new()
	else: d=GLTFDocument.new(); s=GLTFState.new()
	d.append_from_file(p,s); return d.generate_scene(s)
func _pose(sk,an,t):
	for k in an.get_track_count():
		var b=sk.find_bone(an.track_get_path(k).get_concatenated_subnames())
		if b<0: continue
		match an.track_get_type(k):
			Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(b,an.position_track_interpolate(k,t))
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b,an.rotation_track_interpolate(k,t))
			Animation.TYPE_SCALE_3D: sk.set_bone_pose_scale(b,an.scale_track_interpolate(k,t))
func _glob(sk):
	var out=[]
	for b in sk.get_bone_count():
		var t=Transform3D(Basis(sk.get_bone_pose_rotation(b)),sk.get_bone_pose_position(b)); var p=sk.get_bone_parent(b); out.append(out[p]*t if p>=0 else t)
	return out
func _init():
	var a=OS.get_cmdline_user_args(); var r=a[0]+"/"
	var Zup=Basis(Vector3(1,0,0),Vector3(0,0,-1),Vector3(0,1,0)) # z-up -> y-up
	# target rest joints
	var tn=ld(r+"quat/modular_men/Casual.glb"); var tsk=fnd(tn,"Skeleton3D",[])[0]; var J=[]
	for b in T: J.append(Zup*(tsk.get_bone_global_rest(tsk.find_bone(b)).origin*100.0))
	print("joints ",J.slice(0,10))
	var rows=PackedFloat32Array(); var clips={}; var nrow=0
	var libs={1:[ld(r+"ual/AnimationLibrary_Godot_Standard.gltf"),S1,Basis()],2:[ld(r+"ual2/UAL2_Standard.fbx"),S2,Zup]}
	for k in libs: root.add_child(libs[k][0])
	for cn in CLIPS:
		var L=libs[CLIPS[cn][0]]; var sk=fnd(L[0],"Skeleton3D",[])[0]; var ap=fnd(L[0],"AnimationPlayer",[])[0]; var C=L[2]
		var full=CLIPS[cn][1] if CLIPS[cn][0]==1 else "Armature|"+CLIPS[cn][1]
		var an=ap.get_animation(full); var ids=[]; var rr=[]; 
		for b in L[1]: var i=sk.find_bone(b); ids.append(i); rr.append((C*sk.get_bone_global_rest(i).basis).orthonormalized().inverse())
		var hrest=C*sk.get_bone_global_rest(ids[0]).origin; var sc=J[0].y/hrest.y
		var n=maxi(2,int(round(an.length*60.0))); var loop=CLIPS[cn][1].ends_with("_Loop")
		clips[cn]=[nrow,n,loop]
		for f in n:
			_pose(sk,an,an.length*f/float(n if loop else n-1))
			var D=[];var Pp=[];var GP=_glob(sk)
			for q in B.size():
				var g=GP[ids[q]]; var d=((C*g.basis).orthonormalized()*rr[q])
				D.append(d)
				if q==0: Pp.append(J[0]+(C*g.origin-hrest)*sc)
				else: Pp.append(Pp[PAR[q]]+D[PAR[q]]*(J[q]-J[PAR[q]]))
				var o=Pp[q]-d*J[q]
				rows.append_array([d.x.x,d.y.x,d.z.x,o.x,d.x.y,d.y.y,d.z.y,o.y,d.x.z,d.y.z,d.z.z,o.z])
			nrow+=1
	print("rows ",nrow," clips ",clips.size())
	var parts={}
	for g in ["men","women"]:
		for f in DirAccess.get_files_at(r+"quat/modular_"+g):
			if not f.ends_with(".glb") or f.get_basename() in ["King","Spacesuit","Medieval","SciFi","Witch"]: continue
			var sc=ld(r+"quat/modular_"+g+"/"+f); var sk=fnd(sc,"Skeleton3D",[])[0]
			for mi in fnd(sc,"MeshInstance3D",[]):
				var skin=mi.skin; var bm=[]; var map=[]; var curl=[]
				for b in skin.get_bind_count():
					var bn=skin.get_bind_name(b); var bi=sk.find_bone(bn) if bn!="" else skin.get_bind_bone(b)
					bm.append(sk.get_bone_global_rest(bi)*skin.get_bind_pose(b)); var x=bi; var depth=0
					while x>=0 and T.find(String(sk.get_bone_name(x)).replace("_","."))<0: x=sk.get_bone_parent(x); depth+=1
					map.append(maxi(0,T.find(String(sk.get_bone_name(x)).replace("_",".")) if x>=0 else 0))
					var tf=Transform3D()
					if depth>0 and map[-1] in [9,13]: # relaxed half-closed hand: every finger joint bends toward the palm
						var y=bi; var chain=[]
						while y!=x: chain.push_front(y); y=sk.get_bone_parent(y)
						var th="Thumb" in String(sk.get_bone_name(bi)); var sg=-1.0 if map[-1]==9 else 1.0
						for c in chain:
							var pv=sk.get_bone_global_rest(c).origin; var ro=Basis(Vector3(0,1,0),(.12 if th else [.3,.5,.4][mini(chain.find(c),2)])*-sg) # skeleton is z-up: curl around y
							tf=tf*Transform3D(ro,pv-ro*pv)
					curl.append(tf)
				var V=PackedVector3Array();var N=PackedVector3Array();var Cc=PackedColorArray();var Bo=PackedFloat32Array();var W=PackedFloat32Array();var I=PackedInt32Array()
				var area={}; var info=[]
				for s in mi.mesh.get_surface_count():
					var ar=mi.mesh.surface_get_arrays(s); var mt=mi.mesh.surface_get_material(s); var ix=ar[Mesh.ARRAY_INDEX]; var v=ar[Mesh.ARRAY_VERTEX]; var A=0.0
					for t in range(0,ix.size(),3): A+=(v[ix[t+1]]-v[ix[t]]).cross(v[ix[t+2]]-v[ix[t]]).length()
					var mn=String(mt.resource_name); info.append([ar,mn,mt.albedo_color.srgb_to_linear()])
					if not (mn.begins_with("Skin") or mn.begins_with("Hair") or mn in ["Eye","Eyebrows","Moustache"]): area[mn]=area.get(mn,0.0)+A
				var prim=""; for m in area: if prim=="" or area[m]>area[prim]: prim=m
				for e in info:
					var ar=e[0]; var base=V.size(); var v=ar[Mesh.ARRAY_VERTEX]; var nn=ar[Mesh.ARRAY_NORMAL]; var bo=ar[Mesh.ARRAY_BONES]; var we=ar[Mesh.ARRAY_WEIGHTS]; var k=bo.size()/v.size()
					var slot=0.0
					if e[1].begins_with("Skin"): slot=1.0
					elif e[1].begins_with("Hair") or e[1] in ["Moustache","Eyebrows"]: slot=2.0
					elif e[1]==prim: slot=3.0
					elif e[1]=="Eye": slot=4.0
					elif area.size()>1: slot=5.0
					for q in v.size():
						var p=Vector3();var no=Vector3();var acc={}
						for z in k:
							var w=we[q*k+z]
							if w<=0.0: continue
							var bi=bo[q*k+z]; var X=curl[bi]*bm[bi]; p+=X*v[q]*w; no+=X.basis*nn[q]*w; acc[map[bi]]=acc.get(map[bi],0.0)+w
						var ks=acc.keys(); ks.sort_custom(func(x,y): return acc[x]>acc[y]); var sum=0.0
						V.append(Zup*(p*100.0)); N.append((Zup*no).normalized()); var col=e[2]; Cc.append(Color(sqrt(col.r),sqrt(col.g),sqrt(col.b),(0.0 if slot==3.0 and ks[0] in [9,13] else slot)/8.0)) # gloves keep their own colour
						for z in 4: sum+=acc[ks[z]] if z<ks.size() else 0.0
						for z in 4: Bo.append(ks[z] if z<ks.size() else 0); W.append(acc[ks[z]]/sum if z<ks.size() else 0.0)
					for t in ar[Mesh.ARRAY_INDEX]: I.append(base+t)
				var nm=(("m_" if g=="men" else "w_")+String(mi.name)).to_lower(); parts[nm]={"v":V,"n":N,"c":Cc,"b":Bo,"w":W,"i":I}
	var pn=[]; for p in parts:
		var hi=-9.0; for v in parts[p].v: hi=maxf(hi,v.y)
		pn.append("%s %d %.2f"%[p,parts[p].i.size()/3,hi])
	print(pn)
	var f=FileAccess.open_compressed(a[1],FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD); f.store_var({"rows":rows,"clips":clips,"parts":parts,"joints":J}); f.close(); print("bytes ",FileAccess.get_file_as_bytes(a[1]).size()); quit()
