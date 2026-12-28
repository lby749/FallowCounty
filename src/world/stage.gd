class_name Stage extends SubViewportContainer
## Low-resolution 3D stage: isometric camera, sun, weather ambience and the retro upscale.
var vp:SubViewport
var cam:Camera3D
var immersive:=0
var elevation:=-.16
var orbit:=3.35
var gun_node:MeshInstance3D
var fp:=false
var cabin:MeshInstance3D
var wheel:MeshInstance3D
var gloves:=[]
var needle:MeshInstance3D
var saved_angle:=0.
var sun:DirectionalLight3D
var env:Environment
var sky_mat:ShaderMaterial
var overlay:ShaderMaterial
var post:ShaderMaterial
var yaw:=PI*.25
const START_SIZE:=14.5
var size_m:=START_SIZE
var want:=START_SIZE
var want_yaw:=PI*.25
# Keep the familiar axonometric view. A higher default opens up narrow rooms.
const ANGLES:=[30.0,37.0,45.0]
var tilt:=1
var pitch:=deg_to_rad(37.0)
var pan:=true
var lead:=Vector3.ZERO
var target:=Vector3.ZERO
func _ready()->void:
	stretch=false; texture_filter=TEXTURE_FILTER_NEAREST; mouse_filter=MOUSE_FILTER_IGNORE
	post=ShaderMaterial.new(); post.shader=load("res://shaders/final.gdshader"); material=post
	vp=SubViewport.new(); vp.msaa_3d=Viewport.MSAA_DISABLED; vp.handle_input_locally=false; vp.audio_listener_enable_3d=true; vp.positional_shadow_atlas_size=2048; add_child(vp)
	get_viewport().size_changed.connect(_fit); _fit()
	cam=Camera3D.new(); cam.projection=Camera3D.PROJECTION_ORTHOGONAL; cam.near=.1; cam.far=190.0; vp.add_child(cam); cam.current=true
	sun=DirectionalLight3D.new(); sun.shadow_enabled=true; sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL; sun.directional_shadow_max_distance=190.0; sun.shadow_opacity=.53; sun.shadow_blur=.7; sun.light_specular=0.0; vp.add_child(sun)
	env=Environment.new(); env.background_mode=Environment.BG_COLOR; env.background_color=Color.BLACK; env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color=Color(.7,.76,.86); env.tonemap_mode=Environment.TONE_MAPPER_LINEAR; env.ssao_enabled=true; env.ssao_radius=.8; env.ssao_intensity=1.5; env.ssao_light_affect=.35; env.adjustment_enabled=false
	sky_mat=ShaderMaterial.new(); sky_mat.shader=preload("res://shaders/county_sky.gdshader")
	sky_mat.set_shader_parameter("weather_noise",ImageTexture.create_from_image(Lib.noise_img))
	env.sky=Sky.new(); env.sky.sky_material=sky_mat; env.sky.radiance_size=Sky.RADIANCE_SIZE_64
	var we:=WorldEnvironment.new(); we.environment=env; vp.add_child(we)
	var q:=MeshInstance3D.new(); var qm:=QuadMesh.new(); qm.size=Vector2(1,1); q.mesh=qm; q.extra_cull_margin=16000.0; q.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; overlay=ShaderMaterial.new(); overlay.shader=load("res://shaders/overlay.gdshader"); overlay.render_priority=127; q.material_override=overlay; cam.add_child(q); q.position.z=-1
## Vertical resolution of the 3D picture before the hard-edged upscale; lower = chunkier pixels.
var pixel_rows:=720:
	set(v): pixel_rows=v; _fit()
var zoom:=2.5      # screen units per low-res pixel; may be fractional, final.gdshader keeps the edges even
func _fit()->void:
	if vp==null: return
	var full:=get_viewport().get_visible_rect().size; zoom=full.y/clampf(full.y*1.35,1080.,1800.) if immersive else maxf(1.0,full.y/float(pixel_rows)); vp.size=Vector2i((full/zoom).ceil())+Vector2i.ONE*PAD*2; size=Vector2(vp.size); scale=Vector2.ONE*zoom; position=-Vector2.ONE*PAD*zoom
