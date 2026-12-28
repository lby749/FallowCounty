class_name Net extends Node
## Co-op over ENet. The host simulates the dead, survivors, weather and time. Every player simulates their own body and
## actions, and any change to the shared world (furniture, containers, doors, floors, cars, bodies) is found by comparing
## a coarse signature with the last one everybody agreed on, then sent as a whole record. Last writer wins.
const PORT:=27015; const LAN:=27016; const PROTO:=2; const MAX_MATES:=7
const CLIPS_DT:=1./30.
const RTT_LIMIT:=360
var sequence:=0
var ping_at:=0
const Invite=preload("res://src/net/invites.gd")
var active_port:=PORT
var epoch:=0
var lan_error:=false
var room_key:=""
var discover_to:=[]
var last_endpoint:=""
var claim_id:=0
var waiting_claims:={}

var waiting_for_world:=false
var host_addresses:=[]
var lookup:=-1
var lookup_port:=PORT
var mapping_pending:=false
var mapped_port:=0
var test_local:=false
func _ready()->void:
	test_local=Array(OS.get_cmdline_user_args()).any(func(k): return k.begins_with("--test="))
class Mate:
	var pose_seq:=-1
	var last_echo:=-1
	var rtt_samples:=[]
	var lift:=0.; var id:=0; var slot:=0; var save_key:=""; var name:=""; var x:=0.0; var z:=0.0; var l:=0; var y:=0.0; var yaw:=0.0; var tx:=0.0; var tz:=0.0; var tyaw:=0.0; var clip:="stand"; var rate:=1.0; var acts:=-1; var crouch:=false; var sleeping:=false; var dead:=false; var car:=-1; var rider:=false; var torch:=false; var hum:Humanoid; var lamp:OmniLight3D; var tag:Label; var look:=[]; var ready:=false; var net; var seen:=0.0; var ping:=0
	func alive()->bool: return ready and not dead
	func bitten(a)->void: net.send(id,["bite",a.x,a.z]); hum.act("hit_chest")
var app; var G:Game=null
var peer:MultiplayerPeer=null
const Funnel=preload("res://src/net/funnel.gd")
var funnel:=Funnel.new()
var web_room:=false
var access:=""
var waiting_auth:={}
func _socket()->WebSocketMultiplayerPeer:
	var ws:=WebSocketMultiplayerPeer.new()
	ws.inbound_buffer_size=16777216; ws.outbound_buffer_size=16777216
	ws.max_queued_packets=512
	return ws
func _timeout(id:int,wait:int)->void:
	if peer is ENetMultiplayerPeer:
		var remote:ENetPacketPeer=peer.get_peer(id)
		if remote: remote.set_timeout(32,5000,wait)

var slot:=0                 # 0 = host
var mates:={}               # slot -> Mate
var me:=""                  # own name
var my_ch:={}               # character sheet, for joining and for starting over after death
var htime:=0.0              # host clock, minutes
var quiet:=false            # applying something remote: do not echo it
var state:="off"            # off, connecting, loading, on
var pend:=[]
var seen:={}                # key -> signature everybody has
var b_fl:PackedByteArray; var b_ro:PackedByteArray; var b_bl:PackedInt32Array
var hot:={}; var gone:={}; var ring:=[]; var ri:=0; var clk:={"p":0.0,"z":0.0,"n":0.0,"w":0.0,"t":0.0,"np":0.0,"s":0.0,"lan":0.0,"full":0.0}
var zmap:={}; var zdead:={}; var ntgt:={}; var look_sig:=0; var snd_left:=25.0; var np_sig:=0; var prog_sig:=""; var last_ch:=""
var udp:PacketPeerUDP=null; var rooms:={}; var up:Thread=null; var up_msg:=""; var wan:=""; var mapped:=false; var since:=0.0; var drv:=-1
func online()->bool: return state=="on"
func client()->bool: return slot!=0 # -1 while joining
func count()->int: return 1+mates.size()
# ---- connection ---------------------------------------------------------------------------------------------------------
func host(g:Game,port:=PORT,public_room:=false)->String:
	stop()
	if not g.gen.pending.is_empty(): g.stream_nearby(true)
	if public_room:
		var sock:=_socket()
		if sock.create_server(Funnel.PORT,"127.0.0.1")!=OK: return "本机 27017 端口已占用。"
		access=Crypto.new().generate_random_bytes(16).hex_encode()
		var error:=funnel.start(access,test_local)
		if error!="": sock.close(); access=""; return error
		web_room=true; active_port=Funnel.PORT; peer=sock; slot=0
		_signals(); _attach(g); me=g.player.pname; my_ch=sheet(g.player); state="on"; htime=g.time; _baseline()
		g.paused=false; g.speed=1; return ""
	var p:=ENetMultiplayerPeer.new()
	if test_local: p.set_bind_ip("127.0.0.1")
	var e:=p.create_server(port,MAX_MATES)
	if e!=OK and port==PORT:
		for alt in range(PORT+2,PORT+7):
			p=ENetMultiplayerPeer.new()
			if test_local: p.set_bind_ip("127.0.0.1")
			e=p.create_server(alt,MAX_MATES)
			if e==OK: port=alt; break
	if e!=OK: return tr("Port %d is in use. Is another room already open on this computer?")%port
	active_port=port; room_key=Crypto.new().generate_random_bytes(8).hex_encode(); host_addresses=Invite.adapters()
	peer=p; slot=0; _signals(); _attach(g); me=g.player.pname; my_ch=sheet(g.player); state="on"; htime=g.time; _baseline(); _lan_host(); g.paused=false; g.speed=1; return ""
func join(addr:String,ch:Dictionary)->String:
	var address:=Invite.endpoint(addr)
	if address.is_empty(): return tr("Check the invite code or address.")
	stop(); last_endpoint=addr.strip_edges()
	var ip:=address; var port:=PORT
	if ip.count(":")==1: port=int(ip.get_slice(":",1)); ip=ip.get_slice(":",0)
	slot=-1; me=str(ch.name).strip_edges().left(24); my_ch=ch.duplicate(true)
	state="connecting"; since=0.0; active_port=port
	if address.begins_with("wss://") or address.begins_with("ws://"):
		web_room=true; access=address.get_slice("#",1)
		var socket:=_socket()
		if socket.create_client(address.get_slice("#",0))!=OK: stop(); return tr("That address does not work.")
		peer=socket; _signals(); return ""
	if not ip.is_valid_ip_address():
		lookup=IP.resolve_hostname_queue_item(ip,IP.TYPE_IPV4); lookup_port=port
		if lookup<0: stop(); return tr("That address does not work.")
		return ""
	return _dial(ip,port)
func _dial(ip:String,port:int)->String:
	var p:=ENetMultiplayerPeer.new()
	if ip=="" or port<=0 or p.create_client(ip,port)!=OK: stop(); return tr("That address does not work.")
	peer=p; _signals(); return ""
func _pending_dns(dt:float)->void:
	since+=dt
	var status:=IP.get_resolve_item_status(lookup)
	if status==IP.RESOLVER_STATUS_WAITING and since<6: return
	var resolved:=IP.get_resolve_item_address(lookup) if status==IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(lookup); lookup=-1
	if resolved.is_empty(): stop(tr("That address does not work.")); return
	var e:=_dial(resolved,lookup_port)
	if not e.is_empty(): stop(e)
func _announce_added(o:WObj)->void:
	if not quiet: hot["o%d"%o.id]=true
func _announce_removed(o:WObj)->void:
	if not quiet: gone[o.id]=true
func _announce_edge(k:int)->void:
	if not quiet: hot["e%d"%k]=true
