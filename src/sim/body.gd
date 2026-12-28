class_name Body extends RefCounted
## Physiology of a living person: needs, temperature, mood and wounds per body part. Used by the player and by survivors.
const PARTS:=["head","neck","torso","abdomen","l_arm","r_arm","l_hand","r_hand","l_leg","r_leg","l_foot","r_foot"]
const SLOT:={"head":"head","neck":"","torso":"top","abdomen":"top","l_arm":"top","r_arm":"top","l_hand":"hands","r_hand":"hands","l_leg":"legs","r_leg":"legs","l_foot":"feet","r_foot":"feet"}
var hp:=100.0
var hunger:=12.0; var thirst:=12.0; var fatigue:=8.0; var stamina:=100.0; var cal:=2200.0; var vit:=70.0; var protein:=60.0
var temp:=37.0; var wet:=0.0; var dirt:=5.0
var panic:=0.0; var stress:=5.0; var bored:=0.0; var morale:=65.0
var sick:=0.0; var infection:=0.0; var infected:=false; var antib:=0.0; var painkill:=0.0; var calm:=0.0
var smoke:=0.0
var parts:={}
var asleep:=false
var cause:=""
var fx:={}            # summed trait effects
func _init()->void:
	for p in PARTS: parts[p]={"cut":0.0,"bite":false,"bleed":0.0,"dress":0.0,"clean":1.0,"frac":0.0,"germ":0.0,"splint":false,"deep":false,"stitched":false}
func f(k:String)->float: return float(fx.get(k,0.0))
func pain()->float:
	var p:=0.0
	for k in PARTS: var w:Dictionary=parts[k]; p+=w.cut*.35+w.frac*.6+w.germ*.35+(18.0 if w.bite else 0.0)
	return clampf(p*(1.0-painkill*.8),0,100)
func bleeding()->float:
	var b:=0.0
	for k in PARTS: b+=parts[k].bleed*(1.0-parts[k].dress*.95)
	return b
func leg_factor()->float:
	var v:=0.0
	for k in ["l_leg","r_leg","l_foot","r_foot"]: v=maxf(v,parts[k].cut*.004+parts[k].frac*(.0045 if parts[k].splint else .007))
	return clampf(1.0-v,.3,1.0)
func arm_factor()->float:
	var v:=0.0
	for k in ["l_arm","r_arm","l_hand","r_hand"]: v+=parts[k].cut*.0025+parts[k].frac*.006
	return clampf(1.0-v,.35,1.0)
func wound(p:String,cut:float,bleed:float,bite:=false,frac:=0.0)->void:
	var w:Dictionary=parts[p]; w.cut=minf(100,w.cut+cut); w.bleed=minf(3.0,w.bleed+bleed); w.dress=0.0; w.clean=minf(w.clean,.55 if not bite else .1); w.bite=w.bite or bite; w.frac=minf(100,w.frac+frac); w.stitched=false
	if w.cut>45: w.deep=true
	hp-=cut*.14+frac*.08; stress+=6
