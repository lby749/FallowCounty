class_name WorldView extends Node3D
## Streams chunk geometry, furniture, doors, plants and lamps around the player. Reads the grid; never owns game state.
const R:=4
var perspective:=false:
	set(v):
		if v==perspective: return
		perspective=v; section_dirty=true
		for k in doors: _door_visibility(k)
var radius:=R
var g:Grid
var gen_trees:=[]
var chunks:={}
var tree_by:={}
var jobs:={}
var snapshot:ChunkMesh.Geometry
var nodes:={}        # obj id -> Node3D
var doors:={}        # edge key -> pivot
var in_tex:ImageTexture
var terr_tex:ImageTexture
var in_bld:=-1
var in_lv:=0
var power:Callable=func(_o): return true
var night:=0.0
var focus:=Vector3.ZERO
var lamps:=[]
var signs:=[]
var camera_yaw:=PI*.25
var section_texture:ImageTexture
var section:=PackedByteArray()
var show_rooms:={}
var cut_edges:={}
var section_dirty:=true
var tabletops:={}
var next_display:=0.0
var room_id:=-1
var peek_tile:=-1
var peek_from:=Vector3.ZERO
func peek(tile:int,origin:Vector3)->void:
	if tile!=peek_tile or (tile>=0 and origin.distance_squared_to(peek_from)>.018):
		peek_from=origin; peek_tile=tile; section_dirty=true
var facing:=Vector2i.ZERO
var shop_nodes:={}
const SECTION_CHANNELS:=4
# R = open room, G/B = north/west cut heights, A = a room in this building.
# The mask changes only at a doorway, a real layout change or a camera quadrant.
func _section(bid:int,lv:int)->void:
	var i:=Grid.ci(clampi(int(focus.x),1,Grid.W-2),clampi(int(focus.z),1,Grid.W-2),lv)
	if peek_tile>=0: i=peek_tile
	var r:=g.room[i] if bid>0 else 0
	var face:=Vector2i(1 if sin(camera_yaw)>0 else -1,1 if cos(camera_yaw)>0 else -1)
	var still_connected:=bid<0 or section[(i%Grid.N)*SECTION_CHANNELS]>0
	if not section_dirty and bid==in_bld and lv==in_lv and still_connected and (bid<0 or face==facing): return
	var old:=in_bld
	in_bld=bid; in_lv=lv; room_id=r; facing=face; section_dirty=false
	show_rooms.clear(); cut_edges.clear(); tabletops.clear(); next_display=0.0
	section.fill(0)
	if bid>0:
		# Recompute connectivity from the live edge grid, not the floor plan.
		# Player-built partitions and breached walls therefore work in both
		# old houses and new shelters, including after a save/load.
		var cells:=[i]; var cursor:=0
		section[(i%Grid.N)*SECTION_CHANNELS]=255
		while cursor<cells.size():
			var cell:int=cells[cursor]; cursor+=1
			var c:=Grid.cell_of(cell)
			show_rooms[g.room[cell]]=true
			for d in 4:
				var nx:int=c.x+Grid.DX[d]; var ny:int=c.y+Grid.DY[d]
				if not Grid.inside(nx,ny): continue
				var other:=Grid.ci(nx,ny,lv); var offset:=(other%Grid.N)*SECTION_CHANNELS
				if g.bld[other%Grid.N]!=bid or section[offset]>0: continue
				if g.room[other]==0 and not g.roofed[other]: continue
				if g.blocked(Grid.edge_key(c.x,c.y,lv,d)): continue
				if peek_tile>=0 and (g.room[other]!=r or not g.los(peek_from.x,peek_from.z,nx+.5,ny+.5,lv)): continue
				cells.append(other); section[offset]=255
		for cell in cells: section[(cell%Grid.N)*SECTION_CHANNELS+3]=255
		for rn in g.blds[bid].rooms:
			if g.rooms[rn].l!=lv: continue
			for tile in g.rooms[rn].cells: section[(tile%Grid.N)*SECTION_CHANNELS+3]=255
		# Project a short, fixed strip from every open floor tile towards the camera.
		# Keep the back wall; lower complete foreground runs, even across chunk seams.
		# Lower the entire outer facade on both near sides. Leaving a single
		# upright window at the end of a run looks like a floating column.
		for rn in g.blds[bid].rooms:
			if g.rooms[rn].l!=lv: continue
			for tile in g.rooms[rn].cells:
				var c:=Grid.cell_of(tile)
				if not g.room[tile+face.x]: _cut(Grid.edge_key(c.x,c.y,lv,1 if face.x>0 else 3))
				if not g.room[tile+face.y*Grid.W]: _cut(Grid.edge_key(c.x,c.y,lv,0 if face.y>0 else 2))
		for tile in cells:
			var c:=Grid.cell_of(tile)
			for step in 4:
				var x:=c.x+face.x*step; var y:=c.y+face.y*step
				if not Grid.inside(x,y): break
				var cell:=Grid.ci(x,y,lv)
				if g.bld[cell%Grid.N]!=bid and step>0: break
				_cut(Grid.edge_key(x,y,lv,1 if face.x>0 else 3))
				_cut(Grid.edge_key(x,y,lv,0 if face.y>0 else 2))
	section_texture.update(Image.create_from_data(Grid.W,Grid.H,false,Image.FORMAT_RGBA8,section))
	for id in nodes:
		var o:WObj=g.objs.get(id)
		if o and g.bld[Grid.ci(o.x,o.y)] in [old,bid]: _vis(o)
	for k in doors: _door_visibility(k)
	for sign in shop_nodes: sign.visible=shop_nodes[sign]!=bid