func _signals()->void: peer.peer_connected.connect(_on_peer); peer.peer_disconnected.connect(_off_peer)
func _attach(g:Game)->void:
	G=g; g.net=self
	g.g.obj_added.connect(_announce_added); g.g.obj_removed.connect(_announce_removed); g.g.edge_changed.connect(_announce_edge)
func _detach()->void:
	if not is_instance_valid(G) or G.g==null: return
	if G.g.obj_added.is_connected(_announce_added): G.g.obj_added.disconnect(_announce_added)
	if G.g.obj_removed.is_connected(_announce_removed): G.g.obj_removed.disconnect(_announce_removed)
	if G.g.edge_changed.is_connected(_announce_edge): G.g.edge_changed.disconnect(_announce_edge)
func _fail(why:String,which:int)->void:
	if which==epoch and state!="off": stop(why)
func stop(why:="")->void:
	funnel.stop(); web_room=false; access=""; waiting_auth.clear(); ping_at=0; sequence=0
	epoch+=1
	waiting_claims.clear()
	var was_joining:bool=state in ["connecting","loading"]
	if lookup>=0: IP.erase_resolve_item(lookup); lookup=-1
	_detach()
	if peer:
		if state=="on" and client() and G and G.player and peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED: # hand the character over and give it time to arrive
			_scan(); save_me(); var p:=peer; p.peer_disconnected.disconnect(_off_peer)
			for q in 12:
				if p.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: break
				p.poll(); OS.delay_msec(18)
		peer.close()
	peer=null; for m in mates.values(): _free(m)
	mates.clear(); if G and is_instance_valid(G): G.net=null
	G=null; slot=0; state="off"; pend.clear(); seen.clear(); hot.clear(); gone.clear(); left.clear(); ring.clear(); ri=0; zmap.clear(); zdead.clear(); ntgt.clear(); look_sig=0; np_sig=0; prog_sig=""; drv=-1
	if udp: udp.close(); udp=null
	if mapped: _release_mapping(mapped_port)
	mapped=false; wan=""; up_msg=""; last_ch=""; rooms.clear(); quiet=false; waiting_for_world=false
	since=0.0; active_port=PORT; room_key=""; lan_error=false; discover_to.clear(); host_addresses.clear()
	for k in clk: clk[k]=0.0
	if why!="":
		app.to_menu()
		if was_joining:
			app.menu.addr=last_endpoint; app.menu.join_error=why; app.menu.multi()
		else: app.toast(why)
func _exit_tree()->void:
	funnel.stop()
	if peer: peer.close()
	if mapped: _release_mapping(mapped_port)
	if up and up.is_started(): up.wait_to_finish()
func _on_peer(id:int)->void:
	# Rebuilding the county's million-node route graph can span many pings.
	if peer is ENetMultiplayerPeer:
		var remote:ENetPacketPeer=peer.get_peer(id)
		if remote: remote.set_timeout(32,90000,135000)
	if web_room and not client(): waiting_auth[id]=Time.get_ticks_msec()
	if client() and id==1:
		waiting_for_world=true; since=0.0
		send(1,["hello",PROTO,str(ProjectSettings.get_setting("application/config/version")),me,my_ch])
func keep_alive()->void:
	if peer and state=="loading" and peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED:
		peer.poll()
func _off_peer(id:int)->void:
	waiting_auth.erase(id)
	if client(): _fail.call_deferred(tr("The host closed the room.") if state=="on" else tr("Could not join the room."),epoch); return
	left.append(id) # their last packets are still queued behind this signal
var left:=[]
func _drop(m:Mate)->void:
	if m.car>=0: var c=_car(m.car); if c and c.drv==m.slot: c.drv=-1; c.v=0; G.cars.park(c)
	mates.erase(m.slot); all(["bye",m.slot]); _free(m); _msg(tr("%s left.")%m.name,"warn")
func _free(m:Mate)->void:
	if m.hum and is_instance_valid(m.hum): m.hum.queue_free()
	if m.tag and is_instance_valid(m.tag): m.tag.queue_free()
func _msg(t:String,k:="good")->void: if G and G.ui: G.ui.message(t,k)
# ---- packets: one flag byte (compressed: then the plain length), then a plain Variant array ----------------------------------------------
func send(to:int,m:Array,rel:=true)->void:
	if peer==null or peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: return
	if web_room and not rel and m[0] in ["p","zd","nn","car"]:
		var link:WebSocketPeer=peer.get_peer(to)
		if link and link.get_current_outbound_buffered_amount()>49152: return
	var b:=var_to_bytes(m); var o:=PackedByteArray([0]); if b.size()>1200: o.resize(5); o[0]=1; o.encode_u32(1,b.size()); o.append_array(b.compress(FileAccess.COMPRESSION_ZSTD))
	else: o.append_array(b)
	if web_room and client() and m[0]=="hello": o=access.to_utf8_buffer()+o
	peer.transfer_mode=MultiplayerPeer.TRANSFER_MODE_RELIABLE if rel or web_room else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	peer.set_target_peer(to)
	if peer.put_packet(o)!=OK and m[0]=="world": send(to,["no","世界数据包过大，请改用局域网连接。"])
## to everyone else: the host reaches every client, a client reaches the host, which relays where needed
func all(m:Array,rel:=true,but:=-1)->void:
	if client(): send(1,m,rel); return
	for q in mates.values(): if q.slot!=but: send(q.id,m,rel)
func _poll()->void:
	if peer.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED:
		_fail.call_deferred(tr("Could not join the room."),epoch); return
	peer.poll()
	while peer and peer.get_available_packet_count()>0:
		var from:=peer.get_packet_peer(); var b:=peer.get_packet()
		if web_room and not client() and not _mate_of(from):
			if b.size()<34 or b.size()>16384 or b.slice(0,32)!=access.to_utf8_buffer():
				peer.disconnect_peer(from); continue
			waiting_auth.erase(from); b=b.slice(32)
			if b[0]==1 and (b.size()<6 or b.decode_u32(1)>65536): peer.disconnect_peer(from); continue
		if not client() and b=="FC_STATUS_2".to_ascii_buffer():
			peer.set_target_peer(from)
			peer.transfer_mode=MultiplayerPeer.TRANSFER_MODE_RELIABLE
			peer.put_packet(("FC_READY|"+str(ProjectSettings.get_setting("application/config/version"))+"|"+str(count())).to_ascii_buffer())
			continue
		if b.size()<2: continue
		var r:=b.slice(1)
		if b[0]==1:
			if b.size()<6 or b.decode_u32(1)>176000000: continue
			r=b.slice(5).decompress(b.decode_u32(1),FileAccess.COMPRESSION_ZSTD)
		if r.size()<4: continue
		var m=bytes_to_var(r)
		if not m is Array or m.is_empty() or not m[0] is String: continue
		if m[0] in ["rtt?","rtt!"]:
			var mate:Mate=mates.get(0) if client() else _mate_of(from)
			if not mate or not mate.ready or m.size()!=2 or not m[1] is int: continue
			if m[0]=="rtt?": send(from,["rtt!",m[1]],false)
			else: _echo(mate,m[1])
			continue
		if client() and state!="on" and not m[0] in ["world","no"]: pend.append([from,m]); continue
		_take(from,m)
func _goodbyes()->void:
	for id in left: var m:=_mate_of(id); if m: _drop(m)
	left.clear()
func _mate_of(id:int)->Mate:
	for m in mates.values(): if m.id==id: return m
	return null
func _take(from:int,m:Array)->void:
	var w:Mate=null if client() else _mate_of(from)
	if not client() and w==null and m[0]!="hello": return
	if not client() and m[0] in ["world","no","who","bye","zd","zx","bite","t","nn","np","bub","bl","radio"]: return
	if client() and (from!=1 or m[0] in ["hello","ready","hit","me","noise","turn"]): return
	if m[0]=="world" and (state!="connecting" or m.size()<7 or not m[2] is Dictionary): return
	if m[0]=="hello" and (w!=null or m.size()!=5 or not m[4] is Dictionary): return
	quiet=true; _handle(from,m,w); quiet=false
