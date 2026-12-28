extends SceneTree
func _init():
	var a=OS.get_cmdline_user_args()
	for k in ["surf_a","surf_n"]:
		var im=Image.load_from_file(a[0]+"/"+k+".png"); var L=[]
		for i in im.get_height()/512:
			var s=im.get_region(Rect2i(0,i*512,512,512)); s.generate_mipmaps(k=="surf_n"); s.compress(Image.COMPRESS_BPTC if k=="surf_a" else Image.COMPRESS_S3TC,Image.COMPRESS_SOURCE_SRGB if k=="surf_a" else Image.COMPRESS_SOURCE_GENERIC); L.append(s)
		var D=[]; for s in L: D.append(s.get_data())
		var f=FileAccess.open_compressed(a[1]+"/"+k+".bin",FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD); f.store_var({"w":512,"fmt":L[0].get_format(),"d":D}); f.close(); print(k," ",D.size()," fmt ",L[0].get_format())
	quit()
