extends RefCounted
## One reservation per physical stack. Preview, timed action validation and
## commit use the same allocation, including mutually overlapping ingredient tags.
var G:Game
var book:={}
var products:={}
var uses:={}
var tool_recipes:={}
var groups:=["Weapons","Construction","Tailoring","Medical","Cooking","Survival","Carpentry","Mechanics","Electrical","Preserving","Farming"]
func _init(game:Game)->void:
	G=game
	for row in DB.table("recipes"):
		book[row[0]]=row
		for part in row[7].split(","):
			var id:=str(part).get_slice("*",0)
			if not products.has(id): products[id]=[]
			products[id].append(row[0])
	for row in DB.table("builds"):
		var goal_id:="build/"+str(row[0])
		book[goal_id]=PackedStringArray([goal_id,row[1],"Construction",row[3],row[4],row[5],row[6],goal_id+"*1","-",row[9]])
	for row in book.values():
		if row[5]!="-":
			for t in row[5].split(","):
				if not tool_recipes.has(t): tool_recipes[t]=[]
				tool_recipes[t].append(row[0])
	for id in DB.items:
		var i:=Item.make(id)
		var refs:=[]
		for row in book.values():
			if row[6]=="-": continue
			for part in row[6].split(","):
				var key:=str(part).get_slice("*",0)
				if (key=="water" and i.cat()=="water") or G._match(i,key):
					refs.append(row[0]); break
		for t in tool_recipes:
			if i.tag(t):
				for key in tool_recipes[t]:
					if not key in refs: refs.append(key)
		uses[id]=refs
func goal()->String:
	var id:=str(G.player.known.get("recipe",""))
	return id if book.has(id) else ""
func pin(id:String)->void:
	G.player.known.recipe=id if book.has(id) else ""
	G.ui_dirty=true
func snapshot(near:=true)->Dictionary:
	var own:=G.player.carried()
	var boxes:=G.craft_boxes() if near else own
	var items:=[]
	var taps:=[]
	for b in boxes:
		for i in b.items:
			if i.stage()>=2 or (i.box and not i.box.items.is_empty()): continue
			items.append([b,i,b in own])
	var bench:=false; var stove:=false
	if near:
		for o in G.around(2):
			if o.has("bench"): bench=true
			if o.has("stove") and (o.st.get("lit",false) if o.has("fire") else G.sim.powered(o)): stove=true
			if (o.has("water") or o.has("well")) and G.water_in(o)>0 and G.taint_in(o)<.26:
				var source:=G.water_source(o)
				if not source in taps: taps.append(source)
	return {"items":items,"taps":taps,"bench":bench,"stove":stove}
func plan(r:PackedStringArray,stock:Dictionary={})->Dictionary:
	if stock.is_empty(): stock=snapshot()
	var need:=[]
	var spent:={}
	var deductions:=[]
	var why:=""
	var sk:=r[4].get_slice(":",0); var level:=int(r[4].get_slice(":",1))
	if G.player.level(sk)<level and not (G.builder() and r[0].begins_with("build/")): why=tr("Needs %s %s")%[tr(sk.capitalize()),str(level)]
	var tools:=[]
	if r[5]!="-":
		for tag in r[5].split(","):
			var found:=G.player.tool(tag)!=null
			tools.append([tag,found])
			if why=="" and not found: why=tr("Needs tool: %s")%tr(tag.capitalize())
	if why=="" and r[8]=="stove" and not stock.stove: why=tr("Needs a working stove or a fire nearby")
	if why=="" and r[8]=="bench" and not stock.bench: why=tr("Needs a workbench nearby")
	var short:=0
	if r[6]!="-":
		for entry in r[6].split(","):
			var key:=str(entry).get_slice("*",0); var n:=int(str(entry).get_slice("*",1))
			var left:=float(n); var carry:=0.; var nearby:=0.
			if key=="water":
				for tap in stock.taps:
					var amount:=minf(left,G.water_in(tap))
					if amount>0: deductions.append([null,tap,amount]); left-=amount; nearby+=amount
			var lines:Array=stock.items.filter(func(entry_):
				var object:Item=entry_[1]
				return (object.cat()=="water" and object.taint<.26 and object.water>0) if key=="water" else G._match(object,key))
			if "/" in key:
				var order:=key.split("/")
				lines.sort_custom(func(a,b): return a[1].cond<b[1].cond if a[1].id==b[1].id else order.find(a[1].id)<order.find(b[1].id))
			for line in lines:
				var it:Item=line[1]
				var remain:float=(it.water if key=="water" else float(it.n))-spent.get(it,0.)
				if remain<=0: continue
				if line[2]: carry+=remain
				else: nearby+=remain
				if left<=.0001: continue
				var amount:=minf(left,remain); left-=amount; spent[it]=spent.get(it,0.)+amount
				deductions.append([line[0],it,amount])
			need.append({"key":key,"n":n,"own":carry,"near":nearby,"left":ceilf(maxf(0.,left-.0001)),"label":G.ing_name(entry).get_slice(" ×",0)})
			if left>.0001:
				short+=1
				if why=="": why=tr("Missing: %s")%G.ing_name(entry)
	return {"why":why,"needs":need,"tools":tools,"short":short,"take":deductions}