## Rare case withdrawals are serialized on the host. A client never writes
## an entire crate back over somebody else's withdrawal.
func withdraw(o:WObj,item:Item,bag:bool,slot_:="",quantity:=-1)->void:
	if not client() or not o.has("field") or item not in o.cont.items: return
	claim_id+=1
	waiting_claims[claim_id]=[bag,slot_]
	send(1,["take_case",o.id,item.id,item.n,claim_id,quantity if quantity>0 else item.n])
func _take_case(m:Array,w:Mate)->void:
	if client() or not w or not w.ready or not m.size() in [5,6] or not m[1] is int: return
	var o:WObj=G.g.objs.get(m[1]); var result=null
	if o and o.has("field") and not o.st.locked and o.l==w.l and Vector2(w.x-o.x-.5,w.z-o.y-.5).length()<2.0 and G.g.reach(w.x,w.z,o.x+.5,o.y+.5,w.l):
		for item in o.cont.items:
			if item.id==m[2] and item.n==m[3]:
				var amount:int=m[5] if m.size()==6 and m[5] is int else item.n
				if amount<=0 or amount>item.n: break
				result=o.cont.take(item,amount).save()
				G.ui_dirty=true; _chk("o%d"%o.id)
				break
	send(w.id,["case_item",m[4],result])
func _receive_case(m:Array)->void:
	if not client() or m.size()!=3 or not waiting_claims.has(m[1]): return
	var req:Array=waiting_claims[m[1]]; waiting_claims.erase(m[1])
	if m[2]==null: _msg(tr("That item is no longer there."),"warn"); return
	var p:=G.player; var item:=Item.load_from(m[2])
	if not p.alive(): G.drop(item,int(p.x),int(p.z),p.l); return
	if req[1]!="": p.equip(item,req[1])
	elif req[0] and p.eq.get("back") and p.eq.back.box.fits(item): p.eq.back.box.add(item)
	else: p.inv.add(item)
	if item.id=="ignitionkey": G.trails.learn_car(item)
	G.ui_dirty=true; save_me()
func _handle(from:int,m:Array,w:Mate)->void:
	match m[0]:
		"take_case": _take_case(m,w)
		"case_item": _receive_case(m)
		"unseal":
			if client() or not w or not w.ready or m.size()!=3: return
			var obj:WObj=G.g.objs.get(int(m[1]))
			if not obj or not obj.has("field") or w.l!=obj.l: return
			if Vector2(w.x-obj.x-.5,w.z-obj.y-.5).length()>2.0 or not G.g.reach(w.x,w.z,obj.x+.5,obj.y+.5,obj.l): return
			quiet=false
			G.trails.unseal(obj,bool(m[2]))
			send(from,["opened",obj.id])
			quiet=true
		"opened":
			if not client() or m.size()<2: return
			var obj:WObj=G.g.objs.get(int(m[1]))
			if obj and obj.has("field"): G.trails.receive(obj)
		"hello": _hello(from,m)
		"no": _fail.call_deferred(str(m[1]),epoch)
		"world": state="loading"; since=0.0; slot=int(m[1]); me=str(m[6]); my_ch.name=me; app.join_world.call_deferred(m,epoch)
		"ready":
			_timeout(from,30000)
			w.ready=true; _msg(tr("%s joined.")%w.name); all(["who",_who(w)],true,w.slot); send(w.id,["look",0,_look()]); for q in mates.values(): if q!=w: send(w.id,["look",q.slot,q.look])
		"who": _add(m[1])
		"bye": var q=mates.get(int(m[1])); if q: mates.erase(q.slot); _free(q); _msg(tr("%s left.")%q.name,"warn")
		"look":
			var q=mates.get(int(m[1]) if client() else w.slot)
			if q: q.look=m[2]; _dress(q); if not client(): all(["look",q.slot,q.look],true,q.slot)
		"p":
			var q=mates.get(int(m[1]) if client() else w.slot)
			if q and m.size()>=15:
				if m.size()>=19:
					if int(m[18])<=q.pose_seq: return
					q.pose_seq=int(m[18])
				_pose(q,m)
				if not client(): m[1]=q.slot; all(m,false,q.slot)
		"zd": _zeds_in(m[1])
		"zx": var a=zmap.get(int(m[1])); if a: G.zeds.L.erase(a); zmap.erase(int(m[1])); zdead[int(m[1])]=G.real
		"hit":
			for a in G.zeds.L: if a.id==int(m[1]): G.zeds.hit(a,clampf(m[2],0,2000),m[3],m[4],clampf(m[5],0,6),w); break
		"noise": G.noise(m[1],m[2],int(m[3]),clampf(m[4],0,150))
		"turn": var a=G.zeds.spawn(m[1],m[2],int(m[3])); a.st=Zeds.DOWN; a.t=3.0; a.clip="death"
		"bite": var a:=Zeds.Z.new(); a.x=m[1]; a.z=m[2]; quiet=false; G.player.bitten(a)
		"w":
			if m.size()<3 or not m[1] is String or m[1].is_empty(): return
			if not client() and m[1].begins_with("o"):
				var existing:WObj=G.g.objs.get(int(m[1].substr(1)))
				if existing and existing.has("field"): return
			if not client(): all(m,true,w.slot) # relay first: applying takes the record apart
			_apply(m[1],m[2])
		"t":
			htime=m[1]; G.sim.load_from(m[2]); G.sim.alarms=m[3];
			if m.size()>4 and G.marks!=m[4]: G.marks=m[4]; G.trails.version+=1
			prog_sig=str(m[2].restored)+str(m[2].progress); G.sim._nets(0)
		"prog": G.sim.restored=m[1]; G.sim.progress=m[2]; clk.t=0
		"nn": for e in m[1]: ntgt[e[0]]=e
		"np": _npcs_in(m[1])
		"bub": for n in G.npcs.L: if n.id==int(m[1]): G.bubble(n,str(m[2]))
		"s": G.sfx.at(m[1],m[2],m[3],int(m[4]),m[5]); if not client(): _snd_out(m,w.slot)
		"bl": G.view_fx.blood(Vector3(m[1],m[2],m[3]),m[4],m[5],m[6])
		"c": var c=_car(int(m[1])); if c: _car_in(c,m,w)
		"park":
			var c=_car(int(m[1]))
			if c: c.x=m[2]; c.z=m[3]; c.yaw=m[4]; c.v=0; c.drv=-1; c.eng=m[5]; c.lamp=m[6]; G.cars.park(c); c.vis.position=Vector3(c.x,0,c.z); c.vis.rotation.y=c.yaw; if not client(): all(m,true,w.slot)
		"fell": var t=G.view.gen_trees[int(m[1])]; _fell(t); if not client(): all(m,true,w.slot)
		"radio": G.radio(str(m[1]),str(m[2]))
		"chat": var t:=str(m[2]).left(200); _msg("%s: %s"%[str(m[1]) if client() else w.name,t],"radio"); last_ch=t; if not client(): all(["chat",w.name,t],true,w.slot)
		"me":
			if m[1] is Dictionary: G.guests[w.save_key]=m[1]
			else: G.guests.erase(w.save_key) # they died
