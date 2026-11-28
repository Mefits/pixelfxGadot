extends SceneTree
const FX=preload("res://addons/pixelfx/effects/sword_slash.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const RUNTIME=preload("res://addons/pixelfx/native/runtime.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var fx=RUNTIME.new(FX.META,func(options): return FX.new(options),{"x":FX.PIVOT.x,"y":FX.PIVOT.y})
	var cpp: bool=OS.get_cmdline_user_args().has("--cpp")
	var sample: bool=OS.get_cmdline_user_args().has("--sample")
	if cpp and not fx.impl.enable_acceleration():
		push_error("C++ ordered Painter batch missing")
		quit(1)
		return
	var painter=PAINTER.new(FX.SIZE.x,FX.SIZE.y)
	var golden: PackedByteArray=FileAccess.get_file_as_bytes("res://tests/fixtures/sword_slash.bin")
	var bytes_per_frame: int=FX.SIZE.x*FX.SIZE.y*4
	var frames: int=int(round(FX.DURATION*30.0))+1
	if golden.size()!=frames*bytes_per_frame*2:
		push_error("Sword Slash fixture has an unexpected size")
		quit(1)
		return
	var failures: int=0
	var times: Array[float]=[]
	for frame in range(frames):
		var check_frame: bool=not sample or frame%6==0 or frame==frames-1
		if check_frame:
			painter.clear()
			var started: int=Time.get_ticks_usec()
			fx.draw(painter)
			times.append(float(Time.get_ticks_usec()-started)/1000.0)
			var color: PackedByteArray=painter.rgba_bytes()
			var light: PackedByteArray=painter.rgba_bytes(true)
			var different: int=0
			var base: int=frame*bytes_per_frame*2
			for offset in range(0,bytes_per_frame,4):
				if color.decode_u32(offset)!=golden.decode_u32(base+offset):
					different+=1
				if light.decode_u32(offset)!=golden.decode_u32(base+bytes_per_frame+offset):
					different+=1
			if different>0:
				print("Sword Slash frame ",frame," mismatched packed pixels: ",different)
			failures+=different
		fx.update(1.0/30.0)
	times.sort()
	var p95: float=times[mini(times.size()-1,int(floor(times.size()*0.95)))]
	print("Sword Slash parity: ",frames," frames; ",times.size()," checked; ",failures," mismatched packed color/light pixels; p95 ",p95," ms; ","C++ batch" if cpp else "GDScript")
	print("Sword Slash batch calls ",fx.impl.batch.accelerated_calls," rejected ",fx.impl.batch.rejected_calls)
	if cpp and (fx.impl.batch.accelerated_calls<=0 or fx.impl.batch.rejected_calls!=0):
		failures+=1
	quit(0 if failures==0 else 1)