func _cut(k:int)->void:
	var kind:=g.kind(k)
	if kind==Grid.NONE or cut_edges.has(k): return
	var height:=.73 if kind==Grid.WINDOW else (.48 if kind==Grid.WALL else .63)
	section[((k>>1)%Grid.N)*SECTION_CHANNELS+1+(k&1)]=roundi(height*255)
	cut_edges[k]=true

func _door_visibility(k:int)->void:
	var pivot:Node3D=doors[k]
	var cell:=k>>1; var other:=cell-(1 if k&1 else Grid.W)
	var mine:=in_bld>0 and (g.bld[cell%Grid.N]==in_bld or g.bld[other%Grid.N]==in_bld)
	if mine and g.blds[in_bld].plan=="custom": mine=section[(cell%Grid.N)*4]>0 or section[(other%Grid.N)*4]>0
	pivot.visible=not mine or cell/Grid.N==in_lv
	pivot.scale.y=.31 if not perspective and mine and cut_edges.has(k) else 1.0


func setup(gr:Grid,trees:Array,sg:Array)->void:
	g=gr; signs=sg; g.edge_changed.connect(_edge_changed); g.obj_added.connect(func(o): if chunks.has(Grid.ck(o.x>>4,o.y>>4)) and chunks[Grid.ck(o.x>>4,o.y>>4)].has_meta("detail"): _obj(o,chunks[Grid.ck(o.x>>4,o.y>>4)])); g.obj_removed.connect(func(o): _drop(o.id))
	section.resize(Grid.N*SECTION_CHANNELS)
	section_texture=ImageTexture.create_from_image(Image.create_from_data(Grid.W,Grid.H,false,Image.FORMAT_RGBA8,section))
	RenderingServer.global_shader_parameter_set("g_section",section_texture)
	set_trees(trees); refresh_maps(); g.dirty.clear()
func set_trees(trees:Array)->void:
	gen_trees=trees; tree_by.clear(); g.trunks.clear()
	for tree in trees:
		if tree[0]!=3: g.trunks[Grid.ci(int(tree[1]),int(tree[2]))]=tree
	for t in trees.size(): var k:=Grid.ck(int(trees[t][1])>>4,int(trees[t][2])>>4); if not tree_by.has(k): tree_by[k]=[]
	for t in trees: tree_by[Grid.ck(int(t[1])>>4,int(t[2])>>4)].append(t)

func refresh_maps()->void:
	var b:=PackedByteArray(); b.resize(Grid.N*3)
	for i in Grid.N:
		if g.roofed[i]: b[i*3]=255
		if g.roofed[i+Grid.N]: b[i*3+1]=255
		if g.roofed[i+Grid.N*2]: b[i*3+2]=255
	var im:=Image.create_from_data(Grid.W,Grid.H,false,Image.FORMAT_RGB8,b); im.convert(Image.FORMAT_RGBA8); var tm:=Image.create_from_data(Grid.W,Grid.H,false,Image.FORMAT_R8,g.terr)
	if in_tex==null:
		in_tex=ImageTexture.create_from_image(im); terr_tex=ImageTexture.create_from_image(tm)
		RenderingServer.global_shader_parameter_set("g_indoor",in_tex); RenderingServer.global_shader_parameter_set("g_terrain",terr_tex)
	else: in_tex.update(im); terr_tex.update(tm)
	g.indoor_dirty=false

