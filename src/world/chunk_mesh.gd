class_name ChunkMesh extends RefCounted
## Turns one 16x16 cell column of the grid into render arrays. Pure data in, arrays out: safe to run on a worker thread.
const C:=16
const T:=.07      # half wall thickness
## Never pass a mutable Grid into the worker. The simulation can replace a
## PackedArray, a window record, or even the building list while jobs are running.
## One snapshot is shared by all mesh jobs from the same revision.
class Geometry extends RefCounted:
	var fl:PackedByteArray
	var ft:PackedInt32Array
	var stair:PackedByteArray
	var room:PackedInt32Array
	var bld:PackedInt32Array
	var en:PackedByteArray
	var ew:PackedByteArray
	var blds:Array
	var rooms:Array
	var edges:Dictionary
	var heights:PackedFloat32Array
	var origin:Vector2i
	func _init(src:Grid)->void:
		heights=src.ridge; origin=src.ridge_at
		fl=src.fl.duplicate(); ft=src.ft.duplicate(); stair=src.stair.duplicate()
		room=src.room.duplicate(); bld=src.bld.duplicate()
		en=src.en.duplicate(); ew=src.ew.duplicate()
		blds=src.blds.duplicate(true)
		rooms=[{}]
		for r in range(1,src.rooms.size()): rooms.append({"t":src.rooms[r].t})
		edges=src.edges.duplicate(true)
var g:Geometry
var V:=PackedVector3Array(); var Nn:=PackedVector3Array(); var Co:=PackedColorArray(); var U:=PackedVector2Array(); var U2:=PackedVector2Array(); var I:=PackedInt32Array()
var edge_uv:=Vector2.ZERO
const TRIM:=Color(.80,.78,.72)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,col:Color,layer:int,tag:Vector2,uvs=null)->void:
	var o:=V.size(); V.append(a);V.append(b);V.append(c);V.append(d); col.a=layer/255.0
	for q in 4: Nn.append(n); Co.append(col); U2.append(tag)
	# All faces of a wall, including its trim, share one edge address.
	if tag.x>=10 and tag.x<20:
		for q in 4: U.append(edge_uv)
	elif uvs!=null: U.append_array(uvs)
	else:
		for p in [a,b,c,d]: U.append(Vector2(p.x,p.z) if absf(n.y)>.5 else (Vector2(p.x,-p.y) if absf(n.z)>.5 else Vector2(p.z,-p.y)))
	var gn:=(b-a).cross(c-a)
	if gn.dot(n)>0.0: I.append_array([o,o+2,o+1,o,o+3,o+2])
	else: I.append_array([o,o+1,o+2,o,o+2,o+3])

