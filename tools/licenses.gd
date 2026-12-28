# Writes the engine and third-party licence texts that must travel with the game.  --script tools/licenses.gd -- <out>
extends SceneTree
func _init():
	var o="Fallow County is made with Godot Engine.\n\n"+Engine.get_license_text()+"\n\n==== Third-party components inside the engine ====\n"
	for c in Engine.get_copyright_info():
		o+="\n"+c.name+"\n"
		for p in c.parts: o+="  (c) "+"\n  (c) ".join(p.copyright)+"\n  Licence: "+p.license+"\n"
	var L=Engine.get_license_info(); for k in L: o+="\n\n==== "+k+" ====\n"+L[k]
	if FileAccess.file_exists("res://assets/fonts/OFL-NotoSansSC.txt"): o+="\n\n==== Noto Sans SC font ====\n"+FileAccess.get_file_as_string("res://assets/fonts/OFL-NotoSansSC.txt")
	var f=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE); f.store_string(o.replace("\r\n","\n").replace("\n","\r\n")); f.close(); quit()