func update(p:Vector3,bld:int,lv:int,budget:=2)->void:
	focus=p
	if g.indoor_dirty: refresh_maps(); section_dirty=true
	if not g.dirty.is_empty(): snapshot=null
	for k in g.dirty.keys():
		g.dirty.erase(k)
		if chunks.has(k): _mesh_job(k)
	var cx:=int(p.x)>>4; var cy:=int(p.z)>>4
	radius=9 if perspective else R
	var extra:=7
	for rad in radius+1:
		if budget<=0 and rad<=R: break
		for y in range(cy-rad,cy+rad+1): for x in range(cx-rad,cx+rad+1):
			if maxi(absi(x-cx),absi(y-cy))!=rad or x<0 or y<0 or x>=Grid.W/16 or y>=Grid.H/16: continue
			var k:=Grid.ck(x,y)
			if rad<=R and budget>0:
				if not chunks.has(k): _load(x,y,k); budget-=1
				elif not chunks[k].has_meta("detail"): _details(x,y,k,chunks[k]); budget-=1
			elif rad>R and not chunks.has(k):
				if extra<=0: break
				_load(x,y,k,true); extra-=1
	for k in chunks.keys():
		var x:int=k%128; var y:int=k/128
		if maxi(absi(x-cx),absi(y-cy))>radius+1: _unload(k)
	for k in jobs.keys():
		var j:Dictionary=jobs[k]
		if WorkerThreadPool.is_task_completed(j.id):
			WorkerThreadPool.wait_for_task_completion(j.id); jobs.erase(k)
			if chunks.has(k) and not g.dirty.has(k):
				var old=chunks[k].get_node_or_null("geo")
				if old: old.name="old"; old.queue_free()
				if not j.out[0].is_empty():
					var m:=ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,j.out[0]); m.surface_set_material(0,Lib.mat("world")); var mi:=MeshInstance3D.new(); mi.name="geo"; mi.mesh=m; chunks[k].add_child(mi)
	_section(bld,lv)
	_lamps()

func pending()->int: return jobs.size()
func _mesh_job(k:int)->void:
	if jobs.has(k): g.dirty[k]=true; return
	if snapshot==null: snapshot=ChunkMesh.Geometry.new(g)
	var out:=[[]]; var x:int=k%128; var y:int=k/128; var gr:=snapshot
	jobs[k]={"out":out,"id":WorkerThreadPool.add_task(func(): out[0]=ChunkMesh.new().build(gr,x,y))}

func _load(x:int,y:int,k:int,far_only:=false)->void:
	var n:=Node3D.new(); n.name="c%d"%k; add_child(n); chunks[k]=n; _mesh_job(k)
	var t:=MeshInstance3D.new()
	if not g.ridge.is_empty() and Rect2i(g.ridge_at,Vector2i(Grid.RWIDTH,Grid.RDEPTH)).intersects(Rect2i(x*16,y*16,16,16)):
		t.mesh=_slope(x*16,y*16)
	else:
		var pm:=PlaneMesh.new(); pm.size=Vector2(16,16); t.mesh=pm
		t.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.material_override=Lib.mat("terrain"); t.position=Vector3(x*16+8,0,y*16+8); n.add_child(t)
	# trees
	var by:={}
	for tr in tree_by.get(k,[]):
		if tr[5]<=0.0: continue
		var key:=int(tr[0])*10+int(tr[4]*10.0)%4
		if not by.has(key): by[key]=[]
		by[key].append(Transform3D(Basis(Vector3.UP,tr[4]).scaled(Vector3.ONE*tr[3]),Vector3(tr[1],g.altitude(tr[1],tr[2]),tr[2])))
	for key in by: _multi(n,Plants.tree(key/10,key%10),by[key],[],true)
	if not far_only: _details(x,y,k,n)
func _details(x:int,y:int,k:int,n:Node3D)->void:
	n.set_meta("detail",true)
	# ground cover: more of it appears as the overgrowth value rises
	var R2:=RandomNumberGenerator.new(); R2.seed=k*31+7; var gr:=[[],[],[],[]]; var gc:=[[],[],[],[]]
	for q in 520:
		var px:=x*16+R2.randf()*16.0; var pz:=y*16+R2.randf()*16.0; var i:=Grid.ci(clampi(int(px),0,Grid.W-1),clampi(int(pz),0,Grid.W-1)); var tt:=g.terr[i]; var th:=R2.randf()
		if not grass_site(px,pz) or g.altitude(px,pz)>9.: continue
		var nz:=Lib.noise_img.get_pixel(int(px*.11*256.0)%256,int(pz*.11*256.0)%256).g; var kind:=0
		if tt<=3: th=th*.95-.25+(nz-.5)*1.6; kind=1 if tt==1 and R2.randf()<.6 else (3 if tt==3 and R2.randf()<.6 else (2 if R2.randf()<.18 else 0))
		else: th=.86+th*.9; kind=0 if R2.randf()<.6 else 2
		if th>1.5: continue
		var s:=R2.randf_range(.55,1.15); gr[kind].append(Transform3D(Basis(Vector3.UP,R2.randf()*TAU).scaled(Vector3(s,s*R2.randf_range(.8,1.2),s)),Vector3(px,g.altitude(px,pz),pz))); gc[kind].append(Color(th,0,0,0))
	for q in 4: if gr[q].size()>0: _multi(n,Plants.tuft(q),gr[q],gc[q],false)
	for yy in range(y*16,y*16+16): for xx in range(x*16,x*16+16): for l in Grid.LV:
		var i:=Grid.ci(xx,yy,l)
		for o in g.at.get(i,[]): if o.x==xx and o.y==yy: _obj(o,n)
		if g.en[i] in [Grid.DOOR,Grid.GARAGE,Grid.GATE]: _door(i*2,n)
		if g.ew[i] in [Grid.DOOR,Grid.GARAGE,Grid.GATE]: _door(i*2+1,n)
	for s in signs:
		if int(s[1].x)>>4==x and int(s[1].z)>>4==y:
			var lb:=Label3D.new(); lb.text=s[0].to_upper(); lb.font=_sign_font(); lb.font_size=48; var tw:float=lb.font.get_string_size(lb.text,0,-1,48).x; lb.pixel_size=minf(.021,s[4]*.9/tw); lb.outline_size=0; var group:=Node3D.new(); n.add_child(group); var owner_cell:=Grid.ci(int(s[1].x),int(s[1].z+(.6 if s[2]!=0.0 else -.6))); shop_nodes[group]=g.bld[owner_cell]; group.visible=in_bld!=shop_nodes[group]; _board(group,s,tw*lb.pixel_size+.5); lb.modulate=Color.html(s[3]); lb.shaded=false; lb.modulate=lb.modulate.darkened(.12); lb.double_sided=false; lb.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; lb.position=s[1]+Vector3(0,0,.12 if s[2]==0.0 else -.12); lb.position.y=2.86; lb.rotation.y=s[2]; group.add_child(lb)
	_paint(x,y,n)

