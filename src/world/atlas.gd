extends RefCounted
## Original county plans. Each nonempty cell is a 41x37 m parcel within a
## street ring. Connectors are expressed in intersections, not absolute pixels.
const LABELS:=["Marrow Creek · Original","Twin Rivers","Heron Lake","Eastport","Frostpine","Connected county"]
const TITLES:=["MARROW CREEK","TWIN RIVERS","HERON LAKE","EASTPORT","FROSTPINE","FALLOW COUNTY"]
const DESCRIPTIONS:=[
	"Compact town. Short walks between homes, stores and the river bridge.",
	"Three bridges connect the county. Farms lie west of the river and the power yard is across it.",
	"Take the long shore road or the narrow causeway. Fish are plentiful and fog settles by the lake.",
	"Apartment blocks and cargo piers. Tools and fuel are common, and the docks draw larger crowds.",
	"Snowbound logging camps separated by forests. Stock warm clothes and fuel for long trips.",
	"Northwest pine forests, northeast lake, southwest farms, southeast port. Follow the highways across all four."
]
const COLORS:=[Color("99b184"),Color("a8bd80"),Color("81babe"),Color("dfa063"),Color("c7deeb"),Color("ffba73")]
const THEMES:=["Classic town","Fields and bridges","Water and fog","Dense industrial city","Winter wilderness","Four regions · one world"]
const LETTERS:={"Y":"works","R":"res","A":"flats","S":"shops","M":"medical","G":"grocery","H":"shops2","F":"fire","C":"civic","E":"school","I":"industry","B":"farmland","K":"camp","L":"mill","W":"water","P":"quay","D":"freight","V":"village","T":"truckstop","X":"orchard","O":"market","J":"lodge"}
const HOME:=[Vector2i(0,0),Vector2i(2,5),Vector2i(1,5),Vector2i(4,4),Vector2i(7,7),Vector2i(2,18)]
const MAPS:=[
	[],
	[
	".XB........",
	".VB....KVE.",
	"..T....MGV.",
	".RGER...W..",
	".RACS..K...",
	".RSHR..T.V.",
	".RFMV...BG.",
	"....B..RSD.",
	".B..X..HID.",
	".XO.B..RAV.",
	".VB.....T..",
	"...K.....K."
	],
	[
	"....K.J....",
	"..VGB.TVV..",
	"..AWS.HER..",
	".K.......K.",
	".JG......P.",
	".RMC....VAK",
	".RSA....RHI",
	".BF......D.",
	"..K.....PK.",
	"...JO.TVK..",
	"...BVG.B...",
	".K.......J."
	],
	[
	"..B...K....",
	".VE..RD....",
	".BTR.HSDP..",
	"..RAAAG....",
	".RGASCMIP..",
	".ERSHRA....",
	".FAAMGDDP..",
	"..ASRTA....",
	".KRGHCVDP..",
	"...D..W....",
	".BXB..GDK..",
	"..V.K......"
	],
	[
	".K.....K.L.",
	".JLV...BTV.",
	"..TG...K...",
	"....K......",
	".BV.K...K..",
	".WL...J..L.",
	".TR...VEG..",
	".K....HRM..",
	"...K..CFA..",
	".V.B..J....",
	".BX....TDI.",
	"....K...KV."
	]
]
# x1, y1, x2, y2, paving (4 asphalt, 7 gravel). Town streets are added separately.
const ROADS:=[
	[],
	[[2,0,2,10,4],[4,2,4,11,4],[7,1,7,10,4],[9,1,9,11,4],[1,2,10,2,4],[0,6,11,6,4],[1,10,10,10,4],[2,8,4,8,7],[3,11,4,11,7],[8,11,10,11,7]],
	[[1,1,1,10,4],[2,1,2,9,7],[9,1,9,11,4],[10,2,10,10,7],[1,2,10,2,4],[1,9,10,9,4],[2,6,9,6,4],[5,0,5,2,7],[6,0,6,2,7],[1,11,10,11,7],[3,9,3,11,7],[8,9,8,11,7]],
	[[2,0,2,12,4],[4,2,4,11,4],[6,0,6,11,4],[8,2,8,10,4],[0,2,8,2,4],[0,4,9,4,4],[0,6,9,6,4],[0,8,9,8,4],[1,10,9,10,4],[2,11,6,11,7],[9,9,9,11,7]],
	[[1,0,1,11,7],[3,1,3,10,4],[7,0,7,9,4],[9,0,9,12,7],[1,2,10,2,7],[1,5,5,5,7],[2,7,10,7,4],[2,9,5,9,7],[1,11,9,11,4],[4,3,4,5,7],[6,5,10,5,7],[7,9,7,11,7]]
]
# District title, street column and row, field note, specialty.
const AREAS:=[
	[],
	[["Orchard Road",1,1,"Farm stores, two wells and a road south.","farm"],["Old crossing",2,5,"Houses, a shopping street and the county offices.","town"],["East schoolhouse",8,2,"The school and a clinic are close to the north bridge.","care"],["Foundry Bend",8,8,"Workshops, containers, the transformer and fuel valve.","industry"],["South pasture",2,9,"An orchard, seeds and an open market.","farm"],["Herder’s camp",9,11,"Food and a spare tent at the last bend.","wild"]],
	[["North reservoir",3,2,"A pumping station and an old fishing settlement.","water"],["West shore",1,5,"The clinic, the library and a warm place to sleep.","care"],["East ferry",9,5,"A dock and service station across the causeway.","industry"],["Reed beds",3,9,"Lakeside cabins with camp gear.","wild"],["South market",5,10,"Farm shops carry produce and seed.","farm"],["Last inlet",9,11,"A lodge at the end of the gravel road.","wild"]],
	[["Highland plots",2,1,"Rural supplies before the highway reaches the city.","farm"],["Mercer blocks",4,4,"Busy apartment courtyards. Watch the stairs.","town"],["Medical mile",6,4,"Two clinics and a row of pharmacies.","care"],["Pier 6",8,6,"Cargo chests hold repair parts and fuel.","industry"],["East channel",8,8,"A waterfront road with few ways out.","water"],["Salt works",7,10,"The water station and a few abandoned warehouses.","industry"]],
	[["Pine summit",2,1,"Snowed-in sawmills. Look for warm clothes.","wild"],["North pass",9,1,"The last fuel before a long drive through the trees.","industry"],["West mills",1,5,"A pump house and a timber camp.","water"],["Rangers’ rest",7,7,"A valley clinic and a fire station with a radio.","care"],["Cold pasture",2,10,"Greenhouses, livestock and fields.","farm"],["South generators",9,10,"Stay on the plowed road to the fuel depot.","industry"]]
]
# Tile coordinates in the continuous county. Leave one connector block
# between adjacent towns, so highway links never overwrite a lot.
const BLOCKS:=[4,2,1,3]
static func offset(i:int)->Vector2i: return Vector2i((i%2)*12,(i/2)*13)
static func local(x:float,y:float)->int: return BLOCKS[(1 if x>=630 else 0)+(2 if y>=628 else 0)]
static func rows(id:int)->Array:
	if id!=5: return MAPS[id]
	var out:=[]
	for pair in [[4,2],[1,3]]:
		if out.size(): out.append(".".repeat(23))
		for y in 12: out.append(MAPS[pair[0]][y]+"."+MAPS[pair[1]][y])
	return out
