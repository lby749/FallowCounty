class_name Keys extends RefCounted
## Default bindings, rebinding and persisted user settings.
const DEF:={"up":KEY_W,"down":KEY_S,"left":KEY_A,"right":KEY_D,"run":KEY_SHIFT,"quiet":KEY_CAPSLOCK,"crouch":KEY_CTRL,"shove":KEY_SPACE,"interact":KEY_E,"reload":KEY_R,"light":KEY_F,"rot_l":KEY_Z,"rot_r":KEY_X,"scene":KEY_TAB,"inv":KEY_B,"health":KEY_H,"skills":KEY_K,"craft":KEY_N,"build":KEY_J,"settle":KEY_G,"map":KEY_M,"help":KEY_F1,"engine":KEY_T,"horn":KEY_Q,"peek":KEY_V,"hot1":KEY_1,"hot2":KEY_2,"hot3":KEY_3,"hot4":KEY_4,"hot5":KEY_5,"pause_t":KEY_P,"faster":KEY_PERIOD,"quicksave":KEY_F5,"debug":KEY_F3,"cancel":KEY_ESCAPE}
const LABEL:={"up":"Move up / accelerate","down":"Move down / reverse","left":"Move left","right":"Move right","run":"Run","quiet":"Quiet walk","scene":"All actions","crouch":"Crouch","shove":"Shove / handbrake","interact":"Interact","reload":"Reload","light":"Flashlight / headlights","rot_l":"Turn camera left","rot_r":"Turn camera right","inv":"Inventory","health":"Health","skills":"Skills","craft":"Crafting","build":"Construction","settle":"Settlement","map":"Map","help":"Survival Guide","engine":"Start / stop engine","horn":"Throw / horn","peek":"Look inside","hot1":"Quick slot 1","hot2":"Quick slot 2","hot3":"Quick slot 3","hot4":"Quick slot 4","hot5":"Quick slot 5","pause_t":"Pause time","faster":"Time speed","quicksave":"Quick save","debug":"Debug mode","cancel":"Cancel / menu"}
static var cur:={}
static var cf:=ConfigFile.new()
static func init()->void:
	cf.load("user://settings.cfg")
	for a in DEF: if not InputMap.has_action(a): InputMap.add_action(a); 
	for a in DEF:
		var code:=int(cf.get_value("keys",a,DEF[a]))
		if cf.get_value("opt","bindings_version",0)<52 and ((a=="build" and code==KEY_B) or (a=="inv" and code==KEY_TAB) or (a=="crouch" and code==KEY_C)): code=DEF[a]
		bind(a,code)
	_refresh_arrows()
	cf.set_value("opt","bindings_version",52)
static func bind(a:String,k:int)->void:
	cur[a]=k; InputMap.action_erase_events(a); var e:=InputEventKey.new(); e.physical_keycode=k as Key; InputMap.action_add_event(a,e)
	if cur.size()==DEF.size(): _refresh_arrows()
static func _refresh_arrows()->void:
	var arrows:={"left":KEY_LEFT,"right":KEY_RIGHT,"up":KEY_UP,"down":KEY_DOWN}
	for action in arrows:
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and event.physical_keycode==arrows[action] and cur[action]!=arrows[action]: InputMap.action_erase_event(action,event)
		if arrows[action] in cur.values(): continue
		var extra:=InputEventKey.new(); extra.physical_keycode=arrows[action]; InputMap.action_add_event(action,extra)
static func name_of(a:String)->String: return OS.get_keycode_string(cur.get(a,KEY_ESCAPE if a=="pause" else 0))
static func save()->void:
	for a in cur: cf.set_value("keys",a,cur[a])
	cf.save("user://settings.cfg")
static func opt(k:String,d): return cf.get_value("opt",k,d)
static func set_opt(k:String,v)->void: cf.set_value("opt",k,v); cf.save("user://settings.cfg")
