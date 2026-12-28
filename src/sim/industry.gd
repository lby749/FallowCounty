extends RefCounted
# Inputs and outputs are ordinary inventory items. No resource is reserved across a save.
const JOBS:=[
	["wheat",3,"flour",1,1],["flour",1,"bread",2,2],["corn",2,"animalfeed",2,1],
	["log",1,"plank",3,1],["scrapmetal",1,"nails",16,1],["scrapmetal",5,"sheetmetal",1,2],
	["sheetmetal",1,"pipes",2,2],["sheetmetal",2,"enginepart",1,3],["scrapmetal",2,"screws",12,2]]
const COSTS:=[{},{"scrapmetal":4,"wire":2,"electronics":2},{"sheetmetal":2,"screws":8,"enginepart":1,"wire":4}]
static func tier(o:WObj)->int: return clampi(int(o.st.get("tier",1)),1,3)
static func job(o:WObj)->Array: return JOBS[clampi(int(o.st.get("line_job",0)),0,JOBS.size()-1)]
static func linked(g:Game,o:WObj)->WObj:
	if tier(o)<3: return null
	var best:WObj; var distance:=8.01
	for bin in g.sim.all("depot"):
		var d:=Vector2(bin.x-o.x,bin.y-o.y).length()
		if bin.l==o.l and d<distance and bin.st.get("own",false):
			distance=d; best=bin
	return best
static func storage(g:Game,o:WObj)->ItemBox:
	var depot:=linked(g,o)
	return g.box_of(depot if depot else o)
static func issue(g:Game,o:WObj)->String:
	var r:=job(o); var level:=tier(o)
	if level<int(r[4]): return g.tr("Requires tier %d")%r[4]
	if level>1 and not g.sim.powered(o): return g.tr("Power required")
	var box:=storage(g,o); var have:=0; var freed:=0.
	for item in box.items:
		if item.id!=r[0] or item.stage()==2: continue
		var used:=mini(item.n,int(r[1])-have)
		freed+=item.weight()*float(used)/item.n; have+=used
		if have>=r[1]: break
	if have<r[1]: return g.tr("Missing: %s")%(g.tr(DB.items[r[0]].name)+" ×"+str(int(r[1])-have))
	if box.weight()-freed+Item.make(r[2]).weight()*int(r[3])>box.cap+.001: return g.tr("Output storage full")
	return ""
static func batch(g:Game,o:WObj)->bool:
	if g.client() or not g.g.objs.has(o.id) or issue(g,o)!="": return false
	var box:=storage(g,o); var r:=job(o); var left:int=r[1]
	for item in box.items.duplicate():
		if item.id!=r[0] or item.stage()==2: continue
		var take:=mini(item.n,left); box.take(item,take); left-=take
		if left==0: break
	for i in int(r[3]): box.add(Item.make(r[2]))
	o.st.batches=int(o.st.get("batches",0))+1
	g.ui_dirty=true
	return true
static func minute(g:Game)->void:
	if g.client(): return
	for o:WObj in g.sim.all("machine"):
		if tier(o)<2 or not o.st.get("on",false) or not g.sim.powered(o): continue
		o.st.timer=int(o.st.get("timer",0))+1
		if o.st.timer<(10 if tier(o)==3 else 30): continue
		o.st.timer=0
		if batch(g,o): g.noise(o.x,o.y,o.l,12,"machinery")
static func upgrade(g:Game,o:WObj)->bool:
	if g.client() or tier(o)>=3 or not g.g.objs.has(o.id) or not g.player.can_touch(o): return false
	var needs:Dictionary=COSTS[tier(o)]
	for key in needs:
		if g.player.count(key)<needs[key]: return false
	for key in needs:
		var left:int=needs[key]
		for bag in g.player.carried():
			for it in bag.items.duplicate():
				if it.id!=key: continue
				var take:=mini(it.n,left); bag.take(it,take); left-=take
				if left==0: break
			if left==0: break
	o.st.tier=tier(o)+1; o.st.timer=0; o.st.on=false
	g.ui_dirty=true; g.say(g.tr("Machine upgraded · Tier %d")%tier(o),"good")
	return true
static func recipe(g:Game,r:Array)->String:
	return "%s ×%d → %s ×%d"%[g.tr(DB.items[r[0]].name),r[1],g.tr(DB.items[r[2]].name),r[3]]
static func select(g:Game,o:WObj,index:int)->void:
	if not g.player.can_touch(o) or g.client(): return
	o.st.line_job=index; o.st.timer=0; o.st.on=false
	panel(g,o)
static func panel(g:Game,o:WObj)->void:
	if not g.player.can_touch(o): return
	var actions:=[]; var t:=g.inter; var r:=job(o); var level:=tier(o)
	var reason:=issue(g,o); var linked_bin:=linked(g,o)
	var title:=g.tr(["Hand station","Powered station","Automated line"][level-1])
	actions.append(t.a(g.tr("Open linked warehouse" if linked_bin else "Open input / output"),func(): g.open_box(linked_bin if linked_bin else o)))
	actions.append(t.a(g.tr("Batches completed: %d")%int(o.st.get("batches",0))+"   "+reason,Callable(),false))
	if not g.client():
		if level==1:
			actions.append(t.a(g.tr("Process one batch"),t.act(o,"Processing",4,func():
				if batch(g,o): g.say(recipe(g,r),"good")
				else: g.say(issue(g,o),"warn")
			,{"snd":"tools","noise":6}),reason=="",reason))
		else:
			var period:=30 if level==2 else 10
			actions.append(t.a(g.tr("Stop line") if o.st.get("on",false) else g.tr("Start line · every %d min")%period,func():
				if g.player.can_touch(o): o.st.on=not o.st.get("on",false); g.sim._nets(0.)
			))
		if level<3:
			var needs:Dictionary=COSTS[level]; var labels:=[]; var ready:=true
			for key in needs:
				if g.player.count(key)<needs[key]: ready=false
				labels.append("%s %d/%d"%[g.tr(DB.items[key].name),g.player.count(key),needs[key]])
			actions.append(t.a(g.tr("Upgrade to tier %d")%(level+1)+" · "+", ".join(labels),t.act(o,"Upgrading",6,func(): upgrade(g,o),{"snd":"tools"}),ready))
		else: actions.append(t.a(g.tr("Shared bin connected" if linked_bin else "Build a line warehouse within 8 m"),Callable(),false))
		for i in JOBS.size():
			var option:Array=JOBS[i]
			actions.append(t.a(("✓ " if option==r else "")+recipe(g,option),select.bind(g,o,i),level>=option[4],g.tr("Requires tier %d")%option[4]))
	g.ui.menu(actions,"Lv.%d  %s · %s"%[level,title,recipe(g,r)])
