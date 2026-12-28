class_name Nav extends RefCounted
## Movement rules shared by every walker, an A* graph for long routes, and a flow field for crowds chasing one target.
var g:Grid
var _graph:=AStar3D.new()
var star:Nav:
	get: return self
var regional:=false
var ready_cells:={}
const SIDE:=32
func has_point(i:int)->bool:
	if not regional: return _graph.has_point(i)
	if i<0 or i>=Grid.N*Grid.LV or g.solid[i]!=0: return false
	var c:=Grid.cell_of(i)
	return Grid.inside(c.x,c.y) and g.walkable(c.x,c.y,c.z)
func get_point_count()->int: return _graph.get_point_count()
func get_point_ids()->PackedInt64Array: return _graph.get_point_ids()
func get_point_connections(i:int)->PackedInt64Array:
	if not regional: return _graph.get_point_connections(i)
	var out:=PackedInt64Array()
	if not has_point(i): return out
	var c:=Grid.cell_of(i)
	for d in 4:
		var lv:=cross(c.x,c.y,c.z,d,true)
		if lv>=0: out.append(Grid.ci(c.x+Grid.DX[d],c.y+Grid.DY[d],lv))
	return out
func _span(a:int,b:int,pad:int)->void:
	var u:=Grid.cell_of(a); var v:=Grid.cell_of(b)
	for y in range(maxi(0,mini(u.y,v.y)/SIDE-pad),mini(Grid.H/SIDE,maxi(u.y,v.y)/SIDE+1+pad)):
		for x in range(maxi(0,mini(u.x,v.x)/SIDE-pad),mini(Grid.W/SIDE,maxi(u.x,v.x)/SIDE+1+pad)):
			region(Vector2i(x,y))
func get_id_path(a:int,b:int,partial:=false)->PackedInt64Array:
	if not has_point(a) or not has_point(b): return PackedInt64Array()
	if regional: _span(a,b,1)
	var result:=_graph.get_id_path(a,b,partial)
	if regional and result.is_empty() and not partial:
		_span(a,b,3); result=_graph.get_id_path(a,b,false)
	return result
func get_point_path(a:int,b:int,partial:=false)->PackedVector3Array:
	if not has_point(a) or not has_point(b): return PackedVector3Array()
	if regional: _span(a,b,1)
	var result:=_graph.get_point_path(a,b,partial)
	if regional and result.is_empty() and not partial:
		_span(a,b,3); result=_graph.get_point_path(a,b,false)
	return result
func begin_local()->void:
	regional=true; _graph.reserve_space(80000); g.nav_dirty.clear()
func region(tile:Vector2i)->void:
	if not regional or ready_cells.has(tile): return
	ready_cells[tile]=true
	var x0:=tile.x*SIDE; var y0:=tile.y*SIDE
	var special:=PackedInt32Array()
	var width:=Grid.W
	for l in Grid.LV:
		for y in range(maxi(1,y0),mini(Grid.H-1,y0+SIDE)):
			var row:=l*Grid.N+y*width
			for x in range(maxi(1,x0),mini(width-1,x0+SIDE)):
				var i:=row+x
				if g.solid[i]!=0 or (l>0 and not g.fl[i] and not g.stair[i]) or (l==0 and g.terr[i]==30 and not g.fl[i]): continue
				_graph.add_point(i,Vector3(x+.5,l*3.,y+.5))
				if _graph.has_point(i-1) and (not g.bw[i] or _open(i*2+1,true)): _graph.connect_points(i-1,i)
				if _graph.has_point(i-width) and (not g.bn[i] or _open(i*2,true)):
					if g.stair[i-width]&7!=4 or g.stair[i-width]&8: _graph.connect_points(i-width,i)
				if x==x0+SIDE-1 or y==y0+SIDE-1 or g.stair[i]!=0: special.append(i)
	for i in special:
		var c:=Grid.cell_of(i)
		for d in 4: _link(i,c.x,c.y,c.z,d)