func _hello(from:int,m:Array)->void:
	if int(m[1])!=PROTO or str(m[2])!=str(ProjectSettings.get_setting("application/config/version")): send(from,["no",tr("The host runs version %s. Both sides need the same version.")%ProjectSettings.get_setting("application/config/version")]); return
	if mates.size()>=MAX_MATES: send(from,["no",tr("The room is full.")]); return
	var n:=str(m[3]).strip_edges().left(24); if n=="": n="Guest"
	var key:=n
	var quick:=str(m[4].get("quick_id",""))
	if quick.length()==24 and quick.is_valid_hex_number(false):
		key="quick/"+quick
		if mates.values().any(func(q): return q.save_key==key): send(from,["no",tr("This survivor is already connected.")]); return
		var stem:=n.left(20); var index:=2
		while n==me or mates.values().any(func(q): return q.name==n):
			n=stem+" "+str(index); index+=1
	elif n==me or mates.values().any(func(q): return q.name==n or q.save_key==key):
		send(from,["no",tr("Someone in the room already uses that name. Pick another.")]); return
	var s:=1; while mates.has(s): s+=1
	_msg(tr("%s is joining...")%n); var q:=_add([s,n,from]); q.save_key=key; q.ready=false; quiet=false; _scan_all(); quiet=true; var d:=G.pack(); d.erase("guests"); d.in_car=0; d.zeds.z=[]; d.player.known=d.player.known.duplicate(true); d.player.known.erase("notes"); d.player.known.erase("rest_site")
	var host_pos:=Vector2(G.player.x,G.player.z)
	var floor_id:=G.player.l
	var f:=G.safe_spot(host_pos,floor_id,4,true)
	if not f.is_finite(): f=G.arrival(host_pos,host_pos); floor_id=0
	q.x=f.x; q.z=f.y; q.l=floor_id
	send(from,["world",s,d,G.guests.get(key),[_who(null)]+mates.values().filter(func(e): return e!=q).map(_who),[f.x,f.y,floor_id],n])
func _who(m)->Array: return [0,me,1] if m==null else [m.slot,m.name,m.id]
func _add(e:Array)->Mate:
	if mates.has(int(e[0])): return mates[int(e[0])]
	var m:=Mate.new(); m.net=self; m.slot=int(e[0]); m.name=str(e[1]); m.id=int(e[2]); m.ready=true; m.hum=Humanoid.new(); G.stage.vp.add_child(m.hum); mates[m.slot]=m
	m.lamp=OmniLight3D.new(); m.lamp.omni_range=7; m.lamp.light_energy=2.4; m.lamp.light_color=Color(1,.9,.72); m.lamp.light_specular=0; m.lamp.position=Vector3(0,1.6,.8); m.lamp.visible=false; m.hum.add_child(m.lamp); m.hum.visible=false; return m
## client side, once the world has been rebuilt
func joined(g:Game,who:Array)->void:
	_attach(g)
	var base:=slot*10000000
	g.g.next_obj=base+1
	for id in g.g.objs:
		if int(id)>base and int(id)<base+10000000: g.g.next_obj=maxi(g.g.next_obj,int(id)+1)
	for e in who: _add(e)
	htime=g.time; _baseline(); state="on"
	_timeout(1,30000)
	send(1,["ready"]); var q:=pend.duplicate(); pend.clear()
	for e in q: _take(e[0],e[1])
	send(1,["look",slot,_look()]); look_sig=hash(_look()); g.paused=false; g.speed=1; _msg(tr("You joined %s's room. Enter to chat.")%mates[0].name)
# ---- every frame ---------------------------------------------------------------------------------------------------------
func _process(dt:float)->void:
	if lookup>=0: _pending_dns(dt); return
	if rooms.size()>0 or udp: _lan(dt)
	if peer==null: return
	if web_room and not client():
		for id in waiting_auth.keys():
			if Time.get_ticks_msec()-waiting_auth[id]>10000: waiting_auth.erase(id); peer.disconnect_peer(id)
		if not funnel.active(): stop("Funnel 已停止。请检查 Tailscale 的公网权限。"); return
	_poll(); _goodbyes()
	if peer==null: return
	if state=="connecting" or state=="loading":
		since+=dt
		if since>105: stop(tr("World transfer timed out. Try joining again."))
		elif state=="connecting" and not waiting_for_world and since>9: stop(tr("No answer. Check the address, that the room is open, and the host's firewall."))
		return
	if G==null or G.player==null: return
	snd_left=minf(25.0,snd_left+dt*25.0)
	for k in clk: clk[k]-=dt
	var now:=Time.get_ticks_msec()
	if now>=ping_at:
		ping_at=now+1000
		for person:Mate in mates.values():
			if not person.ready or (client() and person.slot!=0): continue
			person.rtt_samples.append(now)
			if person.rtt_samples.size()>6: person.rtt_samples.pop_front()
			send(1 if client() else person.id,["rtt?",now],false)
	if clk.p<=0:
		var moving:=G.player.moving>.05 or G.player.car!=null or G.player.jump_time>0. or G.player.swing_t>=0 or G.player.shove>0.
		var interval:=CLIPS_DT if moving else .066
		clk.p=clampf(clk.p+interval,.001,interval); _pose_out(); _car_out()
	if clk.w<=0: clk.w=.2; _scan()
	if clk.s<=0: clk.s=8.0; save_me()
	if client():
		var ps:=str(G.sim.restored)+str(G.sim.progress)
		if prog_sig!="" and ps!=prog_sig: prog_sig=ps; send(1,["prog",G.sim.restored,G.sim.progress])
	else:
		if clk.z<=0: clk.z=.1; _zeds_out()
		if clk.n<=0: clk.n=.12; _npcs_out()
		if clk.t<=0: clk.t=1.0; var s:Dictionary=G.sim.save(); s.erase("log"); all(["t",G.time,s,G.sim.alarms.map(func(a): return {"x":a.x,"z":a.z,"l":a.l,"t":a.t,"r":a.r,"snd":a.snd}),G.marks]); htime=G.time
	for m in mates.values(): _mate_tick(m,dt)
func points()->Array: # everyone the world has to exist around
	var o:=[Vector2(G.player.x,G.player.z)]
	for m in mates.values(): if m.ready: o.append(Vector2(m.x,m.z))
	return o
func all_asleep()->bool: return (G.sleeping or G.player.dead) and mates.values().all(func(m): return m.sleeping or m.dead)
func save_me()->void: if client() and state=="on" and G and G.player and not G.player.dead: send(1,["me",G.player.save()])
# ---- people --------------------------------------------------------------------------------------------------------------
static func sheet(p)->Dictionary: return {"name":p.pname,"fem":p.hum.female,"head":p.hum.head,"skin":p.hum.skin,"hair":p.hum.hair,"occ":p.occ,"traits":p.traits}
func _look()->Array:
	var p:=G.player; var e:={}
	for s in ["top","legs","feet","back","primary","head","light"]: if p.eq.get(s): var i:Item=p.eq[s]; e[s]=[i.id,i.tint]
	return [p.hum.female,p.hum.head,p.hum.skin,p.hum.hair,e]
func _dress(m:Mate)->void:
	var q:=m.look; if q.size()<5: return
	m.hum.female=q[0]; m.hum.head=q[1]; m.hum.skin=q[2]; m.hum.hair=q[3]; var e:={}
	for s in q[4]: if DB.items.has(q[4][s][0]): e[s]=Item.make(q[4][s][0]); e[s].tint=q[4][s][1]
	m.hum.dress(e)
func _pose_out()->void:
	if mates.is_empty(): return
	var p:=G.player; var h:=p.hum; var li:Item=p.eq.get("light"); var c:int=p.car.id if p.car else -1
	sequence+=1
	all(["p",slot,snappedf(p.x,.001),snappedf(p.z,.001),p.l,snappedf(p.yaw,.01),h.clip,snappedf(h.rate,.01),h.done,h.over,h.over_full,h.over_loop,snappedf(h.over_rate,.01),(1 if p.crouch else 0)|(2 if G.sleeping else 0)|(4 if p.dead else 0)|(8 if li and li.on and li.charge>0 else 0)|(16 if p.rider else 0),c,roundi(h.draw_strength*100.),h.nocked,snappedf(p.lift,.01),sequence],false)
	var s:=hash(_look()); if s!=look_sig: look_sig=s; all(["look",slot,_look()])
