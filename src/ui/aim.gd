extends Control
## Aim against a projected body instead of a point half a room behind its head.
## Drawing is restricted to visible actors. The melee cone uses the real hit test.
var game:Game
var ui
var blocked_until:=-1.
var obstacle:=""
var barrier_point:=Vector3.ZERO
func blocked(p:Player,d:int)->void:
	if d<0 or p.aim: return
	var x:=int(p.x); var y:=int(p.z); var gx:int=x+Grid.DX[d]; var gy:int=y+Grid.DY[d]
	if not Grid.inside(gx,gy): return
	var g:=game.g; var k:=Grid.edge_key(x,y,p.l,d)
	var name_:=""
	if g.blocked(k):
		name_=tr({Grid.DOOR:"Door",Grid.GATE:"Gate",Grid.WINDOW:"Window",Grid.GARAGE:"Roller Door",Grid.FENCE:"Fence",Grid.LOWFENCE:"Low Fence",Grid.RAIL:"Rail"}.get(g.kind(k),"Wall"))
		if g.kind(k) in [Grid.DOOR,Grid.GATE,Grid.GARAGE]:
			name_+=" · "+tr("Locked" if g.rec(k).lock else ("Barricaded." if g.rec(k).plank else "Check the other side"))
	elif not g.walkable(gx,gy,p.l): name_=tr("Deep water" if p.l==0 else "Ledge")
	else:
		for obj in g.objs_at(gx,gy,p.l):
			if int(obj.d().block)>0: name_=tr(obj.title()); break
	if name_=="": return
	barrier_point=Vector3(x+.5+Grid.DX[d]*.5,p.y+.18,y+.5+Grid.DY[d]*.5)
	obstacle=name_; blocked_until=game.real+.36
var pulse:=-1.0
var echo_at:=Vector3.ZERO
func echo(pos:Vector3)->void:
	echo_at=pos; pulse=game.real
var bull:WObj
var hover=null
var impact:=Vector3.ZERO
var confirmed:=-1.0
var lethal:=false
var repaint:=false
func start(g:Game,owner_ui)->void:
	game=g; ui=owner_ui
	set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter=MOUSE_FILTER_IGNORE
func solve(pointer:Vector2)->Vector3:
	var p:=game.player; var stage:=game.stage
	var ground:=stage.ground_at(pointer,p.y)
	hover=null; bull=null
	if p.car!=null or game.build!=null or game.sleeping or game.over: return ground
	var px:=size.y/maxf(stage.size_m,1.0)
	var best:=maxf(7.0,px*.33)
	var reach:=maxf(2.8,5.0/sin(stage.pitch))
	for a in game.zeds.L:
		if a.l!=p.l or a.fade>.22 or absf(ground.x-a.x)>reach or absf(ground.z-a.z)>reach: continue
		var floor_y:=game.g.ground_y(a.x,a.z,a.l)
		var feet:=stage.to_screen(Vector3(a.x,floor_y,a.z))
		var top:=stage.to_screen(Vector3(a.x,floor_y+(.35 if a.st==Zeds.DOWN else 1.74),a.z))
		var nearest:=Geometry2D.get_closest_point_to_segment(pointer,feet,top)
		var score:=pointer.distance_to(nearest)
		if score<best and game.can_see(a.x,a.z,a.l,game.see_far):
			best=score; hover=a
	if hover: return Vector3(hover.x,p.y,hover.z)
	var active:Item=p.eq.get("primary")
	if active and active.has("bow"):
		for target in game.sim.all("bullseye"):
			if target.l!=p.l: continue
			var pos:Vector3=target.pos()
			var dist:=pointer.distance_to(stage.to_screen(pos+Vector3.UP*1.17))
			if dist<maxf(8.,px*.55) and game.g.los(p.x,p.z,pos.x,pos.z,p.l):
				bull=target; return pos
	return ground
func hit(pos:Vector3,killed:bool)->void:
	impact=pos; lethal=killed; confirmed=game.real
func tick()->void:
	var show:bool=game.stage.immersive!=0 or game.real<blocked_until or ui.aiming or game.real-confirmed<.20 or game.real-pulse<.68
	if show or repaint: queue_redraw()
	repaint=show