var cache:={}
var cache_t:=0.0
var budget:=0
var ff_dir:=PackedByteArray()
var ff_org:=Vector2i(-999,-999)
var ff_l:=0
var ff_task:=-1
var ff_out:=PackedByteArray()
var ff_norg:=Vector2i()
var ff_nl:=0
const FW:=80
func _init(gr:Grid)->void: g=gr
var progress:=0
func build(heartbeat:=Callable())->void:
	_graph.clear(); _graph.reserve_space(Grid.N+Grid.N/10)
	var width:=Grid.W; var height:=Grid.H; var n:=Grid.N
	var solid:=g.solid; var floor_cells:=g.fl; var stairs:=g.stair; var terrain:=g.terr
	var north:=g.bn; var west:=g.bw
	var ramp_ends:=PackedInt32Array()
	# Add each ordinary edge once, when its southern/eastern endpoint exists.
	for l in Grid.LV:
		for y in range(1,height-1):
			if y%32==0:
				progress=int(74.*y/height) if l==0 else int(74.+13.*(l-1+float(y)/height))
				if heartbeat.is_valid(): heartbeat.call()
			var row:=l*n+y*width
			for x in range(1,width-1):
				var i:=row+x
				if solid[i]!=0: continue
				if l==0:
					if terrain[i]==30 and floor_cells[i]==0: continue
				elif floor_cells[i]==0 and stairs[i]==0: continue
				_graph.add_point(i,Vector3(x+.5,l*3.,y+.5))
				if x>1 and _graph.has_point(i-1) and (west[i]==0 or _open(i*2+1,true)): _graph.connect_points(i-1,i)
				if y>1 and _graph.has_point(i-width) and (north[i]==0 or _open(i*2,true)):
					if stairs[i-width]&7!=4 or stairs[i-width]&8: _graph.connect_points(i-width,i)
				if stairs[i]!=0: ramp_ends.append(i)
	for i in ramp_ends:
		var c:=Grid.cell_of(i)
		for d in 4: _link(i,c.x,c.y,c.z,d)
	g.nav_dirty.clear(); progress=100
func _link(i:int,x:int,y:int,l:int,d:int)->void:
	var nl:=cross(x,y,l,d,true)
	if nl<0: return
	var j:=Grid.ci(x+Grid.DX[d],y+Grid.DY[d],nl)
	if _graph.has_point(j): _graph.connect_points(i,j)
func flush()->void:
	if g.nav_dirty.is_empty(): return
	var seen:={}
	for i in g.nav_dirty:
		var c:=Grid.cell_of(i)
		for q in [[0,0],[1,0],[-1,0],[0,1],[0,-1]]: if Grid.inside(c.x+q[0],c.y+q[1]): seen[Grid.ci(c.x+q[0],c.y+q[1],c.z)]=true
	g.nav_dirty.clear(); cache.clear()
	for i in seen:
		var c:=Grid.cell_of(i)
		if regional and not ready_cells.has(Vector2i(c.x/SIDE,c.y/SIDE)): continue
		var ok:=g.solid[i]==0 and g.walkable(c.x,c.y,c.z)
		if _graph.has_point(i): _graph.remove_point(i)
		if ok: _graph.add_point(i,Vector3(c.x+.5,c.z*3.0,c.y+.5))
	for i in seen: if _graph.has_point(i): var c:=Grid.cell_of(i); for d in 4: _link(i,c.x,c.y,c.z,d)
## storey reached by stepping from a cell in direction d, or -1. `through` treats doors as passable (for route planning).
func cross(x:int,y:int,l:int,d:int,through:=false)->int:
	var nx:int=x+Grid.DX[d]; var ny:int=y+Grid.DY[d]
	if not Grid.inside(nx,ny): return -1
	var s:=g.stair[l*Grid.N+y*Grid.W+x]; var o:=l*Grid.N; var j:=ny*Grid.W+nx
	if s&7==4 and d==(0 if s&8 else 2) and l<Grid.LV-1:
		return l+1 if g.solid[o+Grid.N+j]==0 and g.walkable(nx,ny,l+1) and _open(Grid.edge_key(x,y,l+1,d),through) else -1
	if l>0 and g.fl[o+j]==0:
		var t:=g.stair[o-Grid.N+j]
		if t&7==4 and d==(2 if t&8 else 0) and _open(Grid.edge_key(x,y,l,d),through): return l-1
		return -1
	if not _open(Grid.edge_key(x,y,l,d),through) or g.solid[o+j]!=0 or not g.walkable(nx,ny,l): return -1
	return l
func _open(k:int,through:bool)->bool:
	if not g.blocked(k): return true
	return through and g.kind(k) in [Grid.DOOR,Grid.GARAGE,Grid.GATE] and int(g.edges.get(k,{}).get("plank",0))==0
