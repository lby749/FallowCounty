extends RefCounted
# Only launch a foreground, per-room process. Never reset existing Serve/Funnel routes.
const TS:="C:/Program Files/Tailscale/tailscale.exe"
const APP:="C:/Program Files/Tailscale/tailscale-ipn.exe"
const PORT:=27017
const PUBLIC:=8443
var proc:={}
var url:=""
var error:=""
var connected:=false
var dns:=""
var peer_count:=0
var local_only:=false
func installed()->bool: return FileAccess.file_exists(TS)
func install_or_open()->void:
	if installed():
		OS.create_process(APP,[])
		return
	var installer:=OS.get_environment("LOCALAPPDATA").path_join("Microsoft/WindowsApps/winget.exe")
	if not FileAccess.file_exists(installer) or OS.create_process(installer,["install","--id","Tailscale.Tailscale","--exact","--source","winget","--interactive"])<0:
		OS.shell_open("https://tailscale.com/download/windows")
func info(args:Array)->Dictionary:
	var raw:=[]
	if not installed() or OS.execute(TS,args,raw)!=0 or raw.is_empty(): return {}
	var state=JSON.parse_string(str(raw[0]))
	return state if state is Dictionary else {}
func detect()->String:
	connected=false; dns=""; peer_count=0
	if not installed(): return "未安装 Tailscale。仅公网房主需要安装并登录。"
	var data:=info(["status","--json"])
	if data.get("BackendState","")!="Running": return "Tailscale 未连接，请打开客户端完成登录。"
	var own:Dictionary=data.get("Self",{})
	dns=str(own.get("DNSName","")).trim_suffix(".")
	if not own.get("Online",false) or not dns.ends_with(".ts.net"): return "检查 Tailscale 连接和 MagicDNS 后重试。"
	if data.get("Peer") is Dictionary:
		for entry in data.Peer.values():
			if entry.get("Online",false): peer_count+=1
	connected=true
	return "Tailscale 已连接  ·  在线对端 %d  ·  公网房主可开启 Funnel"%peer_count
func start(key:String,testing:bool)->String:
	local_only=testing
	if testing:
		url="ws://127.0.0.1:27017#"+key; return ""
	var status:=detect()
	if not connected: return status
	var routes:=info(["funnel","status","--json"])
	if routes.get("TCP",{}) is Dictionary and routes.get("TCP",{}).has(str(PUBLIC)): return "8443 已有其他服务，未修改原配置。"
	proc=OS.execute_with_pipe(TS,["funnel","--tls-terminated-tcp=8443","tcp://127.0.0.1:27017"],false)
	if not proc.has("pid"): return "无法启动 Funnel，请检查 Tailscale。"
	url="wss://"+dns+":8443#"+key
	return ""
func active()->bool: return local_only or (proc.has("pid") and OS.is_process_running(proc.pid))
func stop()->void:
	if proc.has("pid") and OS.is_process_running(proc.pid): OS.kill(proc.pid)
	proc.clear(); local_only=false; url=""; error=""