func _pose(q:Mate,m:Array)->void:
	var far:=Vector2(q.x-m[2],q.z-m[3]).length()>6 or q.l!=int(m[4]); q.tx=m[2]; q.tz=m[3]; q.l=int(m[4]); q.tyaw=m[5]; q.clip=m[6]; q.rate=m[7]; var f:=int(m[13]); q.crouch=f&1!=0; q.sleeping=f&2!=0; q.dead=f&4!=0; q.torch=f&8!=0; q.rider=f&16!=0; q.car=int(m[14])
	if far: q.x=q.tx; q.z=q.tz
	q.lift=clampf(float(m[17]),0.,.75) if m.size()>=18 and m[17] is float else 0.
	if m.size()>=17: q.hum.draw_strength=clampf(float(m[15])*.01,0.,1.); q.hum.nocked=bool(m[16])
	if int(m[8])!=q.acts:
		if q.acts>=0 and m[9]!="" and Lib.humans.clips.has(m[9]): q.hum.act(m[9],m[12],m[10],m[11]); if m[9]=="pistol_shoot": G.view_fx.muzzle(q)
		q.acts=int(m[8])
	elif m[9]=="" and q.hum.over_loop: q.hum.stop_act()
func _mate_tick(m:Mate,dt:float)->void:
	var k:=1.0-exp(-dt*22.0); m.x=lerpf(m.x,m.tx,k) if m.tx!=0.0 else m.x; m.z=lerpf(m.z,m.tz,k) if m.tz!=0.0 else m.z; m.yaw=lerp_angle(m.yaw,m.tyaw,k); m.y=G.g.ground_y(m.x,m.z,m.l); var h:=m.hum
	if m.dead and h.clip!="death": h.play("death")
	elif not m.dead and Lib.humans.clips.has(m.clip): h.play("sit" if m.sleeping else m.clip,m.rate)
	var p:=G.player; var up:bool=m.l>p.l and G.g.bld[Grid.ci(clampi(int(m.x),0,Grid.W-1),clampi(int(m.z),0,Grid.W-1))]==G.in_bld
	h.position=Vector3(m.x,m.y+m.lift,m.z); h.rotation.y=m.yaw; var visible_here:bool=not up and m.l==p.l and G.g.los(p.x,p.z,m.x,m.z,p.l)
	m.lamp.visible=m.torch and visible_here; h.tick(dt); h.visible=m.ready and m.car<0 and visible_here and m.tx!=0.0
	if m.tag==null: m.tag=Kit.label("",13,Color("9fe0a8")); G.ui._ol(m.tag); m.tag.mouse_filter=Control.MOUSE_FILTER_IGNORE; G.ui.hud.add_child(m.tag)
	m.tag.text=m.name+(tr(" (asleep)") if m.sleeping else (tr(" (dead)") if m.dead else "")); var s:=G.stage.to_screen(Vector3(m.x,m.y+2.15,m.z)); var sz:Vector2=G.ui.size; var out:=not Rect2(Vector2.ZERO,sz).has_point(s)
	if out: m.tag.text+="  %d m"%int(Vector2(m.x-p.x,m.z-p.z).length())
	m.tag.position=(s-Vector2(m.tag.size.x*.5,18)).clamp(Vector2(60,100),sz-m.tag.size-Vector2(170,90)); m.tag.visible=m.ready and m.tx!=0.0 and (visible_here or out) and not (out and G.ui.wins.size()>0)
# ---- the dead: 16 bytes each, ten times a second --------------------------------------------------------------------------
func _zeds_out()->void:
	for m in mates.values():
		if not m.ready: continue
		var b:=PackedByteArray(); b.resize(16*70); var n:=0
		for a in G.zeds.L:
			if absf(a.x-m.x)>58 or absf(a.z-m.z)>58: continue
			var o:=n*16; b.encode_u32(o,a.id); b.encode_u16(o+4,roundi(a.x*40)); b.encode_u16(o+6,roundi(a.z*40)); b[o+8]=int(fposmod(a.yaw,TAU)/TAU*255); b[o+9]=ZC.find(a.clip) if a.clip in ZC else 0; b[o+10]=a.kind; b[o+11]=a.l*16+a.st; b.encode_u16(o+12,a.sd); b[o+14]=int(clampf(a.blood,0,1)*255); b[o+15]=clampi(int(a.hp),1,255); n+=1
			if n==70: send(m.id,["zd",b],false); n=0
		if n>0: send(m.id,["zd",b.slice(0,n*16)],false)
const ZC:=["z_idle","z_walk","z_scratch","knockback","getup","hit_chest","sprint","death","idle"]
func _zeds_in(b:PackedByteArray)->void:
	for q in b.size()/16:
		var o:=q*16; var id:=b.decode_u32(o); if G.real-float(zdead.get(id,-9.0))<2.5: continue
		var x:=b.decode_u16(o+4)/40.0; var z:=b.decode_u16(o+6)/40.0; var a=zmap.get(id)
		if a==null: a=Zeds.Z.new(); a.id=id; a.x=x; a.z=z; a.yaw=b[o+8]/255.0*TAU; a.kind=b[o+10]; a.sd=b.decode_u16(o+12); a.aware=1.0; zmap[id]=a; G.zeds.L.append(a)
		a.tx=x; a.tz=z; a.vx=b[o+8]/255.0*TAU; a.l=b[o+11]>>4; a.st=b[o+11]&15; a.blood=b[o+14]/255.0; a.hp=b[o+15]; a.t=G.real; G.zeds.set_clip(a,ZC[mini(b[o+9],ZC.size()-1)])
func ztick(dt:float)->void:
	var k:=1.0-exp(-dt*11.0); var Z:=G.zeds; Z.pursuers=0
	for i in range(Z.L.size()-1,-1,-1):
		var a:=Z.L[i]
		if G.real-a.t>1.3: Z.L.remove_at(i); zmap.erase(a.id); continue
		a.x=lerpf(a.x,a.tx,k); a.z=lerpf(a.z,a.tz,k); a.yaw=lerp_angle(a.yaw,a.vx,k); a.ct+=dt*(1.0 if a.clip!="z_walk" else (1.55 if a.st==Zeds.PURSUE else 1.0)); a.bl=minf(1.0,a.bl+dt*5.0)
		if a.st==Zeds.PURSUE: Z.pursuers+=1
func zhit(a,dmg:float,dx:float,dz:float,kb:float,credit:bool)->bool:
	send(1,["hit",a.id,dmg,dx,dz,kb]); a.hp-=dmg/G.outbreak.toughness*(1.7 if a.st==Zeds.DOWN else 1.0)
	if a.hp>0: return false
	G.zeds.L.erase(a); zmap.erase(a.id); zdead[a.id]=G.real; if credit: G.zeds.kills+=1
	return true
# ---- survivors --------------------------------------------------------------------------------------------------------------
func _npcs_out()->void:
	if mates.is_empty(): return
	for m in mates.values():
		if not m.ready: continue
		var batch:=[]
		for n in G.npcs.L:
			if absf(n.x-m.x)>82. or absf(n.z-m.z)>82.: continue
			batch.append([n.id,snappedf(n.x,.01),snappedf(n.z,.01),n.l,snappedf(n.yaw,.01),n.hum.clip,n.hum.over,n.hum.over_full])
			if batch.size()==9: send(m.id,["nn",batch],false); batch=[]
		if not batch.is_empty(): send(m.id,["nn",batch],false)
	if clk.np<=0: clk.np=3.0; var s:=hash(G.npcs.L.map(func(n): return [n.id,int(n.hp*.2),n.member,n.job,int(n.trust*.1),n.eq.keys()])); if s!=np_sig or clk.full<=0: np_sig=s; clk.full=30.0; all(["np",G.npcs.save()])