## axis aligned box with separate materials for its +side and -side; `west` boxes run along z
func slab(x:int,z:int,west:bool,a0:float,a1:float,y0:float,y1:float,half:float,mp:Array,mn:Array,tag:Vector2,caps:=3)->void:
	if west:
		quad(Vector3(x+half,y0,z+a1),Vector3(x+half,y0,z+a0),Vector3(x+half,y1,z+a0),Vector3(x+half,y1,z+a1),Vector3(1,0,0),mp[0],mp[1],tag)
		quad(Vector3(x-half,y0,z+a0),Vector3(x-half,y0,z+a1),Vector3(x-half,y1,z+a1),Vector3(x-half,y1,z+a0),Vector3(-1,0,0),mn[0],mn[1],tag)
		quad(Vector3(x-half,y1,z+a1),Vector3(x+half,y1,z+a1),Vector3(x+half,y1,z+a0),Vector3(x-half,y1,z+a0),Vector3(0,1,0),mp[0].darkened(.52),29 if mp[1]==29 else 28,tag)
		if caps&1: quad(Vector3(x+half,y0,z+a0),Vector3(x-half,y0,z+a0),Vector3(x-half,y1,z+a0),Vector3(x+half,y1,z+a0),Vector3(0,0,-1),mp[0],mp[1],tag)
		if caps&2: quad(Vector3(x-half,y0,z+a1),Vector3(x+half,y0,z+a1),Vector3(x+half,y1,z+a1),Vector3(x-half,y1,z+a1),Vector3(0,0,1),mp[0],mp[1],tag)
	else:
		quad(Vector3(x+a0,y0,z+half),Vector3(x+a1,y0,z+half),Vector3(x+a1,y1,z+half),Vector3(x+a0,y1,z+half),Vector3(0,0,1),mp[0],mp[1],tag)
		quad(Vector3(x+a1,y0,z-half),Vector3(x+a0,y0,z-half),Vector3(x+a0,y1,z-half),Vector3(x+a1,y1,z-half),Vector3(0,0,-1),mn[0],mn[1],tag)
		quad(Vector3(x+a0,y1,z+half),Vector3(x+a1,y1,z+half),Vector3(x+a1,y1,z-half),Vector3(x+a0,y1,z-half),Vector3(0,1,0),mp[0].darkened(.52),29 if mp[1]==29 else 28,tag)
		if caps&1: quad(Vector3(x+a0,y0,z-half),Vector3(x+a0,y0,z+half),Vector3(x+a0,y1,z+half),Vector3(x+a0,y1,z-half),Vector3(-1,0,0),mp[0],mp[1],tag)
		if caps&2: quad(Vector3(x+a1,y0,z+half),Vector3(x+a1,y0,z-half),Vector3(x+a1,y1,z-half),Vector3(x+a1,y1,z+half),Vector3(1,0,0),mp[0],mp[1],tag)

func side_mat(cell:int,other:int)->Array:
	var r:int=g.room[cell]
	if r>0: var D:Dictionary=DB.rooms.get(g.rooms[r].t,DB.rooms.hall); return [D.wt,D.wall]
	var b:int=g.bld[other%Grid.N]
	if b>0 and b<g.blds.size(): return [g.blds[b].wc,g.blds[b].wl]
	return [Color("8a7252"),19]

func build(gr:Geometry,cx:int,cy:int)->Array:
	g=gr; var x0:=cx*C; var y0:=cy*C
	for l in Grid.LV:
		var by:=l*Grid.FH
		for y in range(y0,y0+C): for x in range(x0,x0+C):
			var i:=Grid.ci(x,y,l); var b:=g.bld[i%Grid.N]
			if g.stair[i]>0: _stairs(x,y,l,g.stair[i],b)
			elif g.fl[i]>0:
				var e:=.03; quad(Vector3(x,by+e,y+1),Vector3(x+1,by+e,y+1),Vector3(x+1,by+e,y),Vector3(x,by+e,y),Vector3.UP,Color.hex(g.ft[i]),g.fl[i]-1,Vector2(l,b))
			if g.en[i]: _edge(x,y,l,false,g.en[i],b)
			if g.ew[i]: _edge(x,y,l,true,g.ew[i],b)
	for q in range(1,g.blds.size()):
		var B:Dictionary=g.blds[q]
		if B.roof!="none" and B.x>>4==cx and B.y>>4==cy: _roof(B)
	if V.is_empty(): return []
	if not g.heights.is_empty() and Rect2i(g.origin,Vector2i(Grid.RWIDTH,Grid.RDEPTH)).grow(2).intersects(Rect2i(x0,y0,C,C)):
		for i in V.size():
			var vertex:=V[i]
			var x:=roundi(vertex.x)-g.origin.x; var z:=roundi(vertex.z)-g.origin.y
			if x>=0 and z>=0 and x<Grid.RWIDTH and z<Grid.RDEPTH:
				vertex.y+=g.heights[z*Grid.RWIDTH+x]; V[i]=vertex
	var A:=[]; A.resize(Mesh.ARRAY_MAX); A[0]=V; A[1]=Nn; A[Mesh.ARRAY_COLOR]=Co; A[Mesh.ARRAY_TEX_UV]=U; A[Mesh.ARRAY_TEX_UV2]=U2; A[Mesh.ARRAY_INDEX]=I; return A