func _draw()->void:
	if not game or not game.player or game.over or game.sleeping or not ui.wins.is_empty() or ui.app.menu: return
	var p:=game.player; var stage:=game.stage
	if stage.immersive:
		var center:=size*.5
		draw_circle(center,3.,Color("101c20")); draw_circle(center,1.6,Kit.INK)
		if ui.aiming: draw_arc(center,10.,0.,TAU,32,Kit.WARN if p.cd>0 else Kit.INK,1.3,true)
		return
	if game.real<blocked_until and not ui.aiming and p.car==null:
		var pt:=stage.to_screen(barrier_point)
		draw_circle(pt,4,Kit.WARN)
		draw_string_outline(Kit.theme.default_font,pt+Vector2(9,4),obstacle,HORIZONTAL_ALIGNMENT_LEFT,-1,12,4,Color("101c20"))
		draw_string(Kit.theme.default_font,pt+Vector2(9,4),obstacle,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Kit.WARN)
	if ui.aiming and p.car==null and game.build==null:
		var w:Item=p.eq.get("primary")
		var gun:bool=w!=null and w.cat()=="gun"
		var ink:=Color("122023db")
		var col:=Color("f4efdbcf")
		var point:=stage.to_screen(p.aim_at)
		if not gun:
			var length:=p.melee_reach()
			var valid:=not p._targets(length,p.arc_cos()).is_empty()
			col=Kit.WARN if p.cd>0 else (Kit.GOOD if valid else col)
			var sweep:=acos(p.arc_cos())
			var arc:=PackedVector2Array()
			for q in 19:
				var a:=p.yaw-sweep+2.0*sweep*q/18.0
				var d:=Vector2(sin(a),cos(a)); var end:=Vector2(p.x,p.z)+d*length
				if not game.g.reach(p.x,p.z,end.x,end.y,p.l):
					if arc.size()>1: _line(arc,col)
					arc.clear(); continue
				arc.append(stage.to_screen(Vector3(end.x,p.y+.02,end.y)))
			if arc.size()>1: _line(arc,col)
		else:
			var start:=stage.to_screen(Vector3(p.x,p.y+.05,p.z))
			var distance:=Vector2(p.x-p.aim_at.x,p.z-p.aim_at.z).length()
			var d:=Vector2(sin(p.yaw),cos(p.yaw))
			var bow:=w.has("bow")
			var range_:float=p.bow_range(w) if bow else w.g("rng")
			var limit:=minf(distance,minf(range_,game.vis.limit(d.x,d.y)))
			var aim:=stage.to_screen(Vector3(p.x+d.x*limit,p.y+.05,p.z+d.y*limit))
			var clear:=game.g.los(p.x,p.z,p.aim_at.x,p.aim_at.z,p.l)
			var empty:=p.count(p.arrow_id())==0 if bow else w.ammo<=0
			if bow:
				clear=game.g.projectile_clear(Vector2(p.x,p.z),Vector2(p.aim_at.x,p.aim_at.z),p.l)
			col=Kit.BAD if empty or not clear or distance>range_ else (Kit.GOOD if hover else col)
			if bow:
				var center:Vector2=ui.pointer
				draw_arc(center,19,-PI*.5,PI*1.5,40,ink,4.,true)
				draw_arc(center,19,-PI*.5,-PI*.5+TAU*p.draw_strength,40,Kit.WARN if p.draw_strength<.97 else Kit.GOOD,2.6,true)
				var note:=tr("No arrows") if empty else ("%d%%   %.0f m"%[roundi(p.draw_strength*100),range_])
				var at:=center+Vector2(-36,37)
				draw_rect(Rect2(at+Vector2(-5,-16),Vector2(83,22)),Color("112024cc"))
				draw_string(Kit.theme.default_font,at,note,HORIZONTAL_ALIGNMENT_CENTER,72,12,col)
			if start.distance_to(aim)>16:
				draw_dashed_line(start.lerp(aim,.15),aim,Color(col,.53),1.45,6.0)
		if bull:
			var face:=stage.to_screen(bull.pos()+Vector3.UP*1.17)
			draw_arc(face,clampf(size.y*.5/stage.size_m,10.,45.),0.,TAU,32,Color(Kit.GOOD,.7),1.6,true)
		if hover!=null:
			var foot:=stage.to_screen(Vector3(hover.x,game.g.ground_y(hover.x,hover.z,p.l),hover.z))
			var r:=clampf(size.y*.30/stage.size_m,7.0,24.0); var poly:=PackedVector2Array()
			for q in 25:
				var a:=q*TAU/24
				poly.append(foot+Vector2(cos(a),sin(a)*sin(stage.pitch))*r)
			_line(poly,col)
		var spread:=5.0+clampf(p.cd*7.,0.,7.)+(p.body.panic*.025 if gun else 0.)
		point=ui.pointer
		for d in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			draw_line(point+d*spread,point+d*(spread+6),ink,3.)
			draw_line(point+d*spread,point+d*(spread+6),col,1.5)
	var ring_age:float=game.real-pulse
	if ring_age>=0 and ring_age<.68:
		var mid:=stage.to_screen(echo_at)
		draw_arc(mid,6.+ring_age*37.,0,TAU,22,Color(Kit.WARN,.95-ring_age*1.36),1.6,true)
	var age:=game.real-confirmed
	if age>=0 and age<.20:
		var mid:=stage.to_screen(impact)
		for dir in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
			var a:Vector2=mid+dir*(3+age*23); var b:Vector2=a+dir*5
			draw_line(a,b,Color(Kit.BAD if lethal else Kit.WARN,1.-age*5.),2.4,true)
func _line(points:PackedVector2Array,col:Color)->void:
	draw_polyline(points,Color("0c151998"),3.2,true)
	draw_polyline(points,col,1.55,true)