const PAD:=2             # spare low-res pixels around the picture, so it can slide by a fraction
var shift:=Vector2.ZERO  # how far the true camera is from the snapped one, in low-res pixels
var kick:=Vector2.ZERO   # camera shake, metres
var body:=Vector3.ZERO   # add to the followed character's position to keep it steady on the pixel grid
var _cell:=Vector2.ZERO
## The camera renders from whole low-res pixels, so textures never crawl; final.gdshader then slides the picture by the
## remainder. The followed character sits on the unshifted grid, otherwise it would tremble by one pixel while moving.
func follow(p:Vector3,dt:float,look:=Vector3.ZERO)->void:
	var dest:=look.limit_length(minf(2.6,want*.15)) if pan else Vector3.ZERO
	if target.distance_squared_to(p)>100.0: target=p; lead=Vector3.ZERO
	lead=lead.lerp(dest,1.0-exp(-dt*7.5))
	target=target.lerp(p+lead,1.0-exp(-dt*15.0))
	size_m=lerpf(size_m,want,1.0-exp(-dt*11.0))
	if absf(want-size_m)<.0005: size_m=want
	pitch=lerpf(pitch,deg_to_rad(ANGLES[tilt]),1.0-exp(-dt*10.0))
	yaw=lerp_angle(yaw,want_yaw,1.0-exp(-dt*11.0))
	if absf(angle_difference(yaw,want_yaw))<.0001: yaw=want_yaw
	var h:=float(maxi(vp.size.y-PAD*2,1)); var u:=size_m/h; cam.size=u*vp.size.y; cam.basis=Basis.from_euler(Vector3(-pitch,yaw,0)); var b:=cam.basis
	var t:=target+Vector3(0,.9,0)+b.x*kick.x+b.y*kick.y; var tx:=t.dot(b.x); var ty:=t.dot(b.y); var sx:=snappedf(tx,u); var sy:=snappedf(ty,u); shift=Vector2(tx-sx,sy-ty)/u
	var o:=p-target; var q:=Vector2(o.dot(b.x),o.dot(b.y))/u
	if absf(q.x-_cell.x)>.75: _cell.x=roundf(q.x)
	if absf(q.y-_cell.y)>.75: _cell.y=roundf(q.y)
	body=b.x*((_cell.x-q.x)*u-(tx-sx))+b.y*((_cell.y-q.y)*u-(ty-sy)); body+=b.z*(-body.y/b.z.y) # slide along the view ray to stay on the ground
	post.set_shader_parameter("shift",shift); post.set_shader_parameter("org",Vector2(fposmod(roundf(sx/u),1024.0),fposmod(-roundf(sy/u),1024.0))); post.set_shader_parameter("hero",Vector4(vp.size.x*.5+_cell.x,vp.size.y*.5-_cell.y,hero.x/u,hero.y/u))
	cam.position=b.x*sx+b.y*sy+b.z*(t.dot(b.z)+90.0)
	RenderingServer.global_shader_parameter_set("g_cam",b.z)
