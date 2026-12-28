class_name Sfx extends Node
## Positional one-shots, looping world sources, weather beds and layered music that follows danger.
var G:Game
var bank:={}
var pool:=[]
var pi:=0
var uip:=[]
var beds:={}
var loops:={}
var vol:={"master":.8,"sfx":.9,"amb":.8,"music":.5}
var ear:AudioListener3D
const TRIM:={"flesh":-9.,"swing":-5.,"cloth":-4.,"z_attack":-6.,"z_die":-6.,"metal_hit":-4.,"wood_hit":-3.,"shotgun":-5.,"rifle":-5.,"pistol":-4.}
var score_level:=0
var danger_tail:=0.
var tense_tail:=0.
var impact_time:=-99.
var bird_delay:=32.
var bird_left:=0.
var wildlife:=RandomNumberGenerator.new()
var birds_enabled:=true
func _process(dt:float)->void:
	if G==null and beds.has("mus_calm"): bed("mus_calm",.37,dt*1.35)
func _birds(dt:float,allowed:bool)->void:
	if not allowed or not birds_enabled:
		bird_left=0.; bird_delay=maxf(20.,bird_delay)
	elif bird_left>0.:
		bird_left=maxf(0.,bird_left-dt)
	else:
		bird_delay-=dt
		if bird_delay<=0.:
			bird_left=wildlife.randf_range(2.6,4.4)
			bird_delay=wildlife.randf_range(65.,145.)
			var song:AudioStreamPlayer=beds.birds_loop[0]
			song.pitch_scale=wildlife.randf_range(.87,1.04)
			song.volume_db=-60.
			song.play(wildlife.randf_range(.1,7.8))
	bed("birds_loop",.052 if bird_left>0 else 0.,dt*3.)


func _ready()->void:
	birds_enabled=bool(Keys.opt("birds",true))
	for b in ["Sfx","Amb","Music"]: if AudioServer.get_bus_index(b)<0: AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count-1,b)
	for f in DirAccess.get_files_at("res://assets/sfx"):
		if not (f.ends_with(".ogg") or f.ends_with(".ogg.import")): continue
		var n:=f.replace(".import","").get_basename(); var s=load("res://assets/sfx/"+n+".ogg")
		if s==null: continue
		if n.ends_with("_loop") or n.begins_with("mus_"): s.loop=n!="birds_loop"
		var k:=n if n.ends_with("_loop") or n.begins_with("mus_") or n=="siren" else n.rsplit("_",true,1)[0]
		if not bank.has(k): bank[k]=[]
		if not s in bank[k]: bank[k].append(s)
	for q in 5: var p:=AudioStreamPlayer.new(); p.bus="Sfx"; add_child(p); uip.append(p)
	for k in ["rain_loop","rain_in_loop","wind_loop","crickets_loop","birds_loop","heart_loop","mus_calm","mus_dread","mus_danger","static_loop","engine_loop","engine_hi_loop","asphalt_loop","gravel_loop"]: var p:=AudioStreamPlayer.new(); p.stream=bank[k][0]; p.volume_db=-80; p.bus="Music" if k.begins_with("mus") else ("Sfx" if k in ["engine_loop","engine_hi_loop","asphalt_loop","gravel_loop"] else "Amb"); add_child(p); beds[k]=[p,0.0]
	apply()
func attach(root:Node)->void:
	for p in pool: if is_instance_valid(p): p.queue_free()
	pool.clear(); loops.clear()
	score_level=0; danger_tail=0.; tense_tail=0.; impact_time=-99.
	bird_left=0.; bird_delay=wildlife.randf_range(30.,58.)
	for q in 30: var p:=AudioStreamPlayer3D.new(); p.bus="Sfx"; p.unit_size=7; p.max_distance=75; p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE; p.max_db=0; root.add_child(p); pool.append(p)
	ear=AudioListener3D.new(); root.add_child(ear); ear.make_current()
func apply()->void:
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.0001,vol.master))-4.5)
	for e in [["Sfx","sfx"],["Amb","amb"],["Music","music"]]: AudioServer.set_bus_volume_db(AudioServer.get_bus_index(e[0]),linear_to_db(maxf(.0001,vol[e[1]]))-(2. if e[1]!="music" else 0.))
func at(n:String,x:float,z:float,l:int,db:=0.0)->void:
	if not bank.has(n) or G==null or G.player==null or pool.is_empty(): return
	if G.net: G.net.snd(n,x,z,l,db)
	var d:=Vector2(x-G.player.x,z-G.player.z).length()
	if d>70 or G.sleeping: return
	if n=="flesh":
		if G.real-impact_time<.065: return
		impact_time=G.real
	var p:AudioStreamPlayer3D=pool[pi]; pi=(pi+1)%pool.size(); p.stream=bank[n].pick_random(); p.position=Vector3(x,G.g.ground_y(x,z,l)+1,z); p.pitch_scale=randf_range(.92,1.08); var oc=l!=G.player.l or (d<40 and d>1.5 and not G.g.los(G.player.x,G.player.z,x,z,l))
	p.volume_db=db+float(TRIM.get(n,0.))-(7 if oc else 0); p.attenuation_filter_cutoff_hz=1100 if oc else 9000; p.play()
func far(n:String,x:float,z:float)->void:
	if not bank.has(n) or pool.is_empty(): return
	var d:=Vector2(x-G.player.x,z-G.player.z); var u:=d.normalized()*minf(d.length(),30); var p:AudioStreamPlayer3D=pool[pi]; pi=(pi+1)%pool.size(); p.stream=bank[n][0]; p.position=Vector3(G.player.x+u.x,2,G.player.z+u.y); p.pitch_scale=.85; p.volume_db=-4; p.attenuation_filter_cutoff_hz=900; p.play()
