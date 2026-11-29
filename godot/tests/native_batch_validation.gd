extends SceneTree
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures: int=0
	var batch=BATCH.new()
	var cfg:=PackedFloat64Array([16,16,0,0,0,0,1,1,0,1,1])
	if not batch._valid_config(cfg):
		push_error("GDScript rejected a valid Painter config")
		failures+=1
	var bad_cfg:=cfg.duplicate()
	bad_cfg[6]=0
	if batch._valid_config(bad_cfg):
		push_error("GDScript accepted a zero mirror config")
		failures+=1

	var commands:=PackedFloat64Array()
	commands.append_array(PackedFloat64Array([0,2,2,0,0,0xffffffff,1,0]))
	commands.append_array(PackedFloat64Array([1,3,3,0,0,0xff00ffff,0.5,0]))
	commands.append_array(PackedFloat64Array([2,0,0,5,5,0xffffffff,1,0]))
	commands.append_array(PackedFloat64Array([3,8,8,3,0,0xff00ffff,0.5,0]))
	commands.append_array(PackedFloat64Array([4,8,8,3,0,0xffffffff,1,0]))
	commands.append_array(PackedFloat64Array([5,8,8,3,0,0xff00ffff,0.5,0]))
	commands.append_array(PackedFloat64Array([6,1,1,10,10,0xffffffff,2,0.5]))
	commands.append_array(PackedFloat64Array([7,8,8,3,2,0xffffffff,0.5,0]))
	commands.append_array(PackedFloat64Array([8,8,8,10,2,2,0,1,1,0,1,0,0xff000000,0xffffffff,0,0,0,0,0,0]))
	commands.append_array(PackedFloat64Array([9,8,8,4,0.75,0xff000000,0.5,0]))
	commands.append_array(PackedFloat64Array([10,8,8,4,1,0xffffffff,1,0]))
	commands.append_array(PackedFloat64Array([11,1,1,15,15,0xff000000,0xffffffff,0.5,0.6,0,0,0]))
	if not batch._valid_commands(commands):
		push_error("GDScript rejected valid opcodes 0–11")
		failures+=1

	var bad_cases: Array[PackedFloat64Array]=[]
	var bad: PackedFloat64Array
	bad=PackedFloat64Array([12,0,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=commands.slice(commands.size()-20,commands.size()); bad.resize(19); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,10,0.2,2,0,1,1,0,1,0,0xff000000,0xffffffff,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,1025,2,2,0,1,1,0,1,0,0xff000000,0xffffffff,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,10,2,2,16385,1,1,0,1,0,0xff000000,0xffffffff,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,10,2,2,0,1,1,0,1,16385,0xff000000,0xffffffff,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,10,2,2,0,1,0,0,1,0,0xff000000,0xffffffff,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,10,2,2,0,1,1,0,1,0,4294967296.0,0xffffffff,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([9,8,8,4,1.01,0xff000000,0.5,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([9,8,8,4,0.75,4294967296.0,0.5,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([10,8,8,4,1025,0xffffffff,1,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([11,1,1,15,15,0xff000000,0xffffffff,1.2,0.6,0,0,0]); bad_cases.append(bad)
	for i in range(bad_cases.size()):
		if batch._valid_commands(bad_cases[i]):
			push_error("GDScript accepted malformed command case "+str(i))
			failures+=1

	var args: PackedStringArray=OS.get_cmdline_user_args()
	if args.has("--cpp"):
		if not ClassDB.class_exists("PixelFXRaster"):
			push_error("C++ PixelFXRaster extension is unavailable")
			failures+=1
		else:
			var native: Object=ClassDB.instantiate("PixelFXRaster")
			var color:=PackedInt32Array()
			var light:=PackedInt32Array()
			color.resize(256)
			light.resize(256)
			color.fill(0x12345678)
			light.fill(0x23456789)
			var valid_out: Array=native.render_batch(color,light,cfg,commands)
			if valid_out.size()!=2:
				push_error("C++ rejected valid opcodes 0–11")
				failures+=1
			for i in range(bad_cases.size()):
				var rejected: Array=native.render_batch(color,light,cfg,bad_cases[i])
				if not rejected.is_empty():
					push_error("C++ accepted malformed command case "+str(i))
					failures+=1
			var many:Array=native.render_batch_many(color,light,[cfg,cfg],[commands,commands])
			if many.size()!=2:
				push_error("C++ rejected valid shared command groups")
				failures+=1
			var atomic:Array=native.render_batch_many(color,light,[cfg,cfg],[commands,bad_cases[0]])
			if not atomic.is_empty():
				push_error("C++ shared batch accepted a malformed later group")
				failures+=1
			var invalid_config:=cfg.duplicate()
			invalid_config[6]=0
			if not native.render_batch(color,light,invalid_config,commands).is_empty():
				push_error("C++ accepted an invalid Painter config")
				failures+=1
			var shared=BATCH.new()
			shared.defer_finish=true
			if not shared.enable_acceleration():
				push_error("C++ shared batch accelerator is unavailable")
				failures+=1
			else:
				var painter=PAINTER.new(16,16)
				for i in range(65):
					painter.place(float(i%16),float(i%16))
					var recorder=shared.begin(painter)
					recorder.dot(1,1,0xffffffff,1.0)
					shared.finish()
				shared.flush()
				if shared.accelerated_calls!=2 or shared.accelerated_groups!=65 or shared.rejected_calls!=0:
					push_error("C++ shared batch did not split 65 groups into safe 64+1 calls")
					failures+=1

	print("Native Batch validation: ",bad_cases.size()," malformed command cases; ",failures," failures; ","C++" if args.has("--cpp") else "GDScript")
	quit(0 if failures==0 else 1)
