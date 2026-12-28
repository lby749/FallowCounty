class_name Plants extends RefCounted
## Procedural vegetation: branching broadleaf trees, birches, conifers, bushes, dead trees and ground cover cards.
static var cache:={}
static func leaf_mat(ground:bool)->ShaderMaterial:
	var m:=Lib.mat("leaf","g" if ground else "")
	if m.get_shader_parameter("atlas")==null:
		m.set_shader_parameter("atlas",load("res://assets/tex/foliage.png")); m.set_shader_parameter("ground",1.0 if ground else 0.0)
	return m

class B:
	var v:=PackedVector3Array(); var n:=PackedVector3Array(); var c:=PackedColorArray(); var uv:=PackedVector2Array(); var i:=PackedInt32Array()
	func tube(a:Vector3,b:Vector3,ra:float,rb:float,col:Color)->void:
		var d:=(b-a).normalized(); var s:=d.cross(Vector3(.3,.1,1)).normalized(); var t:=d.cross(s); var k:=5 if ra>.05 else 3; var o:=v.size()
		for q in k+1:
			var g:=TAU*q/k; var r:=s*cos(g)+t*sin(g); var cc:=col*(.85+.3*sin(g*2.0+a.y)); cc.a=1.0
			v.append(a+r*ra); v.append(b+r*rb); n.append(r); n.append(r); c.append(cc); c.append(cc); uv.append(Vector2()); uv.append(Vector2())
		for q in k: var e:=o+q*2; i.append_array([e,e+1,e+2,e+1,e+3,e+2])
	func card(p:Vector3,x:Vector3,y:Vector3,cell:int,col:Color)->void:
		var o:=v.size(); var nn:=x.cross(y).normalized(); if nn.y<0: nn=-nn
		for q in [[0,0],[1,0],[1,1],[0,1]]: v.append(p+x*(q[0]-.5)+y*(q[1]-.5)); n.append(nn); c.append(col); uv.append(Vector2((cell+clampf(q[0],.01,.99))/8.0,1.0-q[1]))
		i.append_array([o,o+1,o+2,o,o+2,o+3])
	func add(m:ArrayMesh,mt:Material)->void:
		if v.is_empty(): return
		var A:=[]; A.resize(Mesh.ARRAY_MAX); A[0]=v; A[1]=n; A[Mesh.ARRAY_COLOR]=c; A[Mesh.ARRAY_TEX_UV]=uv; A[Mesh.ARRAY_INDEX]=i
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,A); m.surface_set_material(m.get_surface_count()-1,mt)

static func tree(type:int,variant:int)->ArrayMesh:
	var key:=type*10+variant
	if cache.has(key): return cache[key]
	var R:=RandomNumberGenerator.new(); R.seed=key*77+5; var w:=B.new(); var l:=B.new()
	match type:
		0,1,4:
			var bark:=Color("5a4a3c") if type==0 else (Color("a8a498") if type==1 else Color("54483e"))
			var h:=R.randf_range(1.5,2.2) if type!=1 else R.randf_range(2.2,3.0); var tw:=.17 if type==0 else (.1 if type==1 else .14)
			var top:=Vector3(R.randf_range(-.2,.2),h,R.randf_range(-.2,.2)); w.tube(Vector3(0,-.1,0),top,tw,tw*.72,bark)
			_branch(w,l,R,top,Vector3(R.randf_range(-.15,.15),1,R.randf_range(-.15,.15)).normalized(),R.randf_range(1.3,1.7) if type!=1 else 1.35,tw*.7,0,type,bark)
		2:
			var h:=R.randf_range(4.6,6.6); w.tube(Vector3(0,-.1,0),Vector3(0,h,0),.13,.02,Color("4a3a2e")); var y:=.75
			while y<h:
				var f:=1.0-(y/h); var len:=.35+f*1.55; var cnt:=7 if f>.35 else 5; var off:=R.randf()*TAU
				for q in cnt:
					var a:=off+TAU*q/cnt+R.randf_range(-.15,.15); var d:=Vector3(cos(a),-.38-R.randf()*.15,sin(a)).normalized(); var s:=Vector3(-sin(a),0,cos(a)); var k:=R.randf_range(.82,1.12)
					l.card(Vector3(0,y,0)+d*len*.5*k,d*len*k,s*len*.95+Vector3(0,.12,0),2,Color(k,k,k*.95,0.0))
				y+=.26+f*.12
			l.card(Vector3(0,h,0),Vector3(0,.7,0),Vector3(.35,0,0),2,Color(1,1,1,0)); l.card(Vector3(0,h,0),Vector3(0,.7,0),Vector3(0,0,.35),2,Color(1,1,1,0))
		3:
			for q in 5: w.tube(Vector3.ZERO,Vector3(R.randf_range(-.4,.4),R.randf_range(.4,.8),R.randf_range(-.4,.4)),.025,.01,Color("5a4a3a"))
			for q in 9: var a:=R.randf()*TAU; var p:=Vector3(cos(a)*R.randf()*.42,R.randf_range(.3,.72),sin(a)*R.randf()*.42); l.card(p,Vector3(cos(a),0,sin(a))*.95,Vector3(-sin(a)*.25,.9,cos(a)*.25),3,Color(1,1,1,1))
	var bark:ShaderMaterial=Lib.mat("prop").duplicate(); bark.set_shader_parameter("bark",true)
	var m:=ArrayMesh.new(); w.add(m,bark); l.add(m,leaf_mat(false)); m.custom_aabb=AABB(Vector3(-3,0,-3),Vector3(6,8,6)); cache[key]=m; return m

static func _branch(w:B,l:B,R:RandomNumberGenerator,p:Vector3,d:Vector3,len:float,r:float,dep:int,type:int,bark:Color)->void:
	var e:=p+d*len; w.tube(p,e,r,r*.6,bark)
	if dep>=2 and type!=4:
		for q in (2 if dep==2 else 1):
			var a:=R.randf()*TAU; var s:=R.randf_range(.95,1.45); var c:=p.lerp(e,R.randf_range(.5,1.05)); var k:=clampf(.62+c.y*.075,.6,1.15)
			l.card(c,Vector3(cos(a),R.randf_range(-.3,.3),sin(a)).normalized()*s,Vector3(-sin(a)*.6,.8,cos(a)*.6).normalized()*s,0 if type==0 else 1,Color(k,k,k,1))
	if dep>=4 or len<.22: return
	var n:=3 if dep<2 else 2
	if type==4 and dep>2: n=2
	for q in n:
		var a:=TAU*q/n+R.randf()*1.6; var side:=d.cross(Vector3(cos(a),.1,sin(a))).normalized(); var nd:=(d*R.randf_range(.65,1.0)+side*R.randf_range(.5,.95)+Vector3(0,.16 if type!=1 else .28,0)).normalized()
		_branch(w,l,R,p.lerp(e,R.randf_range(.7,1.0)),nd,len*R.randf_range(.58,.78),r*.56,dep+1,type,bark)

static func tuft(kind:int)->ArrayMesh:
	var key:=100+kind
	if cache.has(key): return cache[key]
	var l:=B.new(); var s:Vector2=[Vector2(.85,.55),Vector2(.95,.85),Vector2(.8,.6),Vector2(.95,.6)][kind]
	for q in 2: var a:=PI*.25+q*PI*.5; l.card(Vector3(0,s.y*.5,0),Vector3(cos(a),0,sin(a))*s.x,Vector3(0,s.y,0),4+kind,Color(1,1,1,1 if kind!=1 else .6))
	var m:=ArrayMesh.new(); l.add(m,leaf_mat(true)); cache[key]=m; return m