static func areas(id:int)->Array:
	if id!=5: return AREAS[id]
	var out:=[]
	for i in 4:
		for a in AREAS[BLOCKS[i]]:
			out.append([a[0],a[1]+offset(i).x,a[2]+offset(i).y,a[3],a[4]])
	return out
static func corner(col:int,row:int)->Vector2i: return Vector2i(29+52*col,28+48*row)
static func centre(col:int,row:int)->Vector2: return Vector2(corner(col,row))+Vector2(29.5,27.5)
static func region_at(world:int,x:float,y:float)->int:
	var zones:=areas(world)
	var nearest:=-1; var distance:=INF
	for index in zones.size():
		var a:Array=zones[index]; var d:=Vector2(x,y).distance_squared_to(centre(a[1],a[2]))
		if d<distance: distance=d; nearest=index
	return nearest
static func water(world:int,x:float,y:float)->bool:
	if world==5:
		var id:=local(x,y)
		return water(id,x-(624 if x>=630 else 0),y-(624 if y>=628 else 0))
	match world:
		0: return absf(x-272.-sin(y*.031)*9.-sin(y*.083)*3.)<6.5 or Vector2((x-292)/20.,(y-74)/26.).length_squared()<1.
		1:
			var river:=315.+sin(y*.024)*8.+sin(y*.044)*3.4
			return absf(x-river)<10.+sin(y*.034)*3. or Vector2((x-115.)/64.,(y-408.)/22.).length_squared()<1. or Vector2((x-547.)/26.,(y-240.)/35.).length_squared()<1.
		2:
			var v:=Vector2((x-320.)/135.,(y-315.)/128.)
			var rim:=1.+.047*cos(y*.067)+.065*sin(x*.060)
			return v.length_squared()<rim or (y<340 and absf(x-318.-sin(y*.031)*9.)<8.) or (y>368 and absf(x-314.-sin(y*.028)*9.)<6.5)
		3:
			var coast:=465.+sin(y*.035)*5.+sin(y*.012)*6.
			if x>coast: return true
			return Vector2((x-394.)/51.,(y-42.)/30.).length_squared()<1.0 or (x<105. and absf(y-315.-sin(x*.07)*6.)<9.)
		4:
			var line:=286.+sin(y*.018)*50.+cos(y*.05)*8.
			return absf(x-line)<8.+sin(y*.06)*2. or Vector2((x-325.)/64.,(y-187.)/53.).length_squared()<1. or Vector2((x-527.)/42.,(y-464.)/50.).length_squared()<1.
	return false
