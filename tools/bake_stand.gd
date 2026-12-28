# Adds the relaxed "stand" loop (feet under the hips, arms hanging, slow breathing) to assets/anim/humans.bin; safe to run again.
# Run after tools/bake_humans.gd.  godot --headless --path . --script tools/bake_stand.gd
extends SceneTree
const PAR=[-1,0,1,2,3,4,3,6,7,8,3,10,11,12,0,14,15,0,17,18]
const N=300
func rx(d): return Basis(Vector3.RIGHT,deg_to_rad(d))
func ry(d): return Basis(Vector3.UP,deg_to_rad(d))
func rz(d): return Basis(Vector3.BACK,deg_to_rad(d))
func frame(dir,pole):
	var y=dir.normalized(); var z=(pole-y*pole.dot(y)).normalized(); return Basis(y.cross(z),y,z)
func _init():
	var P="res://assets/anim/humans.bin"; var f=FileAccess.open_compressed(P,FileAccess.READ,FileAccess.COMPRESSION_ZSTD); var H=f.get_var(); f.close(); var J=H.joints; var rows:PackedFloat32Array=H.rows; var at=rows.size()/240
	if H.clips.has("stand"): at=H.clips.stand[0]; assert(at*240+N*240==rows.size()); rows=rows.slice(0,at*240)
	for i in N:
		var a=TAU*i/N; var br=sin(a*2.0); var sw=sin(a); var D=[]; D.resize(20); var hip=J[0]+Vector3(-.016+.005*sw,-.014,-.012)
		D[0]=ry(-3)*rz(-1.6); D[1]=ry(-2)*rz(-.6); D[2]=rx(1.0+.4*br)*rz(.6); D[3]=rx(2.5-.9*br)*rz(1.0); D[4]=rx(5); D[5]=ry(4.0*sin(a+.6))*rx(3.0+.8*br)
		D[6]=D[3]*rz(-3.0+.9*br); D[7]=ry(-6)*rx(2)*rz(-75.0-.5*br); D[8]=rx(-13)*ry(-10)*rz(-85); D[9]=rx(-17)*ry(-10)*rz(-88)
		D[10]=D[3]*rz(3.0-.9*br); D[11]=ry(6)*rx(4)*rz(75.0+.5*br); D[12]=rx(-10)*ry(10)*rz(85); D[13]=rx(-14)*ry(10)*rz(88)
		for s in 2:
			var b=14+s*3; var sg=1.0 if s==0 else -1.0; var toe=12.0 if s==0 else 9.0; var pole=ry(toe*sg)*Vector3(0,0,1)
			var h=hip+D[0]*(J[b]-J[0]); var an=J[b+2]+(Vector3(.012,0,.045) if s==0 else Vector3(.004,0,-.02)); var l1=J[b].distance_to(J[b+1]); var l2=J[b+1].distance_to(J[b+2]); var v=an-h; var L=minf(v.length(),l1+l2-.001); var u=v.normalized()
			var c=(l1*l1+L*L-l2*l2)/(2*l1*L); var side=(pole-u*pole.dot(u)).normalized(); var kn=h+u*l1*c+side*l1*sqrt(maxf(0,1-c*c))
			var rp=Vector3(0,0,1); D[b]=frame(kn-h,pole)*frame(J[b+1]-J[b],rp).transposed(); D[b+1]=frame(an-kn,pole)*frame(J[b+2]-J[b+1],rp).transposed(); D[b+2]=ry(toe*sg)
		var Q=[]
		for q in 20:
			Q.append(hip if q==0 else Q[PAR[q]]+D[PAR[q]]*(J[q]-J[PAR[q]])); var d=D[q]; var o=Q[q]-d*J[q]; rows.append_array([d.x.x,d.y.x,d.z.x,o.x,d.x.y,d.y.y,d.z.y,o.y,d.x.z,d.y.z,d.z.z,o.z])
		if i==0: print("hands ",Q[9].snapped(Vector3.ONE*.001)," ",Q[13].snapped(Vector3.ONE*.001)," feet ",Q[16].snapped(Vector3.ONE*.001)," ",Q[19].snapped(Vector3.ONE*.001))
	H.rows=rows; H.clips.stand=[at,N,true]; f=FileAccess.open_compressed(P,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD); f.store_var(H); f.close(); print("rows ",rows.size()/240); quit()