func _slope(x:int,z:int)->ArrayMesh:
	var vertices:=PackedVector3Array(); var normals:=PackedVector3Array(); var indices:=PackedInt32Array()
	for j in 17:
		for i in 17:
			var a:=x+i; var b:=z+j
			vertices.append(Vector3(i-8,g.altitude(a,b),j-8))
			normals.append(Vector3(g.altitude(a-1,b)-g.altitude(a+1,b),2,g.altitude(a,b-1)-g.altitude(a,b+1)).normalized())
			if i<16 and j<16:
				var k:=j*17+i
				indices.append_array([k,k+1,k+18,k,k+18,k+17])
	var data:=[]; data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices; data[Mesh.ARRAY_NORMAL]=normals; data[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

var _sf:FontFile
func _sign_font()->FontFile:
	if _sf==null: _sf=load("res://assets/fonts/NotoSansSC.ttf").duplicate(); _sf.generate_mipmaps=true
	return _sf
func _board(n:Node3D,s:Array,w:float)->void:
	var b:=MeshInstance3D.new(); var m:=BoxMesh.new(); m.size=Vector3(w,1.0,.12); b.mesh=m; b.material_override=Lib.mat("prop"); b.position=Vector3(s[1].x,2.86,s[1].z); n.add_child(b); Lib.par(b,"tint",Color([Color("2e3a34"),Color("3a2a26"),Color("28303c"),Color("3c3426")][s[0].length()%4],1))
var paint:=[]
func grass_site(px:float,pz:float)->bool:
	var x:=int(px); var y:=int(pz)
	if not Grid.inside(x,y): return false
	for j in range(y-1,y+2):
		for k in range(x-1,x+2):
			var i:=Grid.ci(k,j)
			if g.terr[i]>3 or g.fl[i] or g.bld[i] or g.solid[i]: return false
	return true
func _paint(x:int,y:int,n:Node3D)->void:
	var r:=Rect2(x*16,y*16,16,16); var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var any:=false
	for l in paint:
		var a:=Vector2(l[0],l[1]); var b:=Vector2(l[2],l[3])
		if not r.grow(1).intersects(Rect2(a,b-a).abs().grow(.6)): continue
		var len:=a.distance_to(b); var d:=(b-a)/maxf(len,.01); var s=Vector2(-d.y,d.x)*l[4]; var seg:=len if l[5]>0 else 1.6; var stp:=len+1.0 if l[5]>0 else 3.4; var q:=0.0; var col:=Color("b89a3a") if l[5]==1 else Color("a8a79e")
		while q<len:
			for off in ([-.2,.2] if l[5]==1 else [0.0]):
				var p0=a+d*q+Vector2(-d.y,d.x)*off; var p1=a+d*minf(len,q+seg)+Vector2(-d.y,d.x)*off
				if r.has_point(a+d*(q+minf(seg,len-q)*.5)) or seg>8.0:
					var c0=p0.clamp(r.position,r.end); var c1=p1.clamp(r.position,r.end)
					if c0.distance_to(c1)<.01: continue
					any=true
					for v in [c0-s*.5,c1-s*.5,c1+s*.5,c0-s*.5,c1+s*.5,c0+s*.5]: st.set_color(Color(col,1)); st.set_normal(Vector3.UP); st.add_vertex(Vector3(v.x,.012,v.y))
			q+=stp
	if any: var mi:=MeshInstance3D.new(); mi.mesh=st.commit(); mi.material_override=Lib.mat("prop","paint"); mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(mi); Lib.par(mi,"fx",Vector4(0,.62,0,0))

func _multi(n:Node3D,mesh:Mesh,xf:Array,cu:Array,shadow:bool)->void:
	var mm:=MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D; mm.use_custom_data=cu.size()>0; mm.mesh=mesh; mm.instance_count=xf.size()
	for q in xf.size():
		mm.set_instance_transform(q,xf[q])
		if cu.size()>0: mm.set_instance_custom_data(q,cu[q])
	var mi:=MultiMeshInstance3D.new(); mi.multimesh=mm; mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(mi)

func _unload(k:int)->void:
	var n:Node3D=chunks[k]; chunks.erase(k)
	if not n.has_meta("detail"): n.queue_free(); return
	for sign in shop_nodes.keys():
		if sign.get_parent()==n: shop_nodes.erase(sign)
	for id in nodes.keys(): if nodes[id].get_parent()==n: nodes.erase(id)
	for d in doors.keys(): if doors[d].get_parent()==n: doors.erase(d)
	lamps=lamps.filter(func(l): return nodes.has(l[1].id)); n.queue_free()

static func fit(d:Dictionary,m:String)->Vector3:
	var a:=Lib.aabb(m).size; var s:=float(d.h)/a.y if float(d.h)>0.0 else 1e9; var fx:=float(d.w)*.94/a.x; var fz:=float(d.d)*.96/a.z
	if float(d.h)<=0.0 or d.has("thin"): s=minf(s,minf(fx,fz)) if not d.has("thin") else s; return Vector3.ONE*s
	s=minf(s,minf(fx,fz)*1.35); return Vector3(minf(s*1.3,fx) if fx>s else fx,minf(s*1.35,float(d.h)/a.y),minf(s*1.15,fz) if fz>s else fz)

func _obj(o:WObj,n:Node3D)->void:
	var d:=o.d()
	if d.is_empty() or nodes.has(o.id): return
	var root:=Node3D.new(); root.position=o.pos(); root.rotation.y=o.r*PI*.5; n.add_child(root); nodes[o.id]=root
	if d.model!="-":
		var m:=o.model(); var mi:=MeshInstance3D.new(); mi.mesh=Lib.mesh(m); mi.scale=fit(d,m); mi.name="m"; root.add_child(mi)
		var a:=Lib.aabb(m); var dep:=a.size.z*mi.scale.z
		if not o.centre and int(d.block)>0 and not o.has("bullseye"): mi.position.z=-float(d.d)*.5+dep*.5+.09
		if d.has("tint"): Lib.par(mi,"tint",Color(d.tint,.82))
		var decay:=.12+.03*float(o.v%5); Lib.par(mi,"fx",Vector4(0,decay+(.25 if d.has("out") else 0.0),0,0)); mi.set_meta("fx",Vector4(0,decay,0,0))
		if d.has("topm"):
			var t:=MeshInstance3D.new(); t.mesh=Lib.mesh(d.topm); t.scale=Vector3.ONE*float(d.get("toph",.4))/Lib.aabb(d.topm).size.y; t.position=Vector3(0,float(d.top),mi.position.z); t.name="t"; root.add_child(t)
	elif d.has("pole"):
		var b:=Plants.B.new(); b.tube(Vector3(0,0,0),Vector3(0,7.4,0),.13,.1,Color("5a4636")); b.tube(Vector3(0,6.7,-1.1),Vector3(0,6.7,1.1),.06,.06,Color("5a4636")); b.tube(Vector3(.25,5.7,0),Vector3(.25,6.4,0),.17,.17,Color("7a8084"))
		# Segment the line so it sags between poles. Mask only foreground sections,
		# leaving the pole and crossarm intact.
		var line:=Plants.B.new()
		for q in [-1.0,1.0]:
			var previous:=Vector3(0,6.85,q)
			for idx in range(1,13):
				var u:=idx/12.0
				var dest:=Vector3(u*34.0,6.85-3.4*u*(1.0-u),q)
				line.tube(previous,dest,.017,.017,Color("5d6262"))
				previous=dest
		var wire_mesh:=ArrayMesh.new()
		var cable:=Lib.mat("prop","cable"); cable.set_shader_parameter("linework",1.)
		line.add(wire_mesh,cable); var wire:=MeshInstance3D.new(); wire.mesh=wire_mesh; wire.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(wire)
		var mm:=ArrayMesh.new(); b.add(mm,Lib.mat("prop")); var mi:=MeshInstance3D.new(); mi.mesh=mm; mi.name="m"; root.add_child(mi)
	elif d.has("farm"): _plot(o,root)
	if d.has("light") or d.has("fire") or d.has("tv"):
		var L:=OmniLight3D.new(); L.name="L"; var big:=int(d.get("light",0)); L.omni_range=[7.0,7.5,14.0,13.0][clampi(big,0,3)]; L.light_energy=0.0; L.light_color=Color(1,.6,.26) if big==3 else (Color(1,.82,.56) if big>0 else Color(1,.55,.2)); L.position.y=float(d.get("lh",.8)); L.omni_attenuation=1.1; L.light_specular=0.0; L.visible=false
		if big==3: L.position.z=1.6
		if d.has("tv"): L.light_color=Color(.5,.66,1); L.position.z=.8; L.omni_range=5.0
		root.add_child(L); lamps.append([L,o])
	_vis(o)

func _plot(o:WObj,root:Node3D)->void:
	for c in root.get_children(): c.queue_free()
	var soil:=MeshInstance3D.new(); var bx:=BoxMesh.new(); bx.size=Vector3(.92,.1,.92); soil.mesh=bx; soil.material_override=Lib.mat("prop"); soil.position.y=.03; Lib.par(soil,"tint",Color(Color("4a3828") if o.st.get("moist",0.0)<35.0 else Color("33261a"),1.0)); root.add_child(soil)
	if not o.st.has("crop"): return
	var nm:Dictionary={"tomato":"Tomato","potato":"Beet","carrot":"Carrot","cabbage":"Lettuce","corn":"Corn","pumpkin":"Pumpkin","wheat":"Wheat"}; var s:=clampi(int(o.st.get("stage",0.0))+1,1,4); var m:="cp_%s_%d"%[nm[o.st.crop],s]
	if not Lib.has(m): return
	var a:=Lib.aabb(m).size; var tall:float={"corn":2.0,"wheat":1.05,"tomato":1.2,"pumpkin":.6}.get(o.st.crop,.5)*[.25,.5,.8,1.0][s-1]
	var c:=MeshInstance3D.new(); c.mesh=Lib.mesh(m); c.scale=Vector3.ONE*tall/maxf(a.y,.05); var mx:=maxf(a.x,a.z)*c.scale.x
	if mx>1.15: c.scale*=1.15/mx
	c.position.y=.06; Lib.par(c,"tint",Color(Color("8a7440"),.8 if o.st.get("health",100.0)<=0.0 else 0.0)); root.add_child(c)

func refresh_obj(o:WObj)->void:
	if nodes.has(o.id):
		if o.has("farm"): _plot(o,nodes[o.id])
		else: var p=nodes[o.id].get_parent(); _drop(o.id); _obj(o,p)
func _drop(id:int)->void:
	tabletops.erase(id)
	if nodes.has(id): nodes[id].queue_free(); nodes.erase(id); lamps=lamps.filter(func(l): return l[1].id!=id)
func _vis(o:WObj)->void:
	if not nodes.has(o.id): return
	var tile:=Grid.ci(o.x,o.y,o.l)
	var b:=g.bld[tile%Grid.N]
	if b==in_bld:
		nodes[o.id].visible=o.l==in_lv and (show_rooms.has(g.room[tile]) or g.room[tile]==0)
		nodes[o.id].visible=nodes[o.id].visible and section[(tile%Grid.N)*SECTION_CHANNELS]>0
		if o.l==in_lv and not nodes[o.id].visible and int(o.d().block)>0:
			for c in o.cells():
				if section[(c%Grid.N)*SECTION_CHANNELS]>0: nodes[o.id].visible=true; break
	else: nodes[o.id].visible=(b==0 and o.l==0) or (b!=0 and not g.roofed[tile])
	if nodes[o.id].visible and b==in_bld and o.def in ["table","roundtable","coffeetable","diningtable","counter","desk","shopshelf","pharmshelf","metalshelf","bookshelf","clothesrack","firerack"]:
		tabletops[o.id]=o
	if nodes[o.id].visible and b==in_bld and o.def=="coffeetable" and not nodes[o.id].has_node("rug"): _rug(o,nodes[o.id])

# Items rest on a surface only while they really exist in its storage.
func display_items(game:Game)->void:
	if game.real<next_display: return
	next_display=game.real+.38
	for id in tabletops:
		if not nodes.has(id): continue
		var o:WObj=tabletops[id]
		var root:Node3D=nodes[id]
		if not root.visible: continue
		var box:=game.box_of(o)
		var shelf:=o.def.ends_with("shelf") or o.def in ["clothesrack","firerack"]
		var limit:=18 if shelf else (3 if o.size().x>1 or o.size().y>1 else 2)
		var signature:=hash(box.items.slice(0,limit).map(func(i): return [i.id,i.n]))
		if root.get_meta("contents",-1)==signature: continue
		root.set_meta("contents",signature)
		var old:=root.get_node_or_null("display")
		if old: root.remove_child(old); old.queue_free()
		if box.items.is_empty(): continue
		var group:=Node3D.new(); group.name="display"; root.add_child(group)
		if shelf:
			var m:MeshInstance3D=root.get_node("m")
			group.position=m.position; group.scale=m.scale
			_stock_shelf(o,box,group); continue
		var q:=0
		for i in box.items.slice(0,limit):
			var model:String=i.d().model
			if not Lib.has(model) or i.cat() in ["cloth","gun","bag"] or i.weight()>6.0: continue
			var bounds:=Lib.aabb(model); var span:=bounds.size
			var longest:=maxf(span.x,maxf(span.y,span.z))
			if longest<.001: continue
			var shape:=MeshInstance3D.new(); shape.mesh=Lib.mesh(model)
			var scale_:float=clampf(float(i.g("fit",.23)),.16,.29)/longest
			var yaw:=float((o.v+q*97)%100)*.021-1.0
			var basis_:=Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_)
			var anchor:=Vector3((q-1)*.32 if limit==3 else (q-.5)*.32,float(o.g("top",.75)),.055 if q%2 else -.05)
			if shelf:
				anchor=Vector3((q%3-1)*.242,float(o.g("h"))*(.15+.27*floorf(q/3.0)),.02)
			shape.transform=Transform3D(basis_,anchor-basis_*Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z))
			shape.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if i.colour().a>.0: Lib.par(shape,"tint",Color(i.colour(),.8))
			group.add_child(shape); q+=1