static func network(world:int)->Dictionary:
	var paths:={}
	if world==5:
		for i in 4:
			var off:=offset(i)
			var part:=network(BLOCKS[i])
			for k in part: paths[Vector3i(k.x+off.x,k.y+off.y,k.z)]=part[k]
		for link in [[9,2,14,2],[9,9,14,9],[9,15,14,15],[9,19,14,19],[9,23,14,23],[2,9,2,15],[9,9,9,15],[14,9,14,15],[20,9,20,15]]:
			var pos:=Vector2i(link[0],link[1]); var end:=Vector2i(link[2],link[3])
			var step:=(end-pos).sign()
			while pos!=end:
				paths[Vector3i(pos.x,pos.y,step.y)]=4; pos+=step
		return paths
	for seg in ROADS[world]:
		var a:=Vector2i(seg[0],seg[1]); var b:=Vector2i(seg[2],seg[3]); var d:=(b-a).sign()
		while a!=b:
			paths[Vector3i(a.x,a.y,1 if d.y!=0 else 0)]=seg[4]; a+=d
	for y in MAPS[world].size():
		var row:String=MAPS[world][y]
		for x in row.length():
			var kind:=row[x]
			if kind==".": continue
			var gravel:=kind in ["B","X","L","J","K"]
			for k in [Vector3i(x,y,0),Vector3i(x,y,1),Vector3i(x+1,y,1),Vector3i(x,y+1,0)]:
				if not paths.has(k) or not gravel: paths[k]=7 if gravel else 4
	return paths

# Additional land outside the four towns. Each nonempty parcel is reached
# by the same road graph that drives the map and compass.
const RURAL:={
	Vector2i(2,2):"K",Vector2i(6,1):"L",Vector2i(10,2):"B",Vector2i(15,1):"X",
	Vector2i(20,1):"K",Vector2i(24,2):"Y",Vector2i(27,5):"D",Vector2i(27,9):"K",
	Vector2i(1,7):"X",Vector2i(1,11):"Y",Vector2i(1,16):"B",Vector2i(1,20):"K",
	Vector2i(1,24):"L",Vector2i(2,28):"Y",Vector2i(6,29):"B",Vector2i(11,29):"K",
	Vector2i(16,29):"L",Vector2i(20,29):"Y",Vector2i(23,28):"D"
}
const SHIFT:=Vector2i(156,144)
static func county_roads()->Dictionary:
	var result:={}
	var base:=network(5)
	for k in base: result[k+Vector3i(3,3,0)]=base[k]
	for point in RURAL:
		var horizontal:bool=point.x<=2 and point.y>2 and point.y<28 or point.x==27
		var end:=Vector2i(5 if point.x<=2 else 24,point.y) if horizontal else Vector2i(point.x,5 if point.y<3 else 26)
		var pos:Vector2i=point; var step:=(end-pos).sign()
		while pos!=end:
			var start:=pos.min(pos+step)
			var key:=Vector3i(start.x,start.y,0 if horizontal else 1)
			if not result.has(key): result[key]=7
			pos+=step
		for edge in [Vector3i(point.x,point.y,0),Vector3i(point.x,point.y,1),Vector3i(point.x+1,point.y,1),Vector3i(point.x,point.y+1,0)]:
			if not result.has(edge): result[edge]=7
	for segment in [[2,5,27,5],[2,26,24,26],[5,2,5,29],[24,2,24,12]]:
		var p:=Vector2i(segment[0],segment[1]); var to:=Vector2i(segment[2],segment[3]); var step:=(to-p).sign()
		while p!=to:
			var key:=Vector3i(p.x,p.y,step.y)
			if not result.has(key): result[key]=7
			p+=step
	return result