func spend(plan_:Dictionary)->void:
	var dirty:={}
	for payment in plan_.take:
		if payment[0]==null: G.draw_water(payment[1],payment[2]); continue
		var it:Item=payment[1]
		if it.cat()=="water": it.water=maxf(0.,it.water-payment[2])
		else: G._take_n(payment[0],it,int(payment[2]))
		if payment[0].type=="ground": dirty[payment[0]]=true
	if not dirty.is_empty():
		for c in G.ground.keys():
			if dirty.has(G.ground[c]): G.ground_changed(c)
	if G.online(): G.net.poke()
func sources(key:String)->Array:
	var result:=[]
	for k in key.split("/"):
		for id in products.get(k,[]):
			if not id in result: result.append(id)
	return result
func alternatives(key:String)->Array:
	var ids:=[]
	for k in key.split("/"):
		if k=="water":
			for id in DB.items:
				if DB.items[id].cat=="water": ids.append(id)
		elif k.begins_with("tag:"):
			for id in DB.items:
				if DB.items[id].has(k.substr(4)): ids.append(id)
		else: ids.append(k)
	return ids
func usable(it:Item)->bool:
	if it.stage()>=2 or (it.box and not it.box.items.is_empty()): return false
	if it.cat()=="water": return it.water>.001 and it.taint<.26
	return it.cond>0
func shopping(id:String,shelf:ItemBox=null)->Dictionary:
	var want:={}
	if not book.has(id): return want
	var stock:={}; var offered:={}
	for b in G.player.carried():
		for it in b.items:
			if not usable(it): continue
			stock[it.id]=stock.get(it.id,0.)+(it.water if it.cat()=="water" else float(it.n))
	if shelf:
		for it in shelf.items:
			if usable(it): offered[it.id]=offered.get(it.id,0.)+(it.water if it.cat()=="water" else float(it.n))
	_expand(id,stock,offered,want,{},1)
	return want