func _edge(x:int,y:int,l:int,w:bool,kd:int,b:int)->void:
	var by:=l*Grid.FH; var top:=by+Grid.FH; var i:=Grid.ci(x,y,l); var j:=i-1 if w else i-Grid.W; var k:=i*2+(1 if w else 0)
	edge_uv=Vector2(x,y+.5) if w else Vector2(x+.5,y)
	var mp:=side_mat(i,j); var mn:=side_mat(j,i); var bb:=b if b>0 else g.bld[j%Grid.N]; var tag:=Vector2(10+l,bb)
	var same:=(func(o):
		if (w and not Grid.inside(x,y+o)) or (not w and not Grid.inside(x+o,y)): return 0
		return g.ew[i+o*Grid.W] if w else g.en[i+o]
	); var caps:=(0 if same.call(-1) in [1,2,3,6,7] else 1)|(0 if same.call(1) in [1,2,3,6,7] else 2)
	var trim:=[TRIM,28]; var r:Dictionary=g.edges.get(k,{})
	match kd:
		Grid.WALL:
			if r.has("mat"): var m:Array=[[Color("8a7252"),19],[Color("9a9a94"),8],[Color("7d8a8e"),21]][r.mat]; mp=m; mn=m
			slab(x,y,w,0,1,by,top,T,mp,mn,tag,caps)
		Grid.DOOR,Grid.ARCH,Grid.GARAGE:
			var a:=.06 if kd==Grid.DOOR else (.0 if kd==Grid.GARAGE else .04); var h:=2.12 if kd!=Grid.GARAGE else 2.45
			slab(x,y,w,0,1,by+h,top,T,mp,mn,tag,caps)
			if a>0.0: slab(x,y,w,0,a,by,by+h,T,mp,mn,tag,3); slab(x,y,w,1-a,1,by,by+h,T,mp,mn,tag,3)
			if kd==Grid.DOOR: slab(x,y,w,.02,a+.04,by,by+h,T+.025,trim,trim,tag,3); slab(x,y,w,.96-a,.98,by,by+h,T+.025,trim,trim,tag,3); slab(x,y,w,.02,.98,by+h-.02,by+h+.07,T+.025,trim,trim,tag,3)
			if kd==Grid.ARCH or bb==0: pass
		Grid.WINDOW:
			var shop:bool=bb>0 and DB.plans.get(g.blds[bb].plan,{"win":3}).win==2 and (g.rooms[maxi(g.room[i],g.room[j])].t in ["grocery","convenience","restaurant","pharmacy","hardware","clothing","library","bar"]); var s0:=.45 if shop else .9; var s1:=2.35 if shop else 2.15; var a:=.03 if shop else .1
			slab(x,y,w,0,1,by,by+s0,T,mp,mn,tag,caps); slab(x,y,w,0,1,by+s1,top,T,mp,mn,tag,caps); slab(x,y,w,0,a,by+s0,by+s1,T,mp,mn,tag,3); slab(x,y,w,1-a,1,by+s0,by+s1,T,mp,mn,tag,3)
			var F:=T+.03; slab(x,y,w,a-.05,1-a+.05,by+s0-.06,by+s0+.04,F+.03,trim,trim,tag,3); slab(x,y,w,a-.05,1-a+.05,by+s1-.04,by+s1+.05,F,trim,trim,tag,3); slab(x,y,w,a-.04,a+.05,by+s0,by+s1,F,trim,trim,tag,3); slab(x,y,w,.95-a,1.04-a,by+s0,by+s1,F,trim,trim,tag,3)
			if not r.get("broken",false) and not r.get("open",false):
				var lit:bool=r.get("lit",false); var gl:=[Color("4a5a60") if not lit else Color("e0b060"),27 if lit else 26]
				if r.get("curtain",0)==2: gl=[Color("7a6a5a"),25]
				slab(x,y,w,a+.04,.96-a,by+s0+.03,by+s1-.03,.02,gl,gl,tag,0)
				if not shop: slab(x,y,w,a+.04,.96-a,by+(s0+s1)*.5-.025,by+(s0+s1)*.5+.025,.045,trim,trim,tag,0)
			if r.get("curtain",0)==1:
				for q in [[a+.03,a+.22],[.78-a,.97-a]]: slab(x,y,w,q[0],q[1],by+s0,by+s1,.035,[Color("9a8c78"),25],[Color("9a8c78"),25],tag,3)
		Grid.FENCE:
			var c:=[Color("6a5038"),19]; 
			for q in 6: slab(x,y,w,q/6.0+.012,(q+1)/6.0-.012,by,by+1.72+.08*((x*7+y*13+q*5)%3),.025,c,c,tag,3)
			slab(x,y,w,0,1,by+.4,by+.5,.05,c,c,tag,0); slab(x,y,w,0,1,by+1.35,by+1.45,.05,c,c,tag,0)
		Grid.LOWFENCE:
			var c:=[Color("8a8478") if bb==0 else TRIM,28]; slab(x,y,w,-.05,.06,by,by+1.0,.055,c,c,tag,3); slab(x,y,w,0,1,by+.45,by+.55,.03,c,c,tag,0); slab(x,y,w,0,1,by+.82,by+.93,.03,c,c,tag,0)
		Grid.RAIL: slab(x,y,w,0,1,by+.85,by+.95,.04,[TRIM,28],[TRIM,28],tag,3)
		Grid.GATE: slab(x,y,w,-.05,.07,by,by+1.3,.07,[Color("6a5038"),19],[Color("6a5038"),19],tag,3); slab(x,y,w,.93,1.05,by,by+1.3,.07,[Color("6a5038"),19],[Color("6a5038"),19],tag,3)
	# A dark timber cap closes the cut surface; the shader shows it only on a cut edge.
	if bb>0 and kd in [Grid.WALL,Grid.WINDOW,Grid.DOOR,Grid.ARCH,Grid.GARAGE]:
		var cap:=[Color("594e41") if kd==Grid.WINDOW else Color("393332"),29]
		var h:=by+(.73 if kd==Grid.WINDOW else (.48 if kd==Grid.WALL else .63))
		if kd in [Grid.DOOR,Grid.ARCH,Grid.GARAGE]:
			for start in [.0,.90]: slab(x,y,w,start,start+.1,h-.036,h,T+.026,cap,cap,tag)
		else: slab(x,y,w,0,1,h-.036,h,T+.012,cap,cap,tag,0)
	var pl:int=r.get("plank",0)
	for q in pl:
		var yy:float=by+[1.5,1.0,1.9,.55][q%4]; var c:=[Color("a07c50"),19]
		slab(x,y,w,-.02,1.02,yy,yy+.2,T+.075,c,c,tag,3)