## env: ambient temperature at the body; ins/rain: clothing; act: exertion 0..1; m: minutes
func tick(m:float,env:float,ins:float,act:float,raining:float,rain_prot:float,mult:float,shelter:bool,company:bool)->void:
	var h:=m/60.0; var sl:=.55 if asleep else 1.0
	hunger+=h*3.5*sl*(1.0+act*.7)*(1.0+f("hunger"))*mult; thirst+=h*4.8*sl*(1.0+act*.9+maxf(0,env-26)*.06)*(1.0+f("thirst"))*mult; cal-=h*(75+act*260)*mult; vit=maxf(0,vit-h*1.1); protein=maxf(0,protein-h*1.0)
	if asleep: fatigue-=h*12.5
	else: fatigue+=h*4.4*(1.0+act*.35)*(1.0+f("sleep"))*(1.0+sick*.006)
	hunger=clampf(hunger,0,100); thirst=clampf(thirst,0,100); fatigue=clampf(fatigue,0,100); cal=clampf(cal,-6000,6000)
	wet+=h*160.0*raining*(1.0-rain_prot)-h*(9.0+maxf(0,env-8)*1.6+(12 if shelter else 0)); wet=clampf(wet,0,100); dirt=clampf(dirt+h*(.5+act*2.5),0,100)
	# heat balance: clothing shifts the comfort point, wetness strips insulation, exertion warms
	var comfort:=21.0-ins*26.0*(1.0-wet*.0075)*(1.0+f("cold")*.4)-act*9.0+wet*.07*(1.0-f("cold")); var diff:=env-comfort; var goal:=37.0+clampf(diff,-34,22)*(.11 if diff<0 else .09)
	if diff>-4 and diff<5: goal=37.0
	temp=lerpf(temp,goal,1.0-exp(-m/75.0))
	var germs:=0.0
	for k in PARTS:
		var w:Dictionary=parts[k]
		if w.cut<=0 and w.frac<=0 and not w.bite: continue
		hp-=w.bleed*(1.0-w.dress*.95)*m*.42; w.bleed=maxf(0,w.bleed-h*(.35+w.dress*1.8+(1.2 if w.stitched else 0.0))); w.dress=maxf(0,w.dress-h*.02)
		var heal=(1.0+f("heal"))*(1.0+w.dress*.8)*(1.0+(.7 if w.stitched else 0.0))*(1.0 if hunger<65 else .4)*(1.25 if asleep else 1.0)*(.7+vit*.005)
		w.cut=maxf(0,w.cut-h*.75*heal*(.45 if w.deep and not w.stitched else 1.0)*(.3 if w.germ>30 else 1.0)); w.frac=maxf(0,w.frac-h*.16*heal*(1.8 if w.splint else 1.0))
		if w.cut>4: w.germ+=h*((1.0-w.clean)*(2.4 if w.dress<=0.05 else 1.0)*(1.0+dirt*.01)-(antib*3.0)-.42*(1.0 if vit>25 else .4))
		else: w.germ-=h*2.0
		w.germ=clampf(w.germ,0,100); germs=maxf(germs,w.germ)
		if w.cut<=0: w.deep=false; w.bleed=0.0; if w.bite and not infected: w.bite=false
		if w.frac<=0: w.splint=false
	antib=maxf(0,antib-h*.05); painkill=maxf(0,painkill-h*.18); calm=maxf(0,calm-h*18.0)
	if germs>40: sick=minf(100,sick+h*(germs-35)*.09)
	else: sick=maxf(0,sick-h*(1.2+antib*3.0+(1.5 if asleep else 0.0)))
	if infected:
		infection+=h*1.55
		if infection>45: sick=maxf(sick,infection-30)
		if infection>=100: hp-=h*40.0; cause="the infection"
	if temp<35.6 and wet>25: sick=minf(100,sick+h*2.2)
	# mind
	if f("smoker")>0: smoke=minf(100,smoke+h*4.0); if smoke>50: stress+=h*(smoke-50)*.06
	bored=clampf(bored+h*(2.6 if shelter and act<.2 and not asleep else -3.0)*(0.4 if company else 1.0),0,100)
	stress=clampf(stress-h*(3.2 if panic<10 else 0.0)-calm*.02*h,0,100)
	var mg:=68.0-bored*.28-stress*.24-pain()*.22-maxf(0,hunger-45)*.35-maxf(0,thirst-45)*.35-dirt*.10-wet*.08-sick*.2+(8.0 if company else 0.0)-(12.0 if absf(temp-37.0)>1.0 else 0.0); morale=clampf(lerpf(morale,mg,1.0-exp(-h*.16)),0,100)
	# vitality
	var dmg:=0.0
	if hunger>92: dmg+=.9; cause="starvation"
	if thirst>90: dmg+=2.6; cause="dehydration"
	if temp<33.6: dmg+=(33.6-temp)*3.2; cause="hypothermia"
	if temp>40.1: dmg+=(temp-40.1)*4.0; cause="heatstroke"
	if sick>80: dmg+=(sick-80)*.14; cause="sickness"
	if bleeding()>.05: cause="blood loss"
	if dmg>0: hp-=dmg*h*1.0
	elif bleeding()<.05 and hunger<72 and thirst<72: hp+=h*(1.5+(2.0 if asleep else 0.0))*(1.0+f("heal")*.5)*(.4 if sick>40 else 1.0)
	hp=clampf(hp,0,100)
func moodles()->Array: # [id, level 1..4, good]
	var o:=[]; var lv:=func(v:float,a:Array)->int:
		var n:=0
		for t in a: if v>=t: n+=1
		return n
	var add:=func(id:String,n:int,good:=false): if n>0: o.append([id,n,good])
	add.call("hunger",lv.call(hunger,[25,45,70,90])); if hunger<5: add.call("fed",1,true)
	add.call("thirst",lv.call(thirst,[22,42,68,88])); add.call("tired",lv.call(fatigue,[55,70,84,94])); add.call("exhausted",lv.call(100.0-stamina,[45,65,82,94]))
	add.call("bleeding",lv.call(bleeding(),[.05,.5,1.2,2.2])); add.call("pain",lv.call(pain(),[12,30,52,75])); add.call("sick",lv.call(sick,[15,38,62,82]))
	add.call("cold",lv.call(37.0-temp,[.7,1.5,2.5,3.4])); add.call("hot",lv.call(temp-37.0,[.7,1.4,2.2,3.0])); add.call("wet",lv.call(wet,[18,42,68,88]))
	add.call("panic",lv.call(panic,[8,32,58,82])); add.call("stress",lv.call(stress,[28,48,68,86])); add.call("bored",lv.call(bored,[35,55,75,92])); add.call("sad",lv.call(100.0-morale,[52,66,80,92]))
	add.call("hurt",lv.call(100.0-hp,[15,38,62,82])); add.call("dirty",lv.call(dirt,[55,75,90,98])); return o
func save()->Dictionary:
	var s:={}
	for k in ["hp","hunger","thirst","fatigue","stamina","cal","vit","protein","temp","wet","dirt","panic","stress","bored","morale","sick","infection","infected","antib","painkill","calm","smoke","parts","cause","fx"]: s[k]=get(k)
	return s.duplicate(true)
func load_from(s:Dictionary)->void: for k in s: set(k,s[k])
