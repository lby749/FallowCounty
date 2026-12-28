class_name Loot extends RefCounted
## Contextual loot: the table is chosen by container type and room; the yield falls with world age and earlier looting.
static var tab:={}
static var bundles:={}
static func kit(b:ItemBox,spec:String,budget:int,rng:RandomNumberGenerator)->int:
	var used:=0
	for part in spec.split(","):
		if used>=budget: break
		var id:=part.get_slice("*",0)
		var count:=int(part.get_slice("*",1)) if "*" in part else 1
		for q in (1 if DB.items[id].has("stack") else mini(count,budget-used)):
			var i:=Item.make(id,count)
			if i.cat() in ["melee","gun","tool","cloth"]: i.cond=rng.randf_range(.45,.94)
			if i.cat()=="water": i.water=float(i.g("cap"))*.64
			if i.has("gas") and rng.randf()<.6: i.gas=snappedf(rng.randf_range(.08,.55)*float(i.g("gas")),.1)
			if i.has("note"): i.text=Story.note(rng)
			if b.fits(i): b.add(i); used+=1
	return used
static func _load()->void:
	for r in DB.table("bundles"): bundles[r[0]]=r.slice(1)
	for r in DB.table("loot"):
		var L:=[]; var tot:=0.0
		for e in r[2].split(","): var p:PackedStringArray=e.split(":"); tot+=float(p[1]); L.append([p[0],float(p[1]),int(p[2]) if p.size()>2 else 1])
		tab[r[0]]=[int(r[1].get_slice("-",0)),int(r[1].get_slice("-",1)),L,tot]
static func fill(b:ItemBox,type:String,room:String,rng:RandomNumberGenerator,mult:float,days:float,power_days:float,world:=0)->void:
	if tab.is_empty(): _load()
	var k:=type+"/"+room
	if not tab.has(k): k=type
	if not tab.has(k): return
	var t:Array=tab[k]; var n:=rng.randf_range(t[0],t[1]+.99)*mult; n=int(n)+(1 if rng.randf()<n-int(n) else 0)
	var kit_key:=k if bundles.has(k) else type
	if bundles.has(kit_key) and n>=1 and rng.randf()<.78:
		var opts:PackedStringArray=bundles[kit_key]
		var spec:String=opts[rng.randi()%opts.size()]
		if world==4 and type in ["wardrobe","locker"] and rng.randf()<.46: spec="sweater,wintergloves,beanie"
		if world==2 and type in ["tent","crate"] and rng.randf()<.32: spec="fishingrod,bait*4,rope"
		if world==3 and type in ["toolchest","crate","trunk"] and rng.randf()<.48: spec="wrench,scrapmetal*2,pipes"
		if world==1 and k in ["crate/barn","metalshelf/shed"] and rng.randf()<.33: spec="hoe,seed_potato*4,rope"
		# Use the normal age and spoilage calculation for bundled groceries too.
		var before:=b.items.size()
		n-=kit(b,spec,int(n),rng)
		for i in b.items.slice(before):
			if i.cat()=="food" and float(i.g("d",9999))<900:
				i.age=maxf(0.,days-(power_days if type=="fridge" else 0.))*rng.randf_range(.8,1.1)+rng.randf()*.8
	for q in int(n):
		var x:float=rng.randf()*t[3]
		for e in t[2]:
			x-=e[1]
			if x>0.0: continue
			if not DB.items.has(e[0]): push_warning("loot item? "+e[0]); break
			var i:=Item.make(e[0],rng.randi_range(maxi(1,e[2]/3),e[2])); var c:=i.cat()
			if c in ["melee","gun","tool","cloth"]: i.cond=clampf(rng.randf_range(.35,1.0),.1,1.0)
			if c=="gun" and not i.has("bow") and rng.randf()<.5: i.ammo=rng.randi()%(int(i.g("mag"))+1)
			if c=="food" and float(i.g("d",9999))<900: i.age=maxf(0.0,days-(power_days if type.begins_with("fridge") or type=="freezer" or type=="shopfreezer" else 0.0))*rng.randf_range(.8,1.1)+(rng.randf()*.8 if not type.contains("freezer") else 0.0)
			if c=="food" and i.stage()==2 and rng.randf()<.5: break
			if c=="water" and rng.randf()<.5: i.water=float(i.g("cap"))*rng.randf()
			if i.has("gas"): i.gas=snappedf(rng.randf()*float(i.g("gas")),.1) if rng.randf()<.6 else 0.0
			if i.has("batt"): i.charge=rng.randf_range(.2,1.0)
			if i.has("note"): i.text=Story.note(rng)
			if b.weight()+i.weight()<=b.cap*1.05: b.add(i)
			break