func _stairs(x:int,y:int,l:int,s:int,b:int)->void:
	var st:=(s&7)-1; var f:=(s&8)!=0; var by:=l*Grid.FH; var n:=4; var tag:=Vector2(l,b); var c:=Color("8a6a4a")
	for q in n:
		var h0:=by+(st+float(q+1)/n)*.75; var z0:=y+float(q)/n if f else y+1-float(q+1)/n; var z1:=z0+1.0/n
		quad(Vector3(x,h0,z1),Vector3(x+1,h0,z1),Vector3(x+1,h0,z0),Vector3(x,h0,z0),Vector3.UP,c,9,tag)
		if not f: quad(Vector3(x,by,z1),Vector3(x+1,by,z1),Vector3(x+1,h0,z1),Vector3(x,h0,z1),Vector3(0,0,1),c.darkened(.3),9,tag)

func _roof(B:Dictionary)->void:
	var lv:int=B.levels; var y:=lv*Grid.FH; var tag:=Vector2(20+lv,B.id); var x0:float=B.x; var x1:float=B.x+B.w; var z0:float=B.y; var z1:float=B.y+B.h; var rc:Color=B.rc; var wm:=[B.wc,B.wl]
	if B.roof=="flat":
		quad(Vector3(x0,y+.05,z1),Vector3(x1,y+.05,z1),Vector3(x1,y+.05,z0),Vector3(x0,y+.05,z0),Vector3.UP,rc.lerp(Color("6a6862"),.6),7,tag)
		for q in B.w: slab(B.x+q,B.y,false,0,1,y,y+.55,.1,wm,wm,tag,3); slab(B.x+q,B.y+B.h,false,0,1,y,y+.55,.1,wm,wm,tag,3)
		for q in B.h: slab(B.x,B.y+q,true,0,1,y,y+.55,.1,wm,wm,tag,3); slab(B.x+B.w,B.y+q,true,0,1,y,y+.55,.1,wm,wm,tag,3)
		var m:=[Color("8a8f90"),28]
		for q in 1+B.w/7:
			var ux:int=B.x+2+q*5; var uy:=int(B.y+B.h/2)
			if ux+1>=x1: continue
			var grille:=[Color("494f51"),28]; var rim:=[Color("9b9f9c"),28]
			slab(ux,uy,false,.05,1.15,y+.05,y+.19,.44,grille,grille,tag)
			slab(ux,uy,false,0,1.2,y+.19,y+.71,.5,m,m,tag)
			slab(ux,uy,false,-.05,1.25,y+.71,y+.8,.545,rim,rim,tag)
			for l in 4:
				slab(ux,uy,false,.14,1.06,y+.27+l*.10,y+.325+l*.10,.509,grille,grille,tag)
			for l in 6:
				slab(ux,uy,false,.12+l*.16,.21+l*.16,y+.80,y+.825,.39,grille,grille,tag)
		return
	var o:=.38; var alongx:bool=B.w>=B.h; var span:float=(B.h if alongx else B.w)*.5+o; var pitch:=.62; var hgt:=span*pitch; var hip:float=span if B.roof=="hip" else 0.0; var yb:=y-o*pitch*.6
	var P:=func(a:float,b:float,h:float)->Vector3: return Vector3(a,h,b) if alongx else Vector3(b,h,a)
	var a0:=(x0 if alongx else z0)-o; var a1:=(x1 if alongx else z1)+o; var c0:=(z0 if alongx else x0)-o; var c1:=(z1 if alongx else x1)+o; var cm:=(c0+c1)*.5
	var r0:Vector3=P.call(a0+hip,cm,yb+hgt); var r1:Vector3=P.call(a1-hip,cm,yb+hgt)
	for s in [[c0,-1.0],[c1,1.0]]:
		var p0:Vector3=P.call(a0,s[0],yb); var p1:Vector3=P.call(a1,s[0],yb); var n:=Vector3(0,1,s[1]*pitch).normalized() if alongx else Vector3(s[1]*pitch,1,0).normalized(); var sl:=span*1.18
		quad(p0,p1,r1,r0,n,rc,20,tag,[Vector2(a0,sl),Vector2(a1,sl),Vector2(a1-hip,0),Vector2(a0+hip,0)])
		var d:=Vector3(0,-.16,0); quad(p0+d,p1+d,p1,p0,Vector3(0,0,s[1]) if alongx else Vector3(s[1],0,0),TRIM,28,tag)
	for s in [[a0,r0,-1.0],[a1,r1,1.0]]:
		var q0:Vector3=P.call(s[0],c0,yb); var q1:Vector3=P.call(s[0],c1,yb); var nn:=Vector3(s[2],0,0) if alongx else Vector3(0,0,s[2])
		if hip>0.0: quad(q0,q1,s[1],s[1],(nn*pitch+Vector3.UP).normalized(),rc,20,tag,[Vector2(c0,span),Vector2(c1,span),Vector2(cm,0),Vector2(cm,0)])
		else:
			var off:Vector3=-nn*(o-.02); var ap:Vector3=s[1]+off; var bot:=Vector3(0,y-yb,0); var w0:Vector3=P.call(s[0],c0+o,y)+off; var w1:Vector3=P.call(s[0],c1-o,y)+off
			quad(w0,w1,ap-Vector3(0,.05,0),ap-Vector3(0,.05,0),nn,B.wc,B.wl,tag)
			for e in [[q0,s[1]],[q1,s[1]]]: var dn:=Vector3(0,-.18,0); quad(e[0]+dn,e[1]+dn,e[1],e[0],nn,TRIM,28,tag)