func _npcs_in(a:Array)->void:
	var keep:={}
	for q in a:
		keep[q[25]]=true; var n=null; for e in G.npcs.L: if e.id==q[25]: n=e
		if n==null: G.npcs.add_saved(q)
		else: n.hp=q[5]; n.trust=q[14]; n.member=q[15]; n.job=q[16]
	for n in G.npcs.L.duplicate(): if not keep.has(n.id): G.npcs.L.erase(n); n.hum.queue_free(); ntgt.erase(n.id)
func ntick(dt:float)->void:
	var k:=1.0-exp(-dt*9.0)
	for n in G.npcs.L:
		var e=ntgt.get(n.id)
		if e==null or absf(e[1]-G.player.x)>86. or absf(e[2]-G.player.z)>86.: n.hum.visible=false; continue
		if Vector2(n.x-e[1],n.z-e[2]).length()>8: n.x=e[1]; n.z=e[2]
		n.x=lerpf(n.x,e[1],k); n.z=lerpf(n.z,e[2],k); n.l=int(e[3]); n.yaw=lerp_angle(n.yaw,e[4],k); if Lib.humans.clips.has(e[5]): n.hum.play(e[5],1.2)
		if e[6]!=n.hum.get_meta("ov",""): n.hum.set_meta("ov",e[6]); if e[6]!="" and Lib.humans.clips.has(e[6]): n.hum.act(e[6],1.0,e[7])
		n.y=G.g.ground_y(n.x,n.z,n.l); n.hum.position=Vector3(n.x,n.y,n.z); n.hum.rotation.y=n.yaw; var vis:=G.can_see(n.x,n.z,n.l,G.see_far); n.fade=clampf(n.fade+(-dt*4 if vis else dt*3),0,1); n.hum.fade=n.fade; n.hum.tick(dt); n.hum.visible=n.fade<.98
# ---- cars: whoever drives is the authority -----------------------------------------------------------------------------------
func _car(id:int): for c in G.cars.L: if c.id==id: return c
func _car_msg(c)->Array: return ["c",c.id,snappedf(c.x,.001),snappedf(c.z,.001),snappedf(c.yaw,.001),snappedf(c.v,.01),snappedf(c.steer,.01),c.eng,c.lamp,slot]
func _car_out()->void:
	var p:=G.player; var c=p.car if p.car and not p.rider else null
	if c:
		c.drv=slot; drv=c.id; all(_car_msg(c),false)
		if c.tow: c.tow.drv=slot; all(_car_msg(c.tow),false)
	elif drv>=0: var q=_car(drv); drv=-1; if q: _parked(q); if q.tow: _parked(q.tow)
func _parked(c)->void: c.drv=-1; all(["park",c.id,c.x,c.z,c.yaw,c.eng,c.lamp])
func _car_in(c,m:Array,w:Mate)->void:
	if G.player.car==c and not G.player.rider: # two people reached for the wheel: the lower slot keeps it
		if slot<int(m[9]): return
		G.player.rider=true
	if c.occ.size()>0: G.cars.unpark(c)
	c.drv=int(m[9]); c.nx=m[2]; c.nz=m[3]; c.nyaw=m[4]; c.v=m[5]; c.steer=m[6]; c.eng=m[7]; c.lamp=m[8]; if not client(): all(m,false,w.slot)
func car_tick(c,dt:float)->void:
	var k:=1.0-exp(-dt*14.0); if Vector2(c.x-c.nx,c.z-c.nz).length()>9: c.x=c.nx; c.z=c.nz
	c.x=lerpf(c.x,c.nx,k); c.z=lerpf(c.z,c.nz,k); c.yaw=lerp_angle(c.yaw,c.nyaw,k); c.roll+=c.v*dt/.33; c.vis.position=Vector3(c.x,0,c.z); c.vis.rotation.y=c.yaw; c.vis.roll(c.roll,c.steer); c.vis.lights(c.lamp,false); c.vis.visible=true
# ---- shared world --------------------------------------------------------------------------------------------------------------
static func _r(v): # coarse copy, so slow drift does not count as a change
	if v is float: return snappedf(v,.5 if absf(v)>3.0 else .05)
	if v is Dictionary: return _rd(v)
	if v is Array: return v.map(_r)
	return v
static func _rd(v:Dictionary)->Array:
	var o:=[]; var k:Array=v.keys(); k.sort()
	for q in k: o.append([q,_r(v[q])])
	return o
static func _box(b)->Array: return b.items.map(func(i): return [i.id,i.n,snappedf(i.cond,.05),snappedf(i.water,.05),i.uses,i.ammo,snappedf(i.gas,.1),i.on,_box(i.box) if i.box else 0])
func _sig(key:String)->int:
	var g:=G.g; var id:=key.substr(1)
	match key[0]:
		"o": var o=g.objs.get(int(id)); return hash([o.def,o.x,o.y,o.l,o.r,_r(o.st),_box(o.cont) if o.cont else null]) if o else 0
		"e": var k:=int(id); var r=g.edges.get(k); return hash([g.kind(k),[r.open,r.lock,r.plank,r.curtain,r.broken,int(r.hp*.1),r.get("lit",false)] if r else null])
		"g": var q=G.ground.get(int(id)); return hash(_box(q)) if q else 0
		"b": var c=_body(id); return hash([c.open,_box(c.box)]) if c else 0
		"t": var c=_car(int(id)); return hash([c.locked,c.key,c.hot,c.alarm,snappedf(c.fuel,.5),snappedf(c.batt,.1),_r(c.parts),snappedf(c.body,.1),_box(c.trunk) if c.trunk else null]) if c else 0
	return 0
func _val(key:String):
	var g:=G.g; var id:=key.substr(1)
	match key[0]:
		"o": var o=g.objs.get(int(id)); return [o.def,o.x,o.y,o.l,o.r,o.v,o.centre,o.st,o.cont.save() if o.cont else null] if o else null
		"e": var k:=int(id); return [g.kind(k),g.edges.get(k)]
		"g": var q=G.ground.get(int(id)); return q.save() if q else null
		"b":
			var c=_body(id); if c==null: return null
			var q:Dictionary=c.duplicate(); q.box=c.box.save(); return q
		"t": var c=_car(int(id)); return [c.locked,c.key,c.hot,c.alarm,c.fuel,c.batt,c.parts,c.body,c.trunk.save() if c.trunk else null] if c else null
func _body(id:String): for c in G.zeds.corpses: if str(c.get("id",""))==id: return c
func _baseline()->void:
	seen.clear(); hot.clear(); gone.clear(); var g:=G.g; b_fl=g.fl.duplicate(); b_ro=g.roofed.duplicate(); b_bl=PackedInt32Array(Array(g.bld))
	for i in g.objs: seen["o%d"%i]=_sig("o%d"%i)
	for k in g.edges: seen["e%d"%k]=_sig("e%d"%k)
	for c in G.ground: seen["g%d"%c]=_sig("g%d"%c)
	for c in G.cars.L: seen["t%d"%c.id]=_sig("t%d"%c.id)
	for c in G.zeds.corpses: if not c.has("id"): c.id="%d_%d"%[slot,randi()]
	for c in G.zeds.corpses: seen["b"+c.id]=_sig("b"+c.id)