var hero:=Vector2(.6,1.1) # half size in metres of whatever the camera follows
var terrain:Grid
func ground_at(screen:Vector2,y:float,above:=0.)->Vector3:
	if terrain and not terrain.ridge.is_empty() and Rect2(Vector2(terrain.ridge_at),Vector2(Grid.RWIDTH,Grid.RDEPTH)).grow(45).has_point(Vector2(target.x,target.z)):
		var pixel:=screen/zoom+Vector2.ONE*PAD+shift
		var origin:=cam.project_ray_origin(pixel); var dir:=cam.project_ray_normal(pixel)
		var start:=0. if immersive else maxf(0.,(target-origin).dot(dir)-48.)
		var prev:=start
		for j in (81 if immersive else 193):
			var distance:=start+j*.5
			var pt:=origin+dir*distance
			if pt.y<=terrain.altitude(pt.x,pt.z)+above:
				for n in 9:
					var mid:=(prev+distance)*.5
					var at:=origin+dir*mid
					if at.y>terrain.altitude(at.x,at.z)+above: prev=mid
					else: distance=mid
				return origin+dir*distance
			prev=distance
	if immersive:
		var ray:=cam.project_ray_normal(screen/zoom+Vector2.ONE*PAD)
		var len_:=clampf((y-cam.position.y)/ray.y,.4,32.) if ray.y<-.035 and y<cam.position.y else 14.
		return cam.position+ray*len_
	var s:=screen/zoom+Vector2.ONE*PAD+shift; var o:=cam.project_ray_origin(s); var d:=cam.project_ray_normal(s); return o+d*((y-o.y)/d.y)
func to_screen(p:Vector3)->Vector2: return (cam.unproject_position(p)-shift-Vector2.ONE*PAD)*zoom
## hour 0..24, cloud 0..1
func light(hour:float,cloud:float,season_day:float)->float:
	var half:=6.9+1.5*sin((season_day-.25)*TAU); var el:=cos((hour-13.0)/ (half*2.0+2.0) *PI); var up:=clampf((half+1.0-absf(hour-13.0))/1.7,0.0,1.0); var az:=(hour-13.0)/half*1.1
	sun.rotation=Vector3(-clampf(.08+el*.99,.07,1.16),-az,0); var warm:=1.0-clampf((half-absf(hour-13.0))/2.6,0.0,1.0)
	sun.light_color=Color(1,.95,.86).lerp(Color(1,.62,.36),warm*.85); sun.light_energy=up*lerpf(2.12,.46,cloud); sun.visible=up>.01
	var amb:=Color(.69,.76,.86).lerp(Color(.76,.79,.80),cloud); env.ambient_light_color=Color(.24,.29,.44).lerp(amb,up); env.ambient_light_energy=lerpf(.52,lerpf(.81,1.04,cloud),up)
	sky_mat.set_shader_parameter("solar",sun.basis.z)
	sky_mat.set_shader_parameter("daylight",up)
	sky_mat.set_shader_parameter("clouds",cloud)
	sky_mat.set_shader_parameter("dusk",warm)
	return 1.0-up

func cycle_view(p:Player)->void:
	if not immersive:
		saved_angle=want_yaw; yaw=p.yaw+PI; elevation=-.16
	immersive=(immersive+1)%3
	texture_filter=TEXTURE_FILTER_LINEAR if immersive else TEXTURE_FILTER_NEAREST
	material=null if immersive else post
	vp.msaa_3d=Viewport.MSAA_4X if immersive else Viewport.MSAA_DISABLED
	_fit()
	cam.get_child(0).visible=immersive==0
	env.fog_enabled=immersive!=0
	env.background_mode=Environment.BG_SKY if immersive else Environment.BG_COLOR
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if immersive else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=60. if immersive else 190.
	sun.shadow_opacity=.83 if immersive else .64
	env.fog_mode=Environment.FOG_MODE_DEPTH; env.fog_sky_affect=0.
	env.ssao_enabled=not immersive
	if immersive:
		cam.projection=Camera3D.PROJECTION_PERSPECTIVE; cam.near=.06; cam.far=165.
		shift=Vector2.ZERO; body=Vector3.ZERO; lead=Vector3.ZERO
		post.set_shader_parameter("shift",Vector2.ZERO); post.set_shader_parameter("hero",Vector4(-100.,-100.,0,0))
	else:
		yaw=saved_angle; want_yaw=yaw; target=Vector3(p.x,p.y,p.z); fp=false
		cam.projection=Camera3D.PROJECTION_ORTHOGONAL; cam.near=.1; cam.far=190.
		env.background_color=Color.BLACK
		if gun_node: gun_node.visible=false
		if cabin: cabin.visible=false
		for hand in gloves: hand.visible=false
		p.hum.visible=p.car==null
		if p.car: p.car.vis.visible=true