func _rug(o:WObj,root:Node3D)->void:
	var mesh:=PlaneMesh.new(); mesh.size=Vector2(2.34,1.68)
	var rn:=g.room[Grid.ci(o.x,o.y,o.l)]
	for dx in [-1,0,1]:
		for dz in [-1,0,1]:
			if g.room[Grid.ci(o.x+dx,o.y+dz,o.l)]!=rn: return
	var rug:=MeshInstance3D.new(); rug.mesh=mesh; rug.name="rug"
	rug.position.y=.041; rug.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=Lib.mat("woven",str(o.v%4))
	mat.set_shader_parameter("base",Vector3(.21,.055,.037) if o.v%2==0 else Vector3(.038,.116,.136))
	rug.material_override=mat; root.add_child(rug)


func _lamps()->void:
	for e in lamps:
		if not nodes.has(e[1].id): continue
		var o:WObj=e[1]; var d:=o.d(); var on:=false; var en:=1.5
		if d.has("fire"): on=float(o.st.get("fuel",0.0))>0.0 and o.st.get("lit",false); en=2.6+.5*sin(Time.get_ticks_msec()*.011+o.id)+.3*sin(Time.get_ticks_msec()*.023)
		elif d.has("street"): on=night>.25 and power.call(o) and o.v%7!=0 and (o.v%11!=0 or fmod(Time.get_ticks_msec()*.001+o.v,3.1)>.4); en=9.0
		elif d.has("tv"): on=o.st.get("on",false) and power.call(o); en=1.2+.4*sin(Time.get_ticks_msec()*.017)
		else: on=o.st.get("on",false) and power.call(o); en=1.5
		var L:OmniLight3D=e[0]; L.visible=on; L.light_energy=en
		var m=nodes[o.id].get_node_or_null("m")
		if m and m.get_meta("em",false)!=on: m.set_meta("em",on); var f:Vector4=m.get_meta("fx",Vector4()); f.x=1.6 if on else 0.0; Lib.par(m,"fx",f)

