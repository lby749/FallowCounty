extends Control
## The front page is a little diorama of Route 9. It reuses the live buildings,
## roads, lamps, rain, clothing, car rigs and skeletal poses. No save or simulation.
var world:=Grid.new()
var scene:=Stage.new()
var view:=WorldView.new()
var people:=Crowd.new()
var hero:=Humanoid.new()
var beacon:OmniLight3D
var fog:=Fx.new()
var t:=0.0
var camera:=Vector3(152.15,0,142.38)
var walkers:=[[143.1,147.0,1.8,3,0.0],[145.2,139.7,-.9,6,.14],[157.8,144.7,-1.44,2,.23],[161.5,142.1,-2.1,8,.0],[147.3,145.3,.15,4,.0],[157.4,137.3,-1.8,1,.0],[144.9,150.1,-1.7,5,.12],[152.4,147.8,2.0,9,.0],[141.8,135.5,1.85,2,.0]]
func _ready()->void:
	mouse_filter=MOUSE_FILTER_IGNORE; set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var w:=WorldGen.new(); w.g=world; w.rng.seed=914; w._roads()
	w.terr(146,135,176,140,8); w.terr(161,123,180,139,5)
	var cafe:=w._shopfront("diner",149,129,false)
	cafe.wc=Color("8d4939"); cafe.rc=Color("333e3f")
	w._shopfront("conv",163,130,false)
	w._shopfront("bar",129,129,false)
	w.place(DB.plans.h_two,144,154,true,false)
	for k in world.edges:
		var c:=Grid.cell_of(k>>1)
		if world.kind(k)==Grid.WINDOW and c.y==137:
			var r:=world.rec(k); r.lit=c.x%3!=0
			if c.x==158 or c.x==157: r.plank=2
	for e in [["hydrant",150,138],["cone",153,140],["cone",154,141],["cone",156,142],["roadblock",154,140],["trashbag",160,138],["trashbag",159,138],["dumpster",161,131],["streetlight",151,138],["streetlight",165,138],["trafficlight",146,139],["trashbag",149,137],["roadblock",147,146],["cone",146,145],["cone",144,145],["bin",152,137]]:
		world.add_obj(e[0],e[1],e[2],0,0,true)
	for pos in [[148,131],[161,130],[164,129],[143,149],[165,149],[168,151],[150,124],[153,124],[158,125],[160,125],[135,147]]:
		w.trees.append([0,float(pos[0]),float(pos[1]),1.25,w.rng.randf()*TAU,1.0])
	add_child(scene); scene.pixel_rows=clampi(int(Keys.opt("rows",720)),300,900)
	scene.vp.add_child(view); view.radius=1; view.paint=w.lines; view.setup(world,w.trees,w.signs)
	scene.vp.add_child(people); scene.vp.add_child(hero); scene.vp.add_child(fog)
	scene.size_m=13.5; scene.want=13.5; scene.pitch=deg_to_rad(30.0); scene.tilt=0
	scene.yaw=.69; scene.want_yaw=scene.yaw; scene.target=camera
	scene.overlay.set_shader_parameter("fogd",.009); scene.overlay.set_shader_parameter("fogc",Vector3(.18,.22,.24))
	scene.post.set_shader_parameter("grade",Vector3(1.,1.02,1.04))
	RenderingServer.global_shader_parameter_set("g_player",Vector4(camera.x,0,camera.z,0))
	RenderingServer.global_shader_parameter_set("g_cut",Vector4(-1,0,0,0))
	RenderingServer.global_shader_parameter_set("g_season",Vector4(.70,.55,.31,.89))
	view.night=scene.light(20.05,.26,.38)
	scene.env.ambient_light_color=Color(.37,.50,.71); scene.env.ambient_light_energy=.85
	scene.sun.light_energy=.055
	view.night=.8; view.update(camera,-1,0,10)
	_car("pickup",152.4,145.4,-1.83,1,true)
	_car("cop",157.6,140.9,1.96,1,false)
	_car("car1",144.2,141.5,1.51,4,false)
	_car("van",164,145,-1.60,1,false)
	_light(Vector3(154.8,2.35,137.75),Color("ffab5b"),4.5,8.1)
	_light(Vector3(149.6,1.1,139.1),Color("dd582f"),2.4,4.5)
	beacon=_light(Vector3(157.55,2.05,141.2),Color("f24223"),1.0,5.8)
	fog.rain.position=camera+Vector3(0,11,0); fog.rain.emitting=true; fog.rain.amount_ratio=.50
	for p in [[155.5,140.5],[155.3,141.1],[156.1,139.7],[154.5,141.8],[147.3,142.8]]: fog.stain(p[0],.05,p[1],.52)
	hero.position=Vector3(155.9,.04,143.45); hero.rotation.y=-2.9; hero.head="casual"
	hero.dress({"top":Item.make("workvest"),"legs":Item.make("jeans"),"feet":Item.make("boots"),"back":Item.make("schoolbag"),"primary":Item.make("ballbat")})
	hero.play("stand"); _light(hero.position+Vector3(1.0,2.9,-1.8),Color("efb472"),3.2,5.5)
	
func _light(pos:Vector3,c:Color,energy:float,r:float)->OmniLight3D:
	var l:=OmniLight3D.new(); scene.vp.add_child(l); l.position=pos; l.light_energy=energy
	l.light_color=c; l.omni_range=r; l.light_specular=.05
	return l
func _car(id:String,x:float,z:float,yaw:float,tint:int,on:bool)->void:
	var cv:=CarVisual.new().setup(id,tint,.36); scene.vp.add_child(cv)
	cv.position=Vector3(x,0,z); cv.rotation.y=yaw; cv.lights(on,false)

func _process(dt:float)->void:
	t+=minf(dt,.05)
	if view.pending()>0: view.update(camera,-1,0,2)
	RenderingServer.global_shader_parameter_set("g_env",Vector4(.0,.75,.19,t))
	scene.follow(camera,dt)
	hero.tick(dt); people.begin()
	for i in walkers.size():
		var w:Array=walkers[i]; var yaw:float=w[2]; var d:float=w[4]*sin(t*.26+i)*5.0
		var pos:=Vector3(w[0]+sin(yaw)*d,.04,w[1]+cos(yaw)*d)
		people.push(w[3],pos,yaw if w[4]==0.0 else yaw+smoothstep(-.15,.15,-cos(t*.26+i))*PI,1.0,Lib.row("z_idle" if w[4]==0.0 else "z_walk",t*.48+i*.46),0,0,i*7.0+2.33)
	people.finish()
	# Slow pulsing beacon, no strobe or camera shake.
	beacon.light_energy=.4+1.9*pow(maxf(0.0,sin(t*2.1)),3.0)
func _exit_tree()->void:
	if is_instance_valid(view):
		for job in view.jobs.values(): WorkerThreadPool.wait_for_task_completion(job.id)
		view.jobs.clear()
func apply_resolution()->void:
	scene.pixel_rows=clampi(int(Keys.opt("rows",720)),300,900)