## Slides a circle through the lattice. Returns (x, z, storey, blocked edge direction or -1).
func move(px:float,pz:float,l:int,dx:float,dz:float,r:float,precise:=false)->Vector4:
	var hit:=-1.0; var cx:=int(px); var cy:=int(pz)
	if dx!=0.0:
		var nx:=px+dx; var e:=nx+(r if dx>0 else -r); var c1:=int(e); var d:=1 if dx>0 else 3
		if c1!=cx:
			var res:=cross(cx,cy,l,d); var ok:=res>=0
			if precise and l==0 and _trunk(cx+Grid.DX[d],cy) and not g.blocked(Grid.edge_key(cx,cy,l,d)): ok=true; res=l
			if ok:
				for q in [pz-r*.8,pz+r*.8]:
					if int(q)!=cy and _corner(cx,int(q),l,d) and not (precise and l==0 and not g.blocked(Grid.edge_key(cx,int(q),l,d)) and _trunk(cx+Grid.DX[d],int(q))): ok=false
			if not ok: nx=(cx+1-r-.001) if dx>0 else (cx+r+.001); hit=d
			elif int(nx)!=cx: l=res
		if precise and l==0 and _hits_trunk(nx,pz,r): nx=px
		px=nx; cx=int(px)
	if dz!=0.0:
		var nz:=pz+dz; var e:=nz+(r if dz>0 else -r); var c1:=int(e); var d:=0 if dz>0 else 2
		if c1!=cy:
			var res:=cross(cx,cy,l,d); var ok:=res>=0
			if precise and l==0 and _trunk(cx,cy+Grid.DY[d]) and not g.blocked(Grid.edge_key(cx,cy,l,d)): ok=true; res=l
			if ok:
				for q in [px-r*.8,px+r*.8]:
					if int(q)!=cx and _corner(int(q),cy,l,d) and not (precise and l==0 and not g.blocked(Grid.edge_key(int(q),cy,l,d)) and _trunk(int(q),cy+Grid.DY[d])): ok=false
			if not ok: nz=(cy+1-r-.001) if dz>0 else (cy+r+.001); hit=d
			elif int(nz)!=cy: l=res
		if precise and l==0 and _hits_trunk(px,nz,r): nz=pz
		pz=nz
	return Vector4(px,pz,l,hit)
func _trunk(x:int,y:int)->bool:
	var i:=Grid.ci(x,y)
	return g.trunks.has(i) and g.trunks[i][5]>0 and not g.at.has(i)
func _hits_trunk(x:float,y:float,r:float)->bool:
	if not _trunk(int(x),int(y)): return false
	var tree:Array=g.trunks[Grid.ci(int(x),int(y))]
	return Vector2(x-tree[1],y-tree[2]).length()<r+.14*tree[3]
func _corner(x:int,y:int,l:int,d:int)->bool:
	if not Grid.inside(x,y) or g.stair[Grid.ci(x,y,l)]: return false
	return g.blocked(Grid.edge_key(x,y,l,d)) or g.solid[Grid.ci(x+Grid.DX[d],y+Grid.DY[d],l)]!=0
## true when a walker can go straight from a to b
func clear(ax:float,az:float,bx:float,bz:float,l:int)->bool:
	var n:=int(Vector2(bx-ax,bz-az).length()*2.5)+1; var x:=int(ax); var y:=int(az)
	for q in range(1,n+1):
		var f:=float(q)/n; var nx:=int(lerpf(ax,bx,f)); var ny:=int(lerpf(az,bz,f))
		if nx==x and ny==y: continue
		if nx!=x and ny!=y:
			if cross(x,y,l,1 if nx>x else 3)!=l or cross(nx,y,l,0 if ny>y else 2)!=l or cross(x,y,l,0 if ny>y else 2)!=l: return false
		elif nx!=x:
			if cross(x,y,l,1 if nx>x else 3)!=l: return false
		elif cross(x,y,l,0 if ny>y else 2)!=l: return false
		x=nx; y=ny
	return true
func near_free(x:int,y:int,l:int,rad:=4)->int:
	for r in rad+1:
		for dy in range(-r,r+1): for dx in range(-r,r+1):
			if maxi(absi(dx),absi(dy))==r and Grid.inside(x+dx,y+dy): var i:=Grid.ci(x+dx,y+dy,l); if has_point(i): return i
	return -1
## Route as an array of cell centres. Costs one unit of the per-frame budget unless cached.
func path(ax:float,az:float,al:int,bx:float,bz:float,bl:int,force:=false)->PackedVector3Array:
	var a:=near_free(int(ax),int(az),al,2); var b:=near_free(int(bx),int(bz),bl,3)
	if a<0 or b<0: return PackedVector3Array()
	var ca:=Grid.cell_of(a); var key:=Vector3i(ca.x,ca.y|ca.z<<11,b)
	if cache.has(key): return cache[key]
	if budget<=0 and not force: return PackedVector3Array([Vector3.INF])
	budget-=1; var p:=get_point_path(a,b,false)
	if cache.size()>400: cache.clear()
	cache[key]=p; return p
