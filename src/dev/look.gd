extends Node
## Art check: builds the town and photographs fixed spots.  --look --out=<dir> [--only=name,name]
var st:Stage; var g:=Grid.new(); var v:WorldView; var crowd:Crowd; var vis:Vision
func arg(k:String,d:String)->String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--"+k+"="): return a.split("=",true,1)[1]
	return d
func _ready()->void: get_tree().create_timer(18).timeout.connect(get_tree().quit); run.call_deferred()
func run()->void:
	var t0:=Time.get_ticks_msec(); var w:=WorldGen.new(); w.run(g,int(arg("seed","7"))); print("gen ",Time.get_ticks_msec()-t0," ms  blds ",g.blds.size()-1," objs ",g.objs.size()," cars ",w.cars.size()," trees ",w.trees.size())
	st=Stage.new(); get_parent().add_child(st); v=WorldView.new(); st.vp.add_child(v); v.paint=w.lines; v.setup(g,w.trees,w.signs); crowd=Crowd.new(); st.vp.add_child(crowd); vis=Vision.new(g); st.overlay.set_shader_parameter("ray_tex",vis.tex)
	for c in w.cars: var cv:=CarVisual.new().setup(c[0],int(c[1]*7.0),.15+.5*(1.0-c[4])); st.vp.add_child(cv); cv.position=Vector3(c[1],0,c[2]); cv.rotation.y=c[3]
	var shots:={"street":[Vector3(144,0,196),11.0,0.1,26.0,0.0],"shops":[Vector3(110,0,140),14.0,.1,24.0,0.0],"sign":[Vector3(172,0,190),13.0,.1,17.0,0.0],"house":[Vector3.ZERO,11.0,.1,15.0,0.0],"night":[Vector3(170,0,189),23.0,.2,28.0,0.0],"snow":[Vector3(265,0,60),12.0,.3,30.0,1.0],"farm":[Vector3(75,0,275),16.5,.1,32.0,0.0]}
	var only:=arg("only","").split(",",false)
	for n in shots:
		if only.size()>0 and not n in only: continue
		var s:Array=shots[n]; var p:Vector3=s[0]; var b:=-1
		if n=="house":
			var B:Dictionary=g.blds[2]; for r in B.rooms: if g.rooms[r].t in ["living"]: 
				for i in g.rooms[r].cells: if g.solid[i]==0: var c:=Grid.cell_of(i); p=Vector3(c.x+.5,0,c.y+.5)
			b=B.id; for o in g.objs.values(): if o.has("light") and not o.has("street"): o.st.on=true
		st.want=s[3]; st.size_m=s[3]; st.target=p; v.night=st.light(s[1],s[2],.45 if n!="snow" else .0)
		RenderingServer.global_shader_parameter_set("g_env",Vector4(s[4],0,.25,3.0)); RenderingServer.global_shader_parameter_set("g_season",Vector4(.62,.64,.42,1.0) if n!="snow" else Vector4(.6,.5,.35,.0)); RenderingServer.global_shader_parameter_set("g_player",Vector4(p.x,p.y,p.z,3.0)); RenderingServer.global_shader_parameter_set("g_cut",Vector4(b,0,0,0))
		st.overlay.set_shader_parameter("cone",.0 if n!="house" else .0); st.overlay.set_shader_parameter("dark",.66)
		crowd.begin(); var R:=RandomNumberGenerator.new(); R.seed=3
		if n!="house": for q in 26: var pp:=p+Vector3(R.randf_range(-13,13),0,R.randf_range(-13,13)); if g.solid[Grid.ci(int(pp.x),int(pp.z))]==0 and g.bld[Grid.ci(int(pp.x),int(pp.z))]==0: crowd.push(q%13,pp,R.randf()*TAU,1.0,Lib.row(["z_walk","z_idle","z_walk"][q%3],R.randf()*3),0,0,float(q*7+1)+R.randf()*.7)
		crowd.push(1,p,.6,1.0,Lib.row("idle",.5),0,0,33.0); crowd.finish(); vis.dirty=true; vis.last=Vector3(-99,0,0)
		for f in 70: v.update(p,b,0,6); vis.update(p,0,45.0); st.follow(p,.016); await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(arg("out",".")+"/%s.png"%n); print("lamps ",v.lamps.size()," on ",v.lamps.filter(func(l): return l[0].visible).size()," night ",v.night); if n=="night": print(v.lamps.filter(func(l): return l[1].def=="streetlight").map(func(l): return [l[1].x,l[1].y,l[1].v,l[0].visible,v.nodes.has(l[1].id),l[0].light_energy]))
		print("shot ",n," t ",Time.get_ticks_msec()-t0," fps ",Engine.get_frames_per_second())
	get_tree().quit()