func _chk(key:String)->void:
	if client() and key.begins_with("o"):
		var owner_:WObj=G.g.objs.get(int(key.substr(1)))
		if owner_ and owner_.has("field"): return
	var s:=_sig(key); if seen.get(key,0)==s: return
	seen[key]=s; all(["w",key,_val(key)])
func poke()->void: clk.w=0.0
## Looks at everything within reach of this player, plus (host only) a slice of the rest of the county each time.
func _scan()->void:
	if mates.is_empty(): return
	for id in gone: if not G.g.objs.has(id): seen["o%d"%id]=0; all(["w","o%d"%id,null])
	gone.clear(); var h:=hot; hot={}
	for k in h: _chk(k)
	var g:=G.g; var px:=int(G.player.x); var pz:=int(G.player.z); var l:=G.player.l; var once:={}
	for y in range(maxi(1,pz-6),mini(Grid.H-1,pz+7)): for x in range(maxi(1,px-6),mini(Grid.W-1,px+7)):
		for q in [l,l+1] if l<Grid.LV-1 else [l]:
			var i:=Grid.ci(x,y,q)
			if g.fl[i]!=b_fl[i] or g.roofed[i]!=b_ro[i] or int(g.bld[i%Grid.N])!=b_bl[i%Grid.N]: _cell_seen(i); all(["w","f%d"%i,[g.fl[i],g.ft[i],g.roofed[i],int(g.bld[i%Grid.N])]])
		var c:=Grid.ci(x,y,l)
		for o in g.at.get(c,[]): if not once.has(o.id): once[o.id]=true; _chk("o%d"%o.id)
		if absi(x-px)<3 and absi(y-pz)<3: for w in 2: if g.edges.has(c*2+w): _chk("e%d"%(c*2+w))
	for c in G.ground: var v:=Grid.cell_of(c); if absi(v.x-px)<9 and absi(v.y-pz)<9: _chk("g%d"%c)
	for k in seen.keys() if clk.full<=0 or Engine.get_process_frames()%3==0 else []: if k[0]=="g" and seen[k]!=0 and not G.ground.has(int(k.substr(1))): seen[k]=0; all(["w",k,null])
	for c in G.zeds.corpses:
		if not c.has("id"): c.id="%d_%d"%[slot,randi()]
		if not client() or not seen.has("b"+c.id) or Vector2(c.x-G.player.x,c.z-G.player.z).length()<4: _chk("b"+c.id)
	for c in G.cars.L: if not client() or Vector2(c.x-G.player.x,c.z-G.player.z).length()<6: _chk("t%d"%c.id)
	if client(): return
	if ri>=ring.size(): ring=g.objs.keys().map(func(q): return "o%d"%q); ring.append_array(g.edges.keys().map(func(q): return "e%d"%q)); ring.append_array(G.ground.keys().map(func(q): return "g%d"%q)); ri=0
	for q in mini(140,ring.size()-ri): _chk(ring[ri]); ri+=1
func _scan_all()->void: # before a snapshot is taken, bring everyone else up to date
	if mates.size()<2: _baseline(); return
	for i in G.g.objs: _chk("o%d"%i)
	for k in G.g.edges: _chk("e%d"%k)
func _cell_seen(i:int)->void: b_fl[i]=G.g.fl[i]; b_ro[i]=G.g.roofed[i]; b_bl[i%Grid.N]=int(G.g.bld[i%Grid.N])
static func _fill(b:ItemBox,s:Dictionary)->void:
	var n:=ItemBox.load_from(s)
	# Queued transfers keep their item references when a different stack changes.
	var old:=b.items.duplicate()
	for idx in n.items.size():
		var incoming:Item=n.items[idx]
		for match_item in old:
			if match_item.id==incoming.id and match_item.save()==incoming.save():
				n.items[idx]=match_item; old.erase(match_item); break
	b.items=n.items; b.cold=n.cold
func _apply(key:String,v)->void:
	var g:=G.g; var id:=key.substr(1)
	match key[0]:
		"o":
			var o=g.objs.get(int(id))
			if v==null:
				if o: g.remove_obj(o)
			else:
				var fresh:bool=o==null
				if fresh or o.def!=v[0] or o.x!=v[1] or o.y!=v[2] or o.l!=v[3] or o.r!=v[4]:
					if o: g.remove_obj(o)
					else: o=WObj.new(); o.id=int(id)
					o.def=v[0]; o.x=v[1]; o.y=v[2]; o.l=v[3]; o.r=v[4]; o.v=v[5]; o.centre=v[6]; o.st=v[7].duplicate(true); g.put(o); G.sim.track(o); fresh=true
				var was:=hash(_r(o.st)); var lit:bool=o.st.get("on",false); o.st.clear(); o.st.merge(v[7])
				if v[8]!=null:
					if o.cont==null: o.cont=ItemBox.load_from(v[8]); o.cont.holder=o
					else: _fill(o.cont,v[8])
				if not fresh and o.has("field") and hash(_r(o.st))!=was: G.trails.version+=1
				if not fresh and o.has("farm") and hash(_r(o.st))!=was: G.view.refresh_obj(o)
				if o.has("light") and not o.has("street") and (fresh or lit!=bool(o.st.get("on",false))): G.windows_lit(o)
				if o.has("board") and G.home==null: G.home=o
		"e":
			var k:=int(id)
			if g.kind(k)==int(v[0]) and g.edges.has(k) and v[1]!=null: g.edges[k].clear(); g.edges[k].merge(v[1]); g.refresh_edge(k)
			else: g.set_edge(k,int(v[0]),v[1]); G.rooms_changed(0,0,0)
		"f":
			var i:=int(id); g.fl[i]=v[0]; g.ft[i]=v[1]; g.roofed[i]=v[2]; if int(v[3])>=g.blds.size(): G.custom_bld()
			g.bld[i%Grid.N]=v[3]; g.touch(i); g.nav_dirty.append(i); G.rooms_changed(0,0,0); _cell_seen(i)
		"g":
			var c:=int(id)
			if v==null:
				if G.ground.has(c): G.ground[c].items.clear(); G.ground_changed(c)
			else:
				if G.ground.has(c): _fill(G.ground[c],v)
				else: G.ground[c]=ItemBox.load_from(v)
				G.ground_changed(c)
		"b":
			var c=_body(id)
			if v==null:
				if c: G.zeds.corpses.erase(c)
			elif c: c.open=v.open; _fill(c.box,v.box)
			else: v.box=ItemBox.load_from(v.box); G.zeds.corpses.append(v)
		"t":
			var c=_car(int(id))
			if c:
				c.locked=v[0]; c.key=v[1]; c.hot=v[2]; c.alarm=v[3]; if not (G.player.car==c and not G.player.rider): c.fuel=v[4]; c.batt=v[5]; c.parts=v[6]; c.body=v[7]
				if v[8]!=null:
					if c.trunk==null: c.trunk=ItemBox.load_from(v[8])
					else: _fill(c.trunk,v[8])
	seen[key]=_sig(key); hot.erase(key); G.ui_dirty=true
func _fell(t:Array)->void:
	t[5]=0.0; var x:=int(t[1]); var y:=int(t[2]); G.g.solid[Grid.ci(x,y)]=0; G.g.nav_dirty.append(Grid.ci(x,y)); var k:=Grid.ck(x>>4,y>>4); if G.view.chunks.has(k): G.view._unload(k)
# ---- sounds, blood, chat -------------------------------------------------------------------------------------------------------
func snd(n:String,x:float,z:float,l:int,db:float)->void:
	if quiet or mates.is_empty() or snd_left<1.0: return
	snd_left-=1.0; _snd_out(["s",n,snappedf(x,.1),snappedf(z,.1),l,db],-1)