# ---- doors --------------------------------------------------------------------------------------------------
func _door(k:int,n:Node3D)->void:
	if doors.has(k): doors[k].free(); doors.erase(k)
	var kd:=g.kind(k); var r:=g.rec(k)
	if not kd in [Grid.DOOR,Grid.GARAGE,Grid.GATE] or r.broken: return
	var c:=Grid.cell_of(k>>1); var w:=(k&1)==1; var p:=Node3D.new(); n.add_child(p); doors[k]=p; var h:=2.08 if kd==Grid.DOOR else (2.42 if kd==Grid.GARAGE else 1.25)
	p.position=Vector3(c.x,c.z*3.0+g.altitude(c.x,c.y),c.y); p.rotation.y=-PI*.5 if w else 0.0
	var mi:=MeshInstance3D.new(); mi.name="d"; mi.mesh=_door_mesh(kd,h); p.add_child(mi)
	var ext:=g.room[k>>1]==0 or g.room[(k>>1)-(1 if w else Grid.W)]==0; var col:Color=[Color("6e5a48"),Color("7a4a3a"),Color("4e5e58"),Color("5a5a64"),Color("8a8478")][(k>>1)%5] if ext else Color("a89880")
	if kd==Grid.GARAGE: col=Color("a8a69c")
	Lib.par(mi,"tint",Color(col,1)); Lib.par(mi,"fx",Vector4(0,.2,0,0)); _swing(k,true); _door_visibility(k)