func ui(n:String)->void:
	if not bank.has(n): return
	for p in uip: if not p.playing: p.stream=bank[n].pick_random(); p.volume_db=-12; p.play(); return
func bed(k:String,v:float,dt:float)->void:
	var b:Array=beds[k]; b[1]=lerpf(b[1],v,1.0-exp(-dt*.9)); var p:AudioStreamPlayer=b[0]
	if b[1]>.01:
		p.volume_db=linear_to_db(b[1])
		if not p.playing: p.play()
	elif p.playing and b[1]<.004: p.stop()
func loop(key:String,n:String,pos:Vector3,db:float,pitch:=1.0)->void:
	var p=loops.get(key)
	if p==null: p=AudioStreamPlayer3D.new(); p.stream=bank[n][0]; p.unit_size=8; p.max_distance=90; p.bus="Sfx"; ear.get_parent().add_child(p); p.play(); loops[key]=p
	p.position=pos; p.volume_db=db; p.pitch_scale=pitch; p.set_meta("t",G.real)
func _score(dt:float,nearby:float,close:int,chasing:int,night:float,hurt:float)->void:
	var danger:=close>0 or hurt>.24 or chasing>=3 or nearby>=6
	var tense:=nearby>0 or chasing>0 or night>.6
	danger_tail=4. if danger else maxf(0.,danger_tail-dt)
	tense_tail=11. if danger or tense else maxf(0.,tense_tail-dt)
	score_level=2 if danger_tail>0 else (1 if tense_tail>0 else 0)
	var blend:=dt*(1.65 if score_level==2 else (.72 if score_level==1 else .43))
	bed("mus_calm",.41 if score_level==0 else 0.,blend)
	bed("mus_dread",.34 if score_level==1 else 0.,blend)
	bed("mus_danger",.43 if score_level==2 else 0.,blend)
func tick(dt:float)->void:
	if G==null or ear==null: return
	var p=G.player; var s=G.sim; ear.position=Vector3(p.x,p.y+1.5,p.z); ear.rotation=Vector3(0,G.stage.yaw,0); var inn=G.indoors; var nt=G.night
	bed("rain_loop",(s.gr*.55 if s.temp>=1 else 0.0)*(.35 if inn else 1.0),dt); bed("rain_in_loop",s.gr*.6 if inn and s.temp>=1 else 0.0,dt); bed("wind_loop",.10+s.gw*.35*(.4 if inn else 1.0),dt)
	bed("crickets_loop",(.16 if nt>.6 and s.season() in [0,1] and s.gr<.2 else 0.0)*(.35 if inn else 1.0),dt)
	_birds(dt,not inn and not G.sleeping and nt<.3 and s.season()<3 and s.gr<.2 and score_level==0 and G.threat==0 and G.zeds.pursuers==0)
	bed("heart_loop",clampf((p.body.panic-45)*.007,0,.32),dt)
	_score(dt,G.threat,G.threat_close,G.zeds.pursuers,nt,G.hurt_flash)
	bed("static_loop",G.static_v*.18,dt*4)
	for o in s.all("gen"): if o.st.get("on",false): loop("g%d"%o.id,"gen_loop",o.pos()+Vector3.UP,-2)
	for o in s.all("fire"): if o.st.get("lit",false) and Vector2(o.x-p.x,o.y-p.z).length()<30: loop("f%d"%o.id,"fire_loop",o.pos(),-8)
	for o in s.all("cold"): if Vector2(o.x-p.x,o.y-p.z).length()<5 and o.l==p.l and s.powered(o): loop("c%d"%o.id,"fridge_loop",o.pos(),-26)
	for a in s.alarms:
		var ac=a.get("car")
		var source:=Vector3(ac.x,G.g.altitude(ac.x,ac.z)+1.,ac.z) if ac else Vector3(a.x,G.g.ground_y(a.x,a.z,int(a.get("l",0)))+1.6,a.z)
		loop("alarm_car_"+str(ac.id) if ac else "alarm_%s_%d_%d"%[a.snd,a.x,a.z],a.snd,source,-10.)
	for h in s.heli: loop("heli","heli_loop",Vector3(h.x,26,h.z),12)
	var car=p.car
	var speed:=absf(car.v) if car else 0.
	var rpm:float=car.rev if car and car.eng else 0.
	var rolling:=smoothstep(.4,12.,speed)
	beds.engine_loop[0].pitch_scale=.94+rpm*.48
	beds.engine_hi_loop[0].pitch_scale=.78+rpm*.56
	bed("engine_loop",(.45-.21*rpm) if car and car.eng else 0.,dt*8.)
	bed("engine_hi_loop",rpm*.52,dt*6.)
	for surface in ["asphalt_loop","gravel_loop"]:
		beds[surface][0].pitch_scale=.72+minf(.74,speed*.029)
		bed(surface,rolling*(.26 if surface=="asphalt_loop" else .34) if car and car.loose==(surface=="gravel_loop") else 0.,dt*5.)
	for c in G.cars.L:
		if c.eng and c!=car: loop("e%d"%c.id,"engine_loop",Vector3(c.x,G.g.altitude(c.x,c.z)+1,c.z),-9.,.93+c.rev*.54)
		elif c==car and loops.has("e%d"%c.id): loops["e%d"%c.id].stop(); loops["e%d"%c.id].queue_free(); loops.erase("e%d"%c.id)
	for k in loops.keys(): if G.real-loops[k].get_meta("t")>.4: loops[k].queue_free(); loops.erase(k)

func shutdown()->void:
	set_process(false)
	for p in uip+pool:
		if is_instance_valid(p): p.stop(); p.stream=null
	for pair in beds.values():
		if is_instance_valid(pair[0]): pair[0].stop(); pair[0].stream=null
	loops.clear(); bank.clear()