func perspective(game:Game,dt:float)->void:
	var p:=game.player; target=Vector3(p.x,p.y,p.z)
	var car:bool=p.car!=null
	if car: yaw=lerp_angle(yaw,p.car.yaw+PI,1.-exp(-dt*8.))
	var tilt_:float=clampf(elevation,-.55,-.02) if car else elevation
	cam.basis=Basis.from_euler(Vector3(tilt_,yaw,0))
	var eye:=target+Vector3.UP*(1.48 if car else (1.06 if p.crouch else 1.55)+p.lift*.78)
	var arm:=cam.basis.z*(6.7 if car else orbit)+cam.basis.x*(.0 if car else (.17 if p.aim else .44))
	if car: arm.y+=1.85
	elif not p.aim: arm.y+=.38
	if immersive==2: arm=Vector3.ZERO
	var offset:=Vector3.ZERO
	if immersive==1:
		for j in range(1,43):
			var q:=eye+arm*(j/42.)
			if not Grid.inside(int(q.x),int(q.z)) or q.y<game.g.altitude(q.x,q.z)+.25 or (game.indoors and q.y>p.l*3.+2.67): break
			if not car and not game.g.projectile_clear(Vector2(p.x,p.z),Vector2(q.x,q.z),p.l): break
			if car and not game.g.los(p.x,p.z,q.x,q.z,0): break
			offset=arm*(maxi(0,j-2)/42.)
	fp=immersive==2 or (not car and offset.length()<.68)
	if car and not fp and offset.length()<2.: offset=Vector3(0,2.8,0)
	cam.position=eye+offset
	if car and not fp:
		var toward:=Vector3(sin(p.car.yaw),0,cos(p.car.yaw))
		if offset.length()<4.:
			cam.position=eye-toward*maxf(.45,offset.length()*.4)+Vector3.UP*3.1
			cam.look_at(target+toward*.35+Vector3.UP*.78)
		else:
			cam.position=eye-toward*offset.length()+Vector3.UP*3.25
			cam.look_at(target+toward*2.65+Vector3.UP*.78)
	if car and game.shake_k>0.:
		cam.position.y+=p.car.ride_y*.48*game.shake_k
		cam.rotate_object_local(Vector3.RIGHT,p.car.pitch_body*.16*game.shake_k)
		cam.rotate_object_local(Vector3.BACK,p.car.lean*.15*game.shake_k)
	cam.fov=lerpf(cam.fov,54. if p.aim else 72.,1.-exp(-dt*10.))
	if car:
		p.car.vis.visible=not fp
		if fp: cam.position=eye-cam.basis.z*.65
	p.hum.visible=not car and not fp
	var sky:=Color("9bbbd1").lerp(Color("7e8889"),game.sim.gc).lerp(Color("101923"),game.night)
	var mist:=clampf(game.sim.gf,0.,1.)
	var rain:=clampf(game.sim.gr,0.,1.)
	sky_mat.set_shader_parameter("haze",mist)
	sky_mat.set_shader_parameter("wind_time",game.real)
	env.fog_light_color=Color(.60,.79,.95).lerp(Color(.50,.59,.66),maxf(mist,game.sim.gc)).lerp(Color(.012,.018,.042),game.night)
	env.fog_sky_affect=mist
	env.fog_depth_begin=lerpf(68.-rain*45.,2.,mist)
	env.fog_depth_end=lerpf(132.-rain*51.,32.,mist)
	env.fog_depth_curve=lerpf(1.12,.84,mist)
	env.fog_density=1.0
	RenderingServer.global_shader_parameter_set("g_cam",cam.basis.z)
	if not gun_node:
		gun_node=MeshInstance3D.new(); cam.add_child(gun_node); gun_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not cabin:
		cabin=MeshInstance3D.new(); cabin.mesh=Lib.mesh("fc_cabin"); cam.add_child(cabin)
		wheel=MeshInstance3D.new(); var rim:=TorusMesh.new(); rim.inner_radius=.164; rim.outer_radius=.19; wheel.mesh=rim
		var mat:=StandardMaterial3D.new(); mat.albedo_color=Color("252728"); wheel.material_override=mat
		cabin.add_child(wheel); wheel.position=Vector3(0,-.265,-.46); wheel.rotation.x=1.23
		needle=MeshInstance3D.new(); var dial:=BoxMesh.new(); dial.size=Vector3(.009,.077,.01); needle.mesh=dial
		var red:=StandardMaterial3D.new(); red.albedo_color=Color("ef8541"); needle.material_override=red; cabin.add_child(needle)
		for i in 2:
			var hand:=MeshInstance3D.new(); hand.mesh=Lib.mesh("fc_hand" if i==0 else "fc_support"); cam.add_child(hand); gloves.append(hand)
	cabin.visible=car and fp
	if cabin.visible:
		var angle:float=2.2-p.car.speed_kmh()*.028
		needle.rotation.z=angle; needle.position=Vector3(-.12-.037*sin(angle),-.331+.037*cos(angle),-.566)
		wheel.rotation.y=p.car.steer*2.
	var weapon:Item=p.eq.get("primary")
	gun_node.visible=fp and not car and weapon!=null and weapon.cat() in ["gun","melee"]
	for i in 2:
		gloves[i].visible=gun_node.visible and weapon.cat()=="gun" and (i==0 or weapon.has("hands")) and not weapon.has("bow")
	if fp and not car and p.hum.over=="push":
		gun_node.visible=false
		var reach:=p.hum.ow
		for i in 2:
			var side:=1. if i==0 else -1.
			gloves[i].visible=true
			gloves[i].transform=Transform3D(Basis(Vector3.UP,PI*.5+side*.13),Vector3(side*(.24-.07*reach),-.36+.24*reach,-.26-.34*reach))
	if gun_node.visible:
		var model:String=weapon.d().model; gun_node.mesh=Lib.mesh(model)
		var a:=Lib.aabb(model); var scale_:=clampf(float(weapon.g("fit",.6)),.24,1.15)/a.size[a.size.max_axis_index()]
		var rot:=Basis(Vector3.UP,PI*.5) if a.size.x>a.size.z else Basis(Vector3.UP,PI)
		if a.size.y>maxf(a.size.z,a.size.x): rot=Basis(Vector3.RIGHT,-.6)
		if weapon.has("bow"): rot=Basis(Vector3.UP,PI)
		var swipe:=sin(clampf(p.swing_t/.55,0.,1.)*PI)
		var grip:=Vector3(.23-.29*swipe,-.21+.09*swipe,-.54)
		if p.aim and weapon.cat()=="gun": grip=Vector3(.08,-.135,-.56)
		grip.z+=.065*clampf(p.cd*3.,0.,1.)
		var b:=Basis(Vector3.UP,.12+swipe*.5)*rot.scaled(Vector3.ONE*scale_)
		gun_node.transform=Transform3D(b,grip-b*a.get_center())
		var anchors:Dictionary={
			"rifle":[Vector3(-.138,-.027,0),Vector3(.155,-.008,0)],
			"shotgun":[Vector3(-.214,-.053,0),Vector3(.09,-.028,0)],
			"pistol":[Vector3(-.078,-.055,.0),Vector3.ZERO],
			"revolver":[Vector3(-.092,-.04,.0),Vector3.ZERO]}
		if anchors.has(weapon.id):
			for i in 2:
				var anchor:Vector3=anchors[weapon.id][i]
				
				var basis_:=Basis(Vector3.UP,PI*.5+.12+swipe*.5)
				var pos:=gun_node.transform*anchor if weapon.id=="rifle" else grip+basis_*anchor
				gloves[i].transform=Transform3D(basis_,pos)
