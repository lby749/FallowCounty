extends RefCounted
## A small street graph for district travel. End connectors indicate a
## bearing, never a promise to walk through a house, a fence or a locked gate.
var G:Game
var graph:=AStar2D.new()
var edges:=[]
var origin:=Vector2.INF
var target:=Vector2.INF
var line:=PackedVector2Array()
var length:=0.
var next:=Vector2.INF
func _init(game:Game)->void: G=game
func _vertex(x:int,y:int)->int:
	var id:=y*32+x
	if not graph.has_point(id):
		graph.add_point(id,Vector2(WorldGen.Atlas.corner(x,y))+Vector2(3.5,3.5))
	return id
func _build()->void:
	var streets:=WorldGen.Atlas.county_roads() if Grid.W==Grid.COUNTY else WorldGen.Atlas.network(G.gen.world)
	for key in streets:
		var a:=_vertex(key.x,key.y)
		var b:=_vertex(key.x+(1 if key.z==0 else 0),key.y+key.z)
		graph.connect_points(a,b)
		edges.append([a,b,graph.get_point_position(a),graph.get_point_position(b)])
func _shore(a:Vector2,b:Vector2)->bool:
	var n:=ceili(a.distance_to(b)/2.5)
	for q in range(1,n):
		var cell:=a.lerp(b,q/float(n))
		var at:=Grid.ci(int(cell.x),int(cell.y))
		if G.g.terr[at]==30 and G.g.fl[at]==0: return false
	return true
func _nearest(where:Vector2)->Array:
	var edge:=[]; var best:=INF
	for pair in edges:
		var point:=Geometry2D.get_closest_point_to_segment(where,pair[2],pair[3])
		var dist:=point.distance_squared_to(where)
		if dist>=best or not _shore(where,point): continue
		best=dist; edge=[pair[0],pair[1],point]
	return edge
func update(dest:Vector2)->void:
	var here:=Vector2(G.player.x,G.player.z)
	if dest==target and here.distance_squared_to(origin)<16.: return
	target=dest; origin=here; line.clear(); next=dest
	length=here.distance_to(dest)
	if G.gen.world==0 or not dest.is_finite() or (length<64. and _shore(here,dest)): return
	if edges.is_empty(): _build()
	var a:=_nearest(here); var b:=_nearest(dest)
	if a.is_empty() or b.is_empty() or (a[0]==b[0] and a[1]==b[1]): return
	var cost:=INF
	for first in [a[0],a[1]]:
		for last in [b[0],b[1]]:
			var option:=PackedVector2Array([a[2]])
			option.append_array(graph.get_point_path(first,last)); option.append(b[2])
			var dist:=0.
			for i in range(1,option.size()): dist+=option[i-1].distance_to(option[i])
			if dist<cost: cost=dist; line=option
	if line.is_empty(): return
	length=cost+here.distance_to(line[0])+dest.distance_to(line[-1])
	for point in line:
		if here.distance_to(point)>9.: next=point; break