func _door_mesh(kd:int,h:float)->ArrayMesh:
	var key:="door%d"%kd
	if Lib.meshes.has(key): return Lib.meshes[key]
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box:=func(a:Vector3,b:Vector3,c:Color):
		var bm:=BoxMesh.new(); bm.size=b-a; var ar:=bm.get_mesh_arrays(); var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		for i in ix: st.set_color(c); st.set_normal(ar[Mesh.ARRAY_NORMAL][i]); st.add_vertex(ar[Mesh.ARRAY_VERTEX][i]+(a+b)*.5)
	if kd==Grid.GARAGE:
		for q in 6: box.call(Vector3(0,q*h/6,-.03),Vector3(1,(q+1)*h/6-.03,.03),Color(.72,.72,.72))
	elif kd==Grid.GATE:
		for q in 5: box.call(Vector3(.06+q*.18,.1,-.025),Vector3(.2+q*.18,h,.025),Color(.72,.72,.72))
		box.call(Vector3(.05,.3,-.05),Vector3(.95,.42,.05),Color(.6,.6,.6)); box.call(Vector3(.05,.9,-.05),Vector3(.95,1.02,.05),Color(.6,.6,.6))
	else:
		box.call(Vector3(.09,0,-.03),Vector3(.91,h,.03),Color(.7,.7,.7))
		for q in [[.15,.42],[1.05,1.85]]: for z in [[.18,.46],[.54,.82]]: box.call(Vector3(z[0],q[0] if q[0]>1 else .2,-.042),Vector3(z[1],q[1] if q[0]>1 else .9,.042),Color(.58,.58,.58))
		box.call(Vector3(.80,.98,-.09),Vector3(.87,1.05,.09),Color(.9,.82,.5,.6))
	var m:=st.commit(); m.surface_set_material(0,Lib.mat("prop")); Lib.meshes[key]=m; return m
