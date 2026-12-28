extends Node
## The mirror supplies bytes only. Only a locally pinned publisher key can authorize a build.
const Key=preload("res://src/core/release_key.gd")
const REPO:="lby749/FallowCounty"
const MANIFESTS:=["https://cdn.jsdelivr.net/gh/"+REPO+"@main/update.txt","https://raw.githubusercontent.com/"+REPO+"/main/update.txt"]
const PROXY:="https://gh-proxy.com/"
const NEXT:="FallowCounty.next.exe"
const RECEIPT:="FallowCounty.update.txt"
const NAME:="FallowCounty.exe"
const PREV:="FallowCounty.previous.exe"
signal changed
var status:="Check for updates"
var busy:=false
var ready_to_apply:=false
var active:HTTPRequest
var folder:=OS.get_executable_path().get_base_dir()
var current:=str(ProjectSettings.get_setting("application/config/version"))
var target:=""
var part:=""
var serial:=0
var enabled:=true
var preferred:=true
const DAY:=86400
func due()->bool:
	var now:=int(Time.get_unix_time_from_system())
	var last:=int(Keys.opt("last_update_check",0))
	return enabled and (last<=0 or last>now or now-last>=DAY)
func automatic()->void:
	if due(): check(false)

func _ready()->void:
	enabled=bool(Keys.opt("autoupdate",true))
	preferred=bool(Keys.opt("update_mirror",true))
func _status(value:String)->void:
	status=value; changed.emit()
func caption()->String:
	return tr(status)+("  v"+target if target!="" else "")
func configure(on:bool,mirror:bool)->void:
	enabled=on; preferred=mirror
	Keys.set_opt("autoupdate",on); Keys.set_opt("update_mirror",mirror)
	cancel()
	if on: automatic()
func cancel()->void:
	serial+=1
	if active:
		active.cancel_request(); active.queue_free(); active=null
	if part!="": DirAccess.remove_absolute(part); part=""
	busy=false; ready_to_apply=false; target=""; _status("Check for updates")
static func version_number(v:String)->int:
	var components:=v.split(".")
	if components.size()!=3: return -1
	var n:=0
	for component in components:
		if component.length()>3 or not component.is_valid_int() or str(int(component))!=component or int(component)<0: return -1
		n=n*1000+int(component)
	return n
static func parse(text:String)->Dictionary:
	var parts:=text.strip_edges().split("|")
	if parts.size()!=5 or parts[0]!="FallowCounty-win64" or version_number(parts[1])<0: return {}
	var bytes:=int(parts[2])
	if bytes<1000000 or bytes>536870912 or parts[3].length()!=64 or not parts[3].is_valid_hex_number(): return {}
	var key:=CryptoKey.new()
	if key.load_from_string(Key.PEM,true)!=OK: return {}
	var hash_bytes:PackedByteArray="|".join(parts.slice(0,4)).sha256_buffer()
	if not Crypto.new().verify(HashingContext.HASH_SHA256,hash_bytes,Marshalls.base64_to_raw(parts[4]),key): return {}
	return {"version":parts[1],"bytes":bytes,"digest":parts[3]}
static func valid(path:String,info:Dictionary)->bool:
	if info.is_empty() or not FileAccess.file_exists(path): return false
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file: return false
	var expected:bool=file.get_length()==info.bytes
	file.close()
	return expected and FileAccess.get_sha256(path)==info.digest
static func payload_urls(version:String,mirror:bool)->Array:
	var url:="https://github.com/"+REPO+"/releases/download/v"+version+"/"+NAME
	return [PROXY+url,url] if mirror else [url]
func fetch(url:String,path:String="",limit:int=4096)->Array:
	var request:=HTTPRequest.new(); active=request
	request.use_threads=true; request.max_redirects=5; request.timeout=9 if path=="" else 210
	request.body_size_limit=limit; request.accept_gzip=false
	if path!="": request.download_file=path; request.download_chunk_size=262144
	add_child(request)
	var result:=[]
	if request.request(url)==OK: result=await request.request_completed
	request.queue_free()
	if active==request: active=null
	if result.size()!=4 or result[0]!=HTTPRequest.RESULT_SUCCESS or result[1]!=200:
		print("Update transport failed ",result.slice(0,2)); return []
	return [result[3]]
