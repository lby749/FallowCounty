extends RefCounted
## Offline IPv4 / UDP address codes. The check digits catch mistakes in transcription.
const LETTERS:="23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
static func code(ip:String,port:=27015)->String:
	if not ip.is_valid_ip_address() or ip.count(".")!=3 or port<1 or port>65535: return ""
	var v:=0
	for part in ip.split("."): v=(v<<8)|int(part)
	v=(v<<16)|port
	v=(v<<12)|(v%4093)
	var text:="FC"
	for index in 12:
		if index%4==0: text+="-"
		text+=LETTERS[(v>>((11-index)*5))&31]
	return text
static func decode(input:String)->String:
	var s:=input.strip_edges().to_upper().replace(" ","").replace("-","")
	if s.length()!=14 or not s.begins_with("FC"): return ""
	var v:=0
	for i in range(2,s.length()):
		var c:=LETTERS.find(s[i])
		if c<0: return ""
		v=(v<<5)|c
	var clean:=v>>12; var port:=clean&65535
	if (v&4095)!=clean%4093 or port<1: return ""
	var x:=clean>>16
	return "%d.%d.%d.%d:%d"%[(x>>24)&255,(x>>16)&255,(x>>8)&255,x&255,port]
static func endpoint(input:String)->String:
	var t:=input.strip_edges()
	if t.begins_with("wss://") or t.begins_with("ws://127.0.0.1:27017#"):
		var secret:=t.get_slice("#",1)
		if t.count("#")!=1 or secret.length()!=32 or not secret.is_valid_hex_number(false): return ""
		var host:=t.get_slice("#",0)
		if host=="ws://127.0.0.1:27017": return t
		if not host.ends_with(".ts.net:8443"): return ""
		for c in host.trim_prefix("wss://").trim_suffix(":8443"):
			if not c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-": return ""
		return t
	if t.to_upper().begins_with("FC-") or (t.length()==14 and t.to_upper().begins_with("FC") and not "." in t): return decode(t)
	if t.is_empty() or t.length()>253 or "/" in t or " " in t or "\n" in t or "\t" in t: return ""
	if t.count(":")>1: return t if t.is_valid_ip_address() else ""
	var address:=t.get_slice(":",0)
	if ":" in t:
		var port:=t.get_slice(":",1)
		if not port.is_valid_int() or int(port)<1 or int(port)>65535: return ""
	if not address.is_valid_ip_address():
		if address.replace(".","").is_valid_int() or address=="" or address.contains(".."): return ""
		for ch in address.to_lower():
			if not ch in "abcdefghijklmnopqrstuvwxyz0123456789.-": return ""
	return t
static func is_tail(ip:String)->bool:
	var x:=int(ip.get_slice(".",1))
	return ip.begins_with("100.") and x>=64 and x<128
static func local(ip:String)->bool:
	var x:=int(ip.get_slice(".",1))
	return ip.begins_with("10.") or ip.begins_with("192.168.") or (ip.begins_with("172.") and x>=16 and x<32)
static func adapters()->Array:
	var out:=[]; var seen:={}
	for adapter in IP.get_local_interfaces():
		var label:String=(str(adapter.get("friendly",""))+" "+str(adapter.get("name",""))).to_lower()
		for raw in adapter.addresses:
			var ip:=str(raw)
			if not ip.is_valid_ip_address() or ip.count(".")!=3 or ip.begins_with("127.") or ip.begins_with("169.254.") or seen.has(ip): continue
			var tag:="Other"; var score:=4
			if "tailscale" in label:
				tag="Tailscale"; score=2
			elif "zerotier" in label or "radmin" in label or "hamachi" in label or is_tail(ip):
				tag="Virtual LAN"; score=3
			elif local(ip):
				tag="Local network"; score=0 if ip.begins_with("192.168.") else 1
				if "virtual" in label or "vethernet" in label or "vmware" in label or "hyper-v" in label or "tun" in label: score=6
			out.append([ip,tag,score]); seen[ip]=true
	out.sort_custom(func(a,b): return a[2]<b[2])
	return out