func _expand(id:String,stock:Dictionary,offered:Dictionary,want:Dictionary,seen:Dictionary,times:int)->void:
	if seen.has(id) or seen.size()>5: return
	var branch:=seen.duplicate(); branch[id]=true
	var r:PackedStringArray=book[id]
	if r[5]!="-":
		for tag in r[5].split(","):
			if G.player.tool(tag): continue
			var tools:=[]
			for item_id in DB.items:
				if item_id==tag or tag in str(DB.items[item_id].get("tags","")).split(","): tools.append(item_id)
			var found:=false
			for item_id in tools:
				if offered.has(item_id):
					want[item_id]=1; found=true; break
			if not found:
				if tag=="knife": _expand("flake",stock,offered,want,branch,1)
				if not (tag=="knife" and G.player.count("pebble")+G.player.count("stone")>=2):
					for item_id in tools: want[item_id]=1
	if r[6]=="-": return
	for entry in r[6].split(","):
		var key:=str(entry).get_slice("*",0)
		var left:=float(str(entry).get_slice("*",1))*times
		var ids:=alternatives(key)
		for k in ids:
			var take:=minf(left,stock.get(k,0.))
			if take>0: stock[k]-=take; left-=take
		if left<.0001: continue
		var route:=""; var best:=INF; var batches:=1
		for other in sources(key):
			if branch.has(other): continue
			var sub:PackedStringArray=book[other]
			if G.player.level(sub[4].get_slice(":",0))<int(sub[4].get_slice(":",1)) or sub[6]=="-": continue
			var first:=sub[7].get_slice(",",0)
			if not first.get_slice("*",0) in ids: continue
			var repeat:=ceili(left/maxi(1,int(first.get_slice("*",1))))
			var cost:=0.
			if sub[5]!="-":
				for t in sub[5].split(","):
					if not G.player.tool(t): cost+=50.
			for ingredient in sub[6].split(","):
				var units:=float(str(ingredient).get_slice("*",1))*repeat
				var pack:=0.; var spare:=0.
				for k in alternatives(str(ingredient).get_slice("*",0)):
					pack+=stock.get(k,0.); spare+=offered.get(k,0.)
				if units>pack:
					cost+=1.+20.*maxf(0.,units-pack-spare)/units
			if cost<best: route=other; best=cost; batches=repeat
		# If one route is already complete, use it. Do not also collect
		# the materials for mutually exclusive recipes.
		if best>.0001:
			for k in ids:
				if left<=.0001: break
				if offered.get(k,0.)<=0: continue
				var n:=minf(left,offered[k])
				want[k]=want.get(k,0)+ceili(n)
				offered[k]-=n; left-=n
			if left<=.0001: continue
			for k in ids:
				if not offered.has(k): want[k]=want.get(k,0)+ceili(left)
		if route!="": _expand(route,stock,offered,want,branch,batches)

func next_step(id:String,stock:Dictionary,visited:Dictionary={})->String:
	if not book.has(id) or visited.has(id): return ""
	var r:PackedStringArray=book[id]
	var plan_:=plan(r,stock)
	if plan_.why=="": return id
	var seen:=visited.duplicate(); seen[id]=true
	for tool in plan_.tools:
		if not tool[1] and tool[0]=="knife" and plan(book.flake,stock).why=="": return "flake"
	for row in plan_.needs:
		if row.left<=0: continue
		var routes:=sources(row.key)
		for route in routes:
			if plan(book[route],stock).why=="": return route
		for route in routes:
			var sub:=next_step(route,stock,seen)
			if sub!="": return sub
	return ""

const HINTS:={
	"rag":"Tear spare clothes from wardrobes. Towels work too.",
	"grip":"Bind two strips of cloth or leather into a grip.",
	"bowstring":"Braid three rags or cut a rope into two strings.",
	"branch":"Point at grass and press Tab to gather wood. Sawn planks also work.",
	"plank":"Sheds, machine shops and freight crates. Saw or split logs.",
	"twigs":"Pick up deadwood on grass, or split a branch.",
	"pebble":"Look for stones on open grass. Two make a blade.",
	"stone":"Look for stones on open grass. Two make a blade.",
	"knife":"Kitchen cabinets, camps or a chipped stone knife.",
	"scrapmetal":"Flatten three cans or search auto shops and scrap bins.",
	"hammer":"Check a workshop chest or a hardware shelf.",
	"thread":"Dresser drawers, stuffed toys and spare sweaters.",
	"water":"Use a clean tap, a well or boiled bottled water.",
	"rope":"Check camps, barns and workshop chests.",
	"wire":"Strip a watch or salvage electrical parts.",
	"arrow":"A knife and a bundle of twigs make four arrows.",
	"shortbow":"Make a field bow first. Put it away to upgrade it.",
	"spear":"Put away your spear before adding the steel point.",
	"pipe":"Shape a pipe from plumbing supplies. Put it away to upgrade.",
	"leather":"Cut up spare boots or a leather jacket.",
	"nails":"Use a hammer and scrap metal, or check workshop chests.",
	"ballbat":"Check a wardrobe or a car trunk. Put it away to upgrade.",
	"tag:veg":"Produce shelves, home fridges or crops.",
	"tag:meat":"Meat freezers and hunting traps.",
	"tag:fruit":"Home fridges, produce shelves and berry patches."
}
var by_type:={}
func hint(key:String)->String:
	for k in key.split("/"):
		if HINTS.has(k): return tr(HINTS[k])
	return ""