func _swing(k:int,snap:bool)->void:
	if not doors.has(k): return
	var d:Node3D=doors[k].get_node("d"); var op:bool=g.rec(k).open; var kd:=g.kind(k); var prop:="rotation:y"; var to:=-PI*.47 if op else 0.0
	if kd==Grid.GARAGE: prop="position:y"; to=2.25 if op else 0.0
	else: d.position.x=.0
	if snap: d.set_indexed(prop,to)
	else: create_tween().set_trans(Tween.TRANS_QUAD).tween_property(d,prop,to,.22)
func _edge_changed(k:int)->void:
	if in_bld>0: section_dirty=true
	var c:=Grid.cell_of(k>>1); var ck:=Grid.ck(c.x>>4,c.y>>4)
	if not chunks.has(ck): return
	if g.kind(k) in [Grid.DOOR,Grid.GARAGE,Grid.GATE] and not g.rec(k).broken:
		if doors.has(k): _swing(k,false)
		else: _door(k,chunks[ck])
	elif doors.has(k): doors[k].queue_free(); doors.erase(k)

func _stock_shelf(o:WObj,box:ItemBox,parent:Node3D)->void:
	var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width:=int(o.d().w); var cols:=3*width
	var slot:=0; var max_slots:=4*cols
	var palette:=[Color("b97647"),Color("a14735"),Color("557b72"),Color("d7b26c"),Color("6084a1"),Color("d8d4bd")]
	for item in box.items:
		var copies:=mini(3,item.n)
		for copy in copies:
			if slot>=max_slots: break
			var col:=slot%cols; var level:=(slot/cols+1)%4
			var base:=Vector3((col-(cols-1)*.5)*.292,.129+level*.45,.035)
			var index:=absi(hash([item.id,o.id,slot]))
			var paint:Color=palette[index%palette.size()]
			if o.def=="bookshelf" or item.cat()=="book":
				for j in 4:
					var h:=.225+.018*((index+j)%5)
					Lib._slab(st,base+Vector3((j-1.5)*.068,h*.5,0),Vector3(.061,h,.29),palette[(j+index)%6])
					Lib._slab(st,base+Vector3((j-1.5)*.068,h*.68,0),Vector3(.063,.023,.294),Color("eddda3"))
			elif item.cat()=="cloth":
				for j in 3: Lib._slab(st,base+Vector3(.0,.04+j*.079,.0),Vector3(.265,.073,.41),paint.lightened(.12*j))
			elif item.cat() in ["water","med","food"]:
				for j in 2:
					var pos:=base+Vector3(.0,.0,.13 if j else -.15)
					var h:=.22+.04*(index%3)
					Lib._slab(st,pos+Vector3.UP*h*.5,Vector3(.18,h,.18),Color("e5e2cf") if item.cat()=="med" else paint)
					Lib._slab(st,pos+Vector3.UP*h*.45,Vector3(.19,.078,.19),Color("bd4837") if item.cat()=="med" else Color("ffdfaa"))
					Lib._slab(st,pos+Vector3.UP*(h+.023),Vector3(.122,.045,.122),Color("34474d"))
			else:
				var h:=.22+.04*(index%4)
				Lib._slab(st,base+Vector3.UP*h*.5,Vector3(.27,h,.49),paint)
				Lib._slab(st,base+Vector3.UP*h*.5,Vector3(.068,h+.009,.50),Color("dabc8e"))
				Lib._slab(st,base+Vector3(.053,h*.65,0),Vector3(.14,.079,.505),Color("e4dfce"))
			slot+=1
	var mesh_:=st.commit(); mesh_.surface_set_material(0,Lib.mat("prop"))
	var goods:=MeshInstance3D.new(); goods.mesh=mesh_; parent.add_child(goods)