static func shore(x:float,y:float,side:float)->bool:
	var depth:=minf(minf(x,y),minf(side-1.-x,side-1.-y))
	return depth<minf(side*.024,24.)*(.80+.17*sin(x*.041+y*.035)+.11*cos(y*.079-x*.064))
static func county_water(x:float,y:float)->bool:
	if shore(x,y,1600.): return true
	if Vector2((x-370.)/102.,(y-88.)/42.).length_squared()<1. or Vector2((x-94.)/53.,(y-760.)/106.).length_squared()<1.: return true
	if Vector2((x-795.)/113.,(y-1510.)/53.).length_squared()<1.: return true
	return water(5,x-SHIFT.x,y-SHIFT.y)

# Name, floor plan, two leads, obstacles, opening note, two clues and ending.
const SITES:=[
	["Random","","","","","","Keep the selected region and building preferences."],
	["Lookout 7","h_cabin","camp","radio","strap","bell","Three whistles, then silence. Follow the ranger’s trail to get FM 91.4 back on air.","A ranger’s log: I left the blue roll at camp. Bring a blade for the knot.","The roll holds a frequency and a warning. Silence the alarm on the transmitter kit.","The last recording is a child practising the call sign. Bring the transmitter parts to the station."],
	["Mercy Clinic","clinic","medic","guard","strap","pry","An ambulance came back empty. Trace the missing night shift to the barricade.","The driver left a red case on the route. Its strap is tied with a surgical knot.","A triage tag says the team went on foot. Check the jammed service chest at the barricade.","Inside the lid, a tally of twelve patients. All twelve signed their own names on the way out."],
	["Willow Farm","h_farm","garden","water","free","pry","The well ran dry. Recover the last seed stock and find parts for the pump.","A note in flour: Save the seed bag first. We can still plant if the pumps come back.","A muddy receipt points to the pipe crew’s crate. Find a pry bar or risk making noise.","A sprout has taken root in the damp packing straw. Take the seals to the waterworks."],
	["Mill No. 4","factory","tools","wire","pry","bell","A breaker tripped during the last shift. Recover tools and trace the blackout.","A grease print marks the repair chest. Its lid is jammed. Breaking it will be loud.","The fuse was pulled by hand. Take a screwdriver to the alarm on the parts case.","A warning is etched into the lid: We cut the power to stop the presses. Take the parts to the substation."],
	["Wolf Ridge","wild","roof","camp","strap","free","No roof, no road. Find the lost climber’s pack, then follow the trail of a missing rope team.","Matches and a tarp survived the fall. The climbers left a saw and ropes tied up at their last shelter.","A torn route card points to the blue roll. Someone took the injured climber down through the trees.","Two names are crossed off the search list. Both made it down. The bedroll and hatchet are yours."],
	["Loon Point","wild","pantry","water","free","pry","The boat drifted off. Fish from shore, then trace a family’s abandoned food run.","A rod and bait washed ashore. A list of six names leads to their missing provisions.","The food is still sealed. A wrench mark points to the pump crew’s jammed crate.","Six names again, signed in grease. The crew took the family inland. Bring the seals to the waterworks."]
]
const SITE_CELLS:=[
	[Vector2i(60,14),Vector2i(40,150),Vector2i(52,262),Vector2i(210,210)],
	[Vector2i(7,1),Vector2i(3,6),Vector2i(1,8),Vector2i(8,8)],
	[Vector2i(1,3),Vector2i(2,5),Vector2i(3,10),Vector2i(10,6)],
	[Vector2i(1,8),Vector2i(6,4),Vector2i(2,0),Vector2i(7,4)],
	[Vector2i(1,0),Vector2i(8,7),Vector2i(3,9),Vector2i(9,10)]
]
static func sites_for(world:int)->Array:
	var ids:=[0,1,2,3,4]
	if world in [4,5]: ids.append(5)
	if world in [2,5]: ids.append(6)
	return ids
static func site_anchor(world:int,site:int)->Vector2:
	if site==5: return Vector2(586,310)+(Vector2(SHIFT) if world==5 else Vector2.ZERO)
	if site==6: return Vector2(410,213)+(Vector2(SHIFT)+Vector2(624,0) if world==5 else Vector2.ZERO)
	if world==0: return Vector2(SITE_CELLS[0][site-1])
	var district:int=BLOCKS[site-1] if world==5 else world
	var cell:Vector2i=SITE_CELLS[district][site-1]
	if world==5: cell+=offset(site-1)
	return Vector2(corner(cell.x,cell.y)+Vector2i(9,9)+(SHIFT if world==5 else Vector2i.ZERO))