func site(key:String)->Dictionary:
	# Select a real piece of furniture by its distribution, never by peeking
	# into a closed container or triggering its random roll.
	if Loot.tab.is_empty(): Loot._load()
	if by_type.is_empty():
		for o in G.g.objs.values():
			if not o.has("cont") or o.st.get("own",false) or o.has("field"): continue
			var t:String=o.d().get("cont_type","")
			var room:String=G.g.rooms[G.g.room[Grid.ci(o.x,o.y,o.l)]].get("t","")
			if Loot.tab.has(t+"/"+room): t+="/"+room
			if not by_type.has(t): by_type[t]=[]
			by_type[t].append(o.id)
	var relevant:=alternatives(key)
	if key=="knife": relevant=["kitchenknife","huntingknife"]
	if key=="pot": relevant=["cookpot"]
	if key=="rag": relevant.append_array(["tshirt","towel","shirt"])
	if key=="bowstring": relevant.append_array(["rope","rag"])
	if key=="grip": relevant.append_array(["leather","rag"])
	if key=="water": return {}
	var origin:=Vector2(G.player.x,G.player.z)
	var best:={}; var cost:=INF
	for t in by_type:
		if not Loot.tab.has(t): continue
		var tab:Array=Loot.tab[t]; var prob:=0.
		for obj in tab[2]:
			if obj[0] in relevant: prob+=float(obj[1])/maxf(.1,tab[3])
		var bundle_key:String=t if Loot.bundles.has(t) else str(t).get_slice("/",0)
		if Loot.bundles.has(bundle_key):
			var kits:PackedStringArray=Loot.bundles[bundle_key]
			for spec in kits:
				for entry in spec.split(","):
					if entry.get_slice("*",0) in relevant: prob+=.45/kits.size(); break
		if prob<=0: continue
		for oid in by_type[t]:
			if not G.g.objs.has(oid): continue
			var o:WObj=G.g.objs[oid]
			if o.st.get("locked",false): continue
			if o.cont and not o.cont.items.any(func(it): return it.id in relevant and it.stage()<2): continue
			var dist:=origin.distance_to(Vector2(o.x+.5,o.y+.5))
			var score:=dist*.37 if o.cont else (dist+32.)/(.32+minf(1.,prob*(tab[0]+tab[1])*.5))+(72 if o.l!=G.player.l else 0)
			if score>=cost or G.approach(o)<0: continue
			var bl:=G.g.bld[Grid.ci(o.x,o.y)]
			cost=score
			best={"o":o,"d":roundi(dist),"name":(tr(G.g.blds[bl].name)+" · " if bl>0 else "")+tr(o.title())}
	return best
func mark(data:Dictionary)->void:
	var o:WObj=data.o
	G.player.known.supply=Vector2(o.x+.5,o.y+.5)
	G.player.known.supply_name=data.name+" · %dF"%(o.l+1)
	G.trails.pin("supply",true)
	G.say(tr("Search area marked · %s")%data.name,"radio")

## Two plausible projects for the open container. Actions use the same
## live recipe browser; recommendations never alter loot rolls.
func suggestions(box:ItemBox)->Array:
	var candidates:={}; var stock:=snapshot()
	var selected:=[]
	for i in box.items:
		if not usable(i): continue
		for rid in uses.get(i.id,[]):
			var r:PackedStringArray=book[rid]
			if G.player.level(r[4].get_slice(":",0))<int(r[4].get_slice(":",1)): continue
			if not candidates.has(rid):
				var pl:=plan(r,stock)
				var score:float=40. if pl.why=="" else (16.-pl.short*4.)
				if r[2]=="Construction": score-=5.
				if rid in ["spear","rags","bowstring","wire","arrows","nails","salad","grip","tins"]: score+=4.
				candidates[rid]=score
			candidates[rid]+=1.5
		if i.id in ["towel","tshirt","jeans","shorts","rag","shirt","rope","bowstring","branch","plank"] and not G.player.find(func(it): return it.has("bow")):
			candidates.shortbow=maxf(29.,candidates.get("shortbow",0.))
	var ordered:=candidates.keys()
	ordered.sort_custom(func(a,b): return candidates[a]>candidates[b])
	for key in ordered.slice(0,2): selected.append(key)
	return selected
