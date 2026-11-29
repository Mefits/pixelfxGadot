extends SceneTree
const FX=preload("res://addons/pixelfx/effects/crit_hit.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const RUNTIME=preload("res://addons/pixelfx/native/runtime.gd")
const BATCH=preload("res://addons/pixelfx/native/batch.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var shared_batch=BATCH.new()
	shared_batch.defer_finish=true
	var cpp: bool=OS.get_cmdline_user_args().has("--cpp")
	if cpp and not shared_batch.enable_acceleration():
		push_error("C++ ordered Painter batch missing")
		quit(1)
		return
	var left=RUNTIME.new(FX.META,func(options): return FX.new(options),{"x":150,"y":106,"seed":3,"_batch":shared_batch})
	var right=RUNTIME.new(FX.META,func(options): return FX.new(options),{"x":210,"y":106,"seed":7,"flip":true,"_batch":shared_batch})
	var capture_dir: String=""
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			capture_dir=arg
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	var painter=PAINTER.new(360,136)
	var golden: PackedByteArray=FileAccess.get_file_as_bytes("res://tests/fixtures/crit_hit_multi.bin")
	var bytes_per_frame: int=360*136*4
	var frames: int=int(round(FX.DURATION*30.0))+1
	if golden.size()!=frames*bytes_per_frame*2:
		push_error("Two-fighter Critical Hit fixture has an unexpected size")
		quit(1)
		return
	var failures: int=0
	var times: Array[float]=[]
	for frame in range(frames):
		painter.clear()
		var started: int=Time.get_ticks_usec()
		left.draw(painter)
		right.draw(painter)
		shared_batch.flush()
		times.append(float(Time.get_ticks_usec()-started)/1000.0)
		var color: PackedByteArray=painter.rgba_bytes()
		var light: PackedByteArray=painter.rgba_bytes(true)
		if not capture_dir.is_empty():
				if not _save_capture(color,light,capture_dir,frame):
					failures+=1
		var different: int=0
		var base: int=frame*bytes_per_frame*2
		for offset in range(0,bytes_per_frame,4):
			if color.decode_u32(offset)!=golden.decode_u32(base+offset):
				different+=1
			if light.decode_u32(offset)!=golden.decode_u32(base+bytes_per_frame+offset):
				different+=1
		if different>0:
			print("Two-fighter Critical Hit frame ",frame," mismatched packed pixels: ",different)
		failures+=different
		left.update(1.0/30.0)
		right.update(1.0/30.0)
	times.sort()
	var p95: float=times[mini(times.size()-1,int(floor(times.size()*0.95)))]
	var calls: int=shared_batch.accelerated_calls
	var groups: int=shared_batch.accelerated_groups
	var rejected: int=shared_batch.rejected_calls
	print("Two-fighter Critical Hit parity: ",frames," frames; ",failures," mismatched packed color/light pixels; p95 ",p95," ms; ","C++ batch" if cpp else "GDScript")
	print("Two-fighter batch calls ",calls," groups ",groups," rejected ",rejected)
	if cpp and (calls<=0 or groups!=calls*2 or rejected!=0):
		failures+=1
	if not capture_dir.is_empty():
		print("Two-fighter PNG sequence: ",capture_dir)
	quit(0 if failures==0 else 1)

func _save_capture(color: PackedByteArray,light: PackedByteArray,dir: String,frame: int) -> bool:
	const WIDTH: int=360
	const HEIGHT: int=136
	var rgba:=PackedByteArray()
	rgba.resize(WIDTH*HEIGHT*4)
	for py in range(HEIGHT):
		for px in range(WIDTH):
			var i: int=(py*WIDTH+px)*4
			var a: float=float(color[i+3])/255.0
			var br: float=8.0
			var bg: float=10.0
			var bb: float=19.0
			if py>=106:
				br=10.0+float(py-106)*0.08
				bg=13.0+float(py-106)*0.1
				bb=23.0+float(py-106)*0.14
			if py==106:
				br=39.0
				bg=46.0
				bb=62.0
			rgba[i]=int(clampf(float(color[i])*a+br*(1.0-a)+float(light[i]),0.0,255.0))
			rgba[i+1]=int(clampf(float(color[i+1])*a+bg*(1.0-a)+float(light[i+1]),0.0,255.0))
			rgba[i+2]=int(clampf(float(color[i+2])*a+bb*(1.0-a)+float(light[i+2]),0.0,255.0))
			rgba[i+3]=255
	var image:=Image.create_from_data(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8,rgba)
	var path: String=dir.path_join("crit_hit_multi_%03d.png"%frame)
	var error: Error=image.save_png(path)
	if error!=OK:
		push_error("Could not save two-fighter capture: "+path)
		return false
	return true