## crowd field: direction (0..3, 4 = here, 255 = unknown) from every cell in a window toward the target
func field_update(tx:int,ty:int,tl:int)->void:
	if ff_task>=0:
		if not WorkerThreadPool.is_task_completed(ff_task): return
		WorkerThreadPool.wait_for_task_completion(ff_task); ff_task=-1; ff_dir=ff_out; ff_org=ff_norg; ff_l=ff_nl
	ff_norg=Vector2i(tx-FW/2,ty-FW/2); ff_nl=tl; var org:=ff_norg; var bn:=g.bn.duplicate(); var bw:=g.bw.duplicate(); var en:=g.en.duplicate(); var ew:=g.ew.duplicate(); var so:=g.solid.duplicate(); var fl:=g.fl.duplicate(); var te:=g.terr.duplicate(); var st:=g.stair.duplicate()
	ff_task=WorkerThreadPool.add_task(func(): ff_out=_flood(tx,ty,tl,org,bn,bw,en,ew,so,fl,te,st))
static func _flood(tx:int,ty:int,l:int,org:Vector2i,bn:PackedByteArray,bw:PackedByteArray,en:PackedByteArray,ew:PackedByteArray,so:PackedByteArray,fl:PackedByteArray,te:PackedByteArray,_st:PackedByteArray)->PackedByteArray:
	var out:=PackedByteArray(); out.resize(FW*FW); out.fill(255); var cost:=PackedInt32Array(); cost.resize(FW*FW); cost.fill(99999); var B:=[]; for q in 16: B.append(PackedInt32Array())
	var s:=(ty-org.y)*FW+tx-org.x; cost[s]=0; out[s]=4; B[0].append(s); var cur:=0; var idle:=0; var o:=l*Grid.N; var W:=Grid.W
	while idle<16:
		var q:PackedInt32Array=B[cur&15]
		if q.is_empty(): cur+=1; idle+=1; continue
		idle=0; B[cur&15]=PackedInt32Array()
		for c in q:
			if cost[c]!=cur: continue
			var x:=c%FW; var y:=c/FW; var gx:=org.x+x; var gy:=org.y+y
			for d in 4:
				var nx:int=x+Grid.DX[d]; var ny:int=y+Grid.DY[d]
				if nx<0 or ny<0 or nx>=FW or ny>=FW: continue
				var wx:=org.x+nx; var wy:=org.y+ny
				if wx<1 or wy<1 or wx>=W-1 or wy>=Grid.H-1: continue
				var i:=o+wy*W+wx
				if so[i] or (l==0 and te[wy*W+wx]==30 and fl[i]==0) or (l>0 and fl[i]==0): continue
				var bl:int; var kd:int
				match d:
					0: bl=bn[o+(gy+1)*W+gx]; kd=en[o+(gy+1)*W+gx]
					1: bl=bw[o+gy*W+gx+1]; kd=ew[o+gy*W+gx+1]
					2: bl=bn[o+gy*W+gx]; kd=en[o+gy*W+gx]
					_: bl=bw[o+gy*W+gx]; kd=ew[o+gy*W+gx]
				var k:=1
				if bl:
					match kd:
						2,8: k=6
						3: k=8
						5: k=4
						4,7: k=13
						_: continue
				var n:=ny*FW+nx
				if cur+k<cost[n]: cost[n]=cur+k; out[n]=(d+2)%4; B[(cur+k)&15].append(n)
		cur+=1
	return out
func field_dir(x:int,y:int,l:int)->int:
	if l!=ff_l or ff_dir.is_empty(): return 255
	var a:=x-ff_org.x; var b:=y-ff_org.y
	return ff_dir[b*FW+a] if a>=0 and b>=0 and a<FW and b<FW else 255

## A point by an object must be on the accessible side of the wall and off the
## target's physical footprint. AStar can be one tick behind newly parked cars.
func approach(target:Vector2,level:int,radius:float,prefer:Vector2)->Vector2:
	var best:=Vector2.INF; var cost:=INF
	var cells:=ceili(radius)
	for y in range(int(target.y)-cells,int(target.y)+cells+1):
		for x in range(int(target.x)-cells,int(target.x)+cells+1):
			if not Grid.inside(x,y): continue
			var c:=Grid.ci(x,y,level)
			if g.solid[c] or g.stair[c] or not g.walkable(x,y,level): continue
			var pos:=Vector2(x+.5,y+.5)
			if pos.distance_to(target)>radius or not g.reach(pos.x,pos.y,target.x,target.y,level): continue
			var value:=pos.distance_squared_to(prefer)
			if value<cost: best=pos; cost=value
	return best

func beside(o:WObj,preferred:Vector2)->Vector2:
	var best:=Vector2.INF
	for cell in o.cells():
		var v:=Grid.cell_of(cell)
		var approach_point:=approach(Vector2(v.x+.5,v.y+.5),o.l,1.71,preferred)
		if approach_point.distance_squared_to(preferred)<best.distance_squared_to(preferred): best=approach_point
	return best