func check(manual:=true)->void:
	if busy or ready_to_apply: return
	if not OS.has_feature("windows") or OS.get_executable_path().get_file()!=NAME:
		_status("Manual installation"); return
	serial+=1; var ticket:=serial
	Keys.set_opt("last_update_check",int(Time.get_unix_time_from_system()))
	busy=true; target=""; _status("Checking updates")
	var info:={}; var receipt:=""
	var sources:Array=[MANIFESTS[1]]
	if preferred: sources.push_front(PROXY+MANIFESTS[1] if manual else MANIFESTS[0])
	for url in sources:
		print("Update check via ",str(url).get_slice("/",2))
		var response:=await fetch(url)
		if ticket!=serial: return
		if response.is_empty(): continue
		receipt=response[0].get_string_from_utf8(); info=parse(receipt)
		if not info.is_empty(): break
	if info.is_empty():
		busy=false; _status("Update unavailable"); return
	if version_number(info.version)<=version_number(current):
		busy=false; _status("Up to date"); return
	target=info.version; _status("Downloading update")
	var candidate:=folder.path_join(NEXT)
	var ok:=valid(candidate,info)
	if not ok:
		part=folder.path_join("FallowCounty."+str(OS.get_process_id())+".part")
		for url in payload_urls(target,preferred):
			print("Update payload via ",str(url).get_slice("/",2))
			var downloaded:=await fetch(url,part,info.bytes)
			if ticket!=serial: return
			if not downloaded.is_empty() and valid(part,info):
				ok=DirAccess.rename_absolute(part,candidate)==OK
				break
		if FileAccess.file_exists(part): DirAccess.remove_absolute(part)
		part=""
	if ok:
		var out:=FileAccess.open(folder.path_join(RECEIPT),FileAccess.WRITE)
		if out: out.store_string(receipt); out.close()
		else: ok=false
	busy=false; ready_to_apply=ok
	_status("Install on exit" if ok else "Update failed")
static func receipt_for(dir:String)->Dictionary:
	var f:=FileAccess.open(dir.path_join(RECEIPT),FileAccess.READ)
	if not f or f.get_length()>4096: return {}
	return parse(f.get_as_text())
func finish()->void:
	if not ready_to_apply: cancel(); return
	var exe:=folder.path_join(NEXT); var info:=receipt_for(folder)
	if not info.is_empty() and info.version==target and valid(exe,info):
		OS.create_process(exe,["--headless","--audio-driver","Dummy","--","--apply-fallow-update",str(OS.get_process_id())])
static func install(pid:int)->int:
	var exe:=OS.get_executable_path(); var dir:=exe.get_base_dir()
	if exe.get_file()!=NEXT or pid<=0: return 1
	var info:=receipt_for(dir)
	if info.is_empty() or info.version!=str(ProjectSettings.get_setting("application/config/version")) or not valid(exe,info): return 2
	var live:=dir.path_join(NAME); var previous:=dir.path_join(PREV); var temp:=dir.path_join("FallowCounty.installing")
	for i in 200:
		if not OS.is_process_running(pid): break
		OS.delay_msec(100)
	if OS.is_process_running(pid) or not FileAccess.file_exists(live): return 3
	if DirAccess.copy_absolute(exe,temp)!=OK or not valid(temp,info): return 4
	if DirAccess.rename_absolute(live,previous)!=OK: return 5
	if DirAccess.rename_absolute(temp,live)!=OK:
		DirAccess.rename_absolute(previous,live); return 6
	return 0
func cleanup()->void:
	var pending:=folder.path_join(NEXT)
	if not FileAccess.file_exists(pending): return
	var info:=receipt_for(folder)
	if not info.is_empty() and info.version==current and valid(pending,info):
		if DirAccess.remove_absolute(pending)==OK: DirAccess.remove_absolute(folder.path_join(RECEIPT))