func _snd_out(m:Array,but:int)->void:
	if client(): send(1,m,false); return
	for q in mates.values(): if q.slot!=but and Vector2(q.x-m[2],q.z-m[3]).length()<70: send(q.id,m,false)
func blood(p:Vector3,dx:float,dz:float,d:float)->void: if not quiet and not client(): all(["bl",p.x,p.y,p.z,dx,dz,d],false)
func chat(t:String)->void:
	t=t.strip_edges().left(200); if t=="": return
	_msg("%s: %s"%[me,t],"radio"); all(["chat",me,t])
# ---- finding rooms --------------------------------------------------------------------------------------------------------------
func _lan_host()->void:
	udp=PacketPeerUDP.new()
	if test_local:
		udp.bind(0,"127.0.0.1"); discover_to=["127.0.0.1"]; return
	udp.set_broadcast_enabled(true)
	discover_to=["255.255.255.255"]
	for entry in host_addresses:
		# IPv4 broadcast is only for local LANs. Virtual networks use direct invitations.
		if entry[2]<2:
			var target:String=entry[0].get_basename()+".255"
			if not target in discover_to: discover_to.append(target)
func look_for_rooms()->void:
	if udp or state!="off": return
	rooms.clear(); lan_error=false; udp=PacketPeerUDP.new()
	if udp.bind(LAN,"127.0.0.1" if test_local else "0.0.0.0")!=OK:
		udp=null; lan_error=true
func stop_looking()->void:
	if state!="off": return
	if udp: udp.close(); udp=null
	rooms.clear()
func _lan(dt:float)->void:
	if udp==null: return
	if state=="on" and not client():
		if clk.lan<=0:
			clk.lan=1.0
			var b:=var_to_bytes(["fallow",PROTO,me,active_port,count(),str(ProjectSettings.get_setting("application/config/version")),room_key])
			for address in discover_to:
				if udp.set_dest_address(address,LAN)==OK: udp.put_packet(b)
		return
	for _i in mini(40,udp.get_available_packet_count()):
		var b:=udp.get_packet(); var ip:=udp.get_packet_ip()
		var m=bytes_to_var(b) if b.size()>=8 and b.size()<600 else null
		if not m is Array or m.size() not in [6,7] or str(m[0])!="fallow": continue
		if not m[3] is int or m[3]<1 or m[3]>65535 or not m[4] is int: continue
		var id:=str(m[6]).left(32) if m.size()==7 else ip+":"+str(m[3])
		if id.is_empty(): continue
		var now:=Time.get_ticks_msec()
		if rooms.has(id) and rooms[id][5]!=ip and now-int(rooms[id][4])<2300: continue
		rooms[id]=[str(m[2]).left(24),int(m[3]),int(m[4]),str(m[5]).left(18),now,ip]
	for k in rooms.keys():
		if Time.get_ticks_msec()-int(rooms[k][4])>4800: rooms.erase(k)
static func addresses()->Array:
	return Invite.adapters().map(func(e): return e[0])
func _spawn(f:Callable)->void:
	if up and up.is_started(): up.wait_to_finish()
	up=Thread.new(); up.start(f)
func _release_mapping(port:int)->void:
	if test_local or port<1: return
	_spawn(func():
		var u:=UPNP.new()
		if u.discover(1500,2,"InternetGatewayDevice")==OK: u.delete_port_mapping(port,"UDP")
	)
func open_wan()->void:
	if not online() or client() or mapping_pending or mapped or test_local: return
	var generation:=epoch; var port:=active_port
	mapping_pending=true; up_msg=tr("Asking the router...")
	_spawn(func():
		var u:=UPNP.new()
		var ok:=u.discover(2500,2,"InternetGatewayDevice")==UPNP.UPNP_RESULT_SUCCESS and u.get_gateway()!=null
		var ip:=u.query_external_address() if ok else ""
		if not ip.is_valid_ip_address() or Invite.local(ip) or Invite.is_tail(ip) or ip.begins_with("127.") or ip=="0.0.0.0": ok=false
		if ok: ok=u.add_port_mapping(port,port,"Fallow County","UDP",3600)==UPNP.UPNP_RESULT_SUCCESS
		_wan_done.call_deferred(ok,ip,generation,port)
	)
func _wan_done(ok:bool,ip:String,generation:int,port:int)->void:
	mapping_pending=false
	if generation!=epoch or not online():
		if ok: _release_mapping(port)
		return
	mapped=ok; mapped_port=port; wan=ip if ok else ""
	up_msg=tr("Router mapping requested for one hour. Direct connection depends on your ISP.") if ok else tr("No public route. Use the virtual LAN invite instead.")
	if G and G.ui and G.ui.wins.has("invite"): G.ui.wins.invite.refresh()

func probe(input:String)->String:
	var endpoint:=Invite.endpoint(input)
	if endpoint=="": return "请先粘贴完整的邀请链接或 FC 邀请码。"
	var socket:MultiplayerPeer
	var request:="FC_STATUS_2".to_ascii_buffer()
	if endpoint.begins_with("ws"):
		var web:=_socket()
		if web.create_client(endpoint.get_slice("#",0))!=OK: return "无法打开邀请链接。"
		request=endpoint.get_slice("#",1).to_ascii_buffer()+request; socket=web
	else:
		var udp_test:=ENetMultiplayerPeer.new()
		var ip:=endpoint; var port:=PORT
		if ip.count(":")==1: port=int(ip.get_slice(":",1)); ip=ip.get_slice(":",0)
		if udp_test.create_client(ip,port)!=OK: return "无法打开该地址。"
		socket=udp_test
	var began:=Time.get_ticks_msec(); var sent:=false
	var answer:="没有收到房间应答。请检查房主是否在线、链接是否过期以及双方版本。"
	while Time.get_ticks_msec()-began<7500:
		socket.poll()
		if socket.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED: break
		if not sent and socket.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED:
			socket.set_target_peer(1); socket.transfer_mode=MultiplayerPeer.TRANSFER_MODE_RELIABLE
			if socket.put_packet(request)!=OK: break
			sent=true
		if socket.get_available_packet_count()>0:
			var text:=socket.get_packet().get_string_from_ascii()
			if text.begins_with("FC_READY|"):
				var version:=text.get_slice("|",1)
				answer="房间已连接 · v%s · %d/8 人 · 握手 %d ms"%[version,int(text.get_slice("|",2)),Time.get_ticks_msec()-began]
				if version!=str(ProjectSettings.get_setting("application/config/version")): answer+=" · 请统一版本"
			break
		await get_tree().process_frame
	socket.close()
	return answer

func _echo(q:Mate,stamp:int)->void:
	if stamp not in q.rtt_samples or stamp<=q.last_echo: return
	q.rtt_samples.erase(stamp); q.last_echo=stamp
	q.ping=maxi(1,Time.get_ticks_msec()-stamp)
func latency()->Dictionary:
	var now:=Time.get_ticks_msec(); var worst:=0; var details:=PackedStringArray()
	var stale:=false
	for person:Mate in mates.values():
		if not person.ready or (client() and person.slot!=0): continue
		var late:=person.last_echo>=0 and now-person.last_echo>4000
		if person.last_echo<0 and person.rtt_samples.size()>=4: late=true
		stale=stale or late
		var label:="超时" if late else ("%d ms"%person.ping if person.last_echo>=0 else "检测中")
		details.append(person.name+"   "+label)
		if not late: worst=maxi(worst,person.ping)
	var transport:="Funnel" if web_room else "UDP"
	var text:="等待来客" if details.is_empty() else ("超时" if stale else ("%d ms"%worst if worst>0 else "检测中"))
	return {"text":transport+" · "+text,"worst":worst,"late":stale or worst>RTT_LIMIT,"tip":"往返延迟 · 目标 ≤ 360 ms\n"+"\n".join(details)}
