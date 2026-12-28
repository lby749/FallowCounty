class_name Vision extends RefCounted
## Casts 360 bearings through the wall grid on a worker thread; the overlay shader blacks out what lies beyond them.
const RAYS:=512
var g:Grid
var dist:=PackedFloat32Array()
var tex:ImageTexture
var task:=-1
var out:=PackedFloat32Array()
var last:=Vector3(-99,0,0)
var dirty:=true
var west:=PackedByteArray()
var north:=PackedByteArray()
var solids:=PackedByteArray()
var last_level:=-1
func _init(gr:Grid)->void:
	g=gr; dist.resize(RAYS); dist.fill(99.0); tex=ImageTexture.create_from_image(Image.create_from_data(RAYS,1,false,Image.FORMAT_RF,dist.to_byte_array())); g.edge_changed.connect(_invalidate)
	g.obj_added.connect(_invalidate)
	g.obj_removed.connect(_invalidate)
func _invalidate(_key)->void: dirty=true
func close()->void:
	if g==null: return
	g.edge_changed.disconnect(_invalidate)
	g.obj_added.disconnect(_invalidate)
	g.obj_removed.disconnect(_invalidate)
	tex=null; g=null
func update(p:Vector3,l:int,far:float)->void:
	if task>=0:
		if not WorkerThreadPool.is_task_completed(task): return
		WorkerThreadPool.wait_for_task_completion(task); task=-1; dist=out; tex.update(Image.create_from_data(RAYS,1,false,Image.FORMAT_RF,dist.to_byte_array()))
	if not dirty and l==last_level and last.distance_squared_to(p)<.003: return
	if dirty:
		west=g.ow.duplicate(); north=g.on.duplicate(); solids=g.solid.duplicate()
	dirty=false; last=p; last_level=l
	var ow:=west; var on:=north; var so:=solids
	task=WorkerThreadPool.add_task(func(): out=_cast(p.x,p.z,l,far,ow,on,so))
static func _cast(px:float,pz:float,l:int,far:float,ow:PackedByteArray,on:PackedByteArray,so:PackedByteArray)->PackedFloat32Array:
	var r:=PackedFloat32Array(); r.resize(RAYS); var W:=Grid.W; var o:=l*Grid.N
	for a in RAYS:
		var an:=(a+.5)*TAU/RAYS; var dx:=cos(an); var dz:=sin(an); var x:=int(px); var y:=int(pz); var sx:=1 if dx>0 else -1; var sy:=1 if dz>0 else -1
		var tdx:=absf(1.0/dx) if absf(dx)>1e-6 else 1e9; var tdy:=absf(1.0/dz) if absf(dz)>1e-6 else 1e9; var tx:=((x+1-px) if dx>0 else (px-x))*tdx; var ty:=((y+1-pz) if dz>0 else (pz-y))*tdy; var t:=0.0; var hit:=far
		while t<far:
			if tx<ty:
				if ow[o+y*W+(x+1 if sx>0 else x)]: hit=tx; break
				x+=sx; t=tx; tx+=tdx
			else:
				if on[o+(y+1 if sy>0 else y)*W+x]: hit=ty; break
				y+=sy; t=ty; ty+=tdy
			if x<1 or y<1 or x>=W-1 or y>=Grid.H-1: break
			if so[o+y*W+x]==2: hit=t+.9; break
		r[a]=hit
	return r
## distance the player can see along a bearing
func limit(dx:float,dz:float)->float: return dist[posmod(int(floorf(atan2(dz,dx)/TAU*RAYS)),RAYS)]
