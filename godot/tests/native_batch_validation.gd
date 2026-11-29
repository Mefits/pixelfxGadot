extends SceneTree
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const SIM=preload("res://addons/pixelfx/native/sim_shapes.gd")
const MATH=preload("res://addons/pixelfx/native/math.gd")

# Force a rejected native call without relying on an installed older binary.
class RejectingBackend extends RefCounted:
	func render_batch(_color,_light,_config,_commands) -> Array:
		return []
	func render_batch_many(_color,_light,_configs,_commands) -> Array:
		return []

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
	# Opcode8 slot6 is a signed geometry offset, not an alpha field.
	commands.append_array(PackedFloat64Array([8,8,8,10,2,2,-2,1,1,0,1,0,0xff000000,0xffffffff,0,0,0,0,0,0]))
	commands.append_array(PackedFloat64Array([9,8,8,4,0.75,0xff000000,0.5,0]))
	commands.append_array(PackedFloat64Array([10,8,8,4,1,0xffffffff,1,0]))
	commands.append_array(PackedFloat64Array([11,1,1,15,15,0xff000000,0xffffffff,0.5,0.6,0,0,0]))
	var crystal:=PackedFloat64Array([12,8,12,9,6,-2,0.75,0,0.4,6,0xff101010,0xff303030,0xff505050,0xff707070,0xff909090,0xffffffff,0,0])
	commands.append_array(crystal)
	var fire_ramp: Array=[0xff101010,0xff202020,0xff303030,0xff404040,0xff505050,0xff606060,0xff707070,0xff808080,0xff909090]
	var smoke_ramp: Array=[0xff111111,0xff222222,0xff333333,0xff444444,0xff555555]
	commands.append_array(PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0,0]))
	for c in fire_ramp+smoke_ramp:
		commands.append(int(c)&0xffffffff)
	var ellipse_command:=PackedFloat64Array([14,8,8,7.5,2.25,0xff2080ff,0.7,0])
	commands.append_array(ellipse_command)
	var annular_command:=PackedFloat64Array([15,8,8,5,2,0xff20a0ff,0.85,1,1,1,0,-7,-7,7,0.5,0])
	commands.append_array(annular_command)
	if not batch._valid_commands(commands):
		push_error("GDScript rejected valid opcodes 0-15")
		failures+=1

	var bad_cases: Array[PackedFloat64Array]=[]
	var bad: PackedFloat64Array
	# Alpha is nonnegative for these raster opcodes. Op8 slot6 is a signed
	# geometry offset, not alpha, so it is deliberately excluded.
	var alpha_slots: Dictionary={0:6,1:6,2:6,3:6,4:6,5:6,6:7,7:6,9:6,10:6}
	var command_strides: Dictionary={0:8,1:8,2:8,3:8,4:8,5:8,6:8,7:8,8:20,9:8,10:8,11:12,12:18,13:24,14:8,15:16}
	var command_offset: int=0
	while command_offset<commands.size():
		var command_op: int=int(commands[command_offset])
		var command_stride: int=int(command_strides.get(command_op,0))
		if command_stride<=0:
			push_error("Unable to enumerate valid command stream for negative-alpha validation")
			failures+=1
			break
		if alpha_slots.has(command_op):
			var negative_alpha: PackedFloat64Array=commands.slice(command_offset,command_offset+command_stride)
			negative_alpha[int(alpha_slots[command_op])]=-0.25
			bad_cases.append(negative_alpha)
		command_offset+=command_stride
	bad=PackedFloat64Array([13,0,0,0,0,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([8,8,8,10,2,2,0,1,1,0,1,0,0xff000000,0xffffffff,0,0,0,0,0]); bad_cases.append(bad)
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
	bad=crystal.duplicate(); bad.resize(17); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0,0]); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,0.5,0.8,0.4,0.75,0,0,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,9.0,0.4,0.75,0,0,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,3,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0,1]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,8.1,0.75,0,0,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,8.1,0,0,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,16385,0,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0.5,0]+fire_ramp+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0,0,4294967296.0]+fire_ramp.slice(1)+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0,0]+fire_ramp.slice(0,8)+[4294967296.0]+smoke_ramp); bad_cases.append(bad)
	bad=PackedFloat64Array([13,8,8,4.5,0.8,0.4,0.75,0,0,0]+fire_ramp+smoke_ramp.slice(0,4)+[4294967296.0]); bad_cases.append(bad)
	for invalid in [[1,INF],[2,NAN],[3,0],[4,-1],[5,1025],[6,-0.1],[6,8.1],[7,0.5],[8,-1.1],[8,1.1],[9,5],[9,9],[9,6.5],[10,-1],[17,4294967296.0],[11,0.5]]:
		bad=crystal.duplicate()
		bad[int(invalid[0])]=float(invalid[1])
		bad_cases.append(bad)
	bad=ellipse_command.duplicate(); bad.resize(7); bad_cases.append(bad)
	for invalid in [[1,INF],[2,NAN],[1,16385],[2,-16385],[3,0.99],[3,1025],[4,0.49],[4,1025],[5,-1],[5,4294967296.0],[5,0.5],[6,-0.1],[6,8.1],[7,1]]:
		bad=ellipse_command.duplicate()
		bad[int(invalid[0])]=float(invalid[1])
		bad_cases.append(bad)
	var bad_ellipse: PackedFloat64Array=ellipse_command.duplicate()
	bad_ellipse[7]=1
	bad_cases.append(bad_ellipse)
	bad=annular_command.duplicate(); bad.resize(15); bad_cases.append(bad)
	for invalid in [[3,0],[3,1025],[4,0],[4,1025],[5,-1],[5,4294967296.0],[5,0.5],[6,-0.1],[6,8.1],[6,INF],[7,2],[7,0.5],[8,2],[8,0.5],[9,2],[9,0.5],[10,2],[10,0.5],[11,16385],[11,NAN],[12,-16385],[13,16385],[14,-16385],[15,1]]:
		bad=annular_command.duplicate()
		bad[int(invalid[0])]=float(invalid[1])
		bad_cases.append(bad)
	bad=annular_command.duplicate(); bad[11]=8; bad_cases.append(bad)
	bad=annular_command.duplicate(); bad[12]=1; bad_cases.append(bad)
	for i in range(bad_cases.size()):
		if batch._valid_commands(bad_cases[i]):
			push_error("GDScript accepted malformed command case "+str(i))
			failures+=1

	# Simulate an older extension rejecting a valid mixed stream. Valid groups
	# replay in order, and the live Painter configuration is restored.
	var rejecting=BATCH.new()
	rejecting.accelerator=RejectingBackend.new()
	rejecting.defer_finish=true
	var actual_fallback=PAINTER.new(32,32)
	var expected_fallback=PAINTER.new(32,32)
	for mirror in [false,true]:
		for p in [actual_fallback,expected_fallback]:
			p.place(16.25,19.5,mirror,0.17)
		var recorder=rejecting.begin(actual_fallback)
		recorder.dot(-2,-2,0xff223344)
		recorder.crystal(1.5,0.0,10.0,5.0,-2.0,[0xff101010,0xff303030,0xff505050,0xff707070,0xff909090,0xffffffff],{"glint":0.4})
		recorder.lobe(4.0,4.0,4.5,fire_ramp,smoke_ramp,0.8,0.4,0.75,0,0,0)
		recorder.annular(0.25,-1.5,11.5,3.5,0xff60a0ff,0.85,0,0,0,1,-11.5,-11.5,11.5,11.5)
		recorder.annular(-0.5,0.25,9.5,3.5,0xff2080ff,0.9,1,1,1,0,-13,-13,13,0.5)
		recorder.elliptical_glow(4.0,4.0,7.5,2.25,0xff2080ff,0.7)
		rejecting.finish()
		expected_fallback.dot(-2,-2,0xff223344)
		SIM.crystal(expected_fallback,1.5,0.0,10.0,5.0,-2.0,[0xff101010,0xff303030,0xff505050,0xff707070,0xff909090,0xffffffff],{"glint":0.4})
		SIM.lobe(expected_fallback,4.0,4.0,4.5,fire_ramp,smoke_ramp,0.8,0.4,0.75,0,0,0)
		_shockwave_oracle(expected_fallback,0.25,-1.5,11.5,3.5,0xff60a0ff,0.85)
		_glow_dome_oracle(expected_fallback,-0.5,0.25,9.5,3.5,0xff2080ff,0.9)
		_pool_oracle(expected_fallback,4.0,4.0,7.5,2.25,0xff2080ff,0.7)
	actual_fallback.place(7,9,false,0.21)
	var saved: PackedFloat64Array=rejecting._config(actual_fallback)
	rejecting.flush()
	if actual_fallback.color!=expected_fallback.color or actual_fallback.light!=expected_fallback.light or rejecting._config(actual_fallback)!=saved or rejecting.rejected_calls!=3:
		push_error("Rejected shared batch fallback parity/config restore failed")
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
				push_error("C++ rejected valid opcodes 0-15")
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
			var atomic_color: PackedInt32Array=color.duplicate()
			var atomic_light: PackedInt32Array=light.duplicate()
			var before_atomic_color: PackedInt32Array=atomic_color.duplicate()
			var before_atomic_light: PackedInt32Array=atomic_light.duplicate()
			var bad_annular: PackedFloat64Array=annular_command.duplicate()
			bad_annular[15]=1
			var atomic:Array=native.render_batch_many(atomic_color,atomic_light,[cfg,cfg],[commands,bad_annular])
			if not atomic.is_empty() or atomic_color!=before_atomic_color or atomic_light!=before_atomic_light:
				push_error("C++ shared batch accepted malformed later op15 or mutated buffers before rejection")
				failures+=1
			var invalid_config:=cfg.duplicate()
			invalid_config[6]=0
			if not native.render_batch(color,light,invalid_config,commands).is_empty():
				push_error("C++ accepted an invalid Painter config")
				failures+=1
			# Compare actual emitted crystal/lobe commands and fallback against the
			# unchanged scalar reference, with overlapping cells and transforms.
			var accelerated=BATCH.new()
			if not accelerated.enable_acceleration():
				failures+=1
			else:
				var ramp: Array=[0xff102030,0xff304050,0xff506070,0xff708090,0xff90a0b0,0xffb0c0d0,0xffd0e0f0,0xffffffff]
				var lobe_fire: Array=[0xff201010,0xff302020,0xff403030,0xff504040,0xff605050,0xff706060,0xff807070,0xff908080,0xffa09090]
				var lobe_smoke: Array=[0xff101010,0xff202020,0xff303030,0xff404040,0xff505050]
				for flip in [false,true]:
					for angle in [0.0,0.37]:
						var expected=PAINTER.new(64,64)
						var actual=PAINTER.new(64,64)
						var replay=PAINTER.new(64,64)
						for p in [expected,actual,replay]:
							p.place(32.25,37.5,flip,angle)
							p.fade=0.8
						var recorder=accelerated.begin(actual)
						for white in [false,true]:
							var opts: Dictionary={"a":0.75,"white":white,"glint":0.42 if not white else -1.0}
							var x: float=1.25 if white else -2.75
							var lobe_z: float=1.25 if white else -0.5
							SIM.crystal(expected,x,-0.25,19.5,9.25,-3.75,ramp,opts)
							recorder.crystal(x,-0.25,19.5,9.25,-3.75,ramp,opts)
							SIM.lobe(expected,x+4,13.5,7.25,lobe_fire,lobe_smoke,0.82,0.44,0.78,lobe_z,1,0)
							recorder.lobe(x+4,13.5,7.25,lobe_fire,lobe_smoke,0.82,0.44,0.78,lobe_z,1,0)
						var encoded: PackedFloat64Array=accelerated.commands.duplicate()
						var config: PackedFloat64Array=accelerated.current_config.duplicate()
						accelerated.finish()
						batch._replay_group(replay,config,encoded)
						if actual.color!=expected.color or actual.light!=expected.light or replay.color!=expected.color or replay.light!=expected.light or accelerated.rejected_calls!=0:
							push_error("Crystal/lobe native/replay pixel parity failed")
							failures+=1
					var style_expected=PAINTER.new(64,64)
					var style_actual=PAINTER.new(64,64)
					for p in [style_expected,style_actual]:
						p.place(32.25,37.5,true,0.37)
						p.fade=0.8
					SIM.lobe(style_expected,3.5,12.5,8.25,lobe_fire,lobe_smoke,0.75,0.5,0.85,-0.5,1,1)
					var style_batch=BATCH.new()
					if not style_batch.enable_acceleration():
						failures+=1
					else:
						var style_recorder=style_batch.begin(style_actual)
						style_recorder.lobe(3.5,12.5,8.25,lobe_fire,lobe_smoke,0.75,0.5,0.85,-0.5,1,1)
						style_batch.finish()
						if style_actual.color!=style_expected.color or style_actual.light!=style_expected.light or style_batch.rejected_calls!=0:
							push_error("Unsupported lobe style did not use scalar fallback")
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

	failures+=_ellipse_parity(args.has("--cpp"))
	failures+=_annular_parity(args.has("--cpp"))
	failures+=_direct_batch_ordering(args.has("--cpp"))
	failures+=_tracked_bounds(args.has("--cpp"))
	print("Native Batch validation: ",bad_cases.size()," malformed command cases; ",failures," failures; ","C++" if args.has("--cpp") else "GDScript")
	quit(0 if failures==0 else 1)

func _draw_bounds_case(d,op: int) -> void:
	var ramp: Array=[0xff101010,0xff303030,0xff505050,0xff707070,0xff909090,0xffffffff]
	match op:
		0: d.dot(-1.3,0.7,0xffffffff)
		1: d.blend(-1.3,0.7,0xffffffff,0.7)
		2: d.line(-5,-7,8,3,0xffffffff)
		4: d.circle(-1.3,0.7,0.3,0xffffffff)
		5: d.disc(-1.3,0.7,0.3,0xffffffff,0.8)
		8: d.crescent(0,0,8,4,-2,3,1,0.1,1.2,0.2,ramp)
		9: d.disc_profile(-1.3,0.7,5,0xffffffff,0.8,0.7)
		10: d.ring(0,0,6,2,0xffffffff)
		11: d.line_profile(-5,-7,8,3,0xff102030,0xffffffff,0.5)
		12:
			if d.has_method("crystal"):
				d.crystal(0,4,11,7,-3,ramp,{"glint":0.4})
			else:
				SIM.crystal(d,0,4,11,7,-3,ramp,{"glint":0.4})
		13:
			var fr: Array=ramp+[0xffdddddd,0xffeeeeee,0xffffffff]
			var sm: Array=ramp.slice(0,5)
			if d.has_method("lobe"):
				d.lobe(0,0,7,fr,sm,0.8,0.4,0.75)
			else:
				SIM.lobe(d,0,0,7,fr,sm,0.8,0.4,0.75)
		15: d.annular(0,0,8,2,0xffffffff,1,0,0,0,0,-9,-9,9,9)

func _tracked_bounds(cpp: bool) -> int:
	var failures: int=0
	for op in [0,1,2,4,5,8,9,10,11,12,13,15]:
		for backend in [0,1]:
			var p=PAINTER.new(40,36,-5,7)
			p.track_bounds=true
			var b=BATCH.new()
			b.defer_finish=true
			if backend==1:
				if cpp:
					if not b.enable_acceleration():
						return failures+1
				else:
					b.accelerator=RejectingBackend.new()
			for i in range(2):
				p.place(8.25+float(i)*10,22.5,i==1,0.37 if i==1 else 0.0)
				var d=b.begin(p)
				_draw_bounds_case(d,op)
				b.finish()
			b.flush()
			var bounds: Rect2i=p.content_bounds()
			var drawn: int=0
			for y in range(p.height):
				for x in range(p.width):
					if p.color[y*p.width+x]!=0:
						drawn+=1
						if not bounds.has_point(Vector2i(x,y)):
							push_error("Tracked bounds lost pixel for opcode %d backend %d" % [op,backend])
							failures+=1
							break
			if drawn==0 or not Rect2i(0,0,p.width,p.height).encloses(bounds):
				push_error("Tracked bounds fixture empty/outside canvas for opcode %d" % op)
				failures+=1
			p.clear()
			if p.content_bounds().has_area():
				failures+=1
	return failures

## Deferred Batch commands do not automatically order themselves around direct
## Painter writes. Explicit flush barriers are the contract used by mixed effects.
func _direct_batch_ordering(cpp: bool) -> int:
	var failures: int=0
	var painter=PAINTER.new(8,8)
	var batch=BATCH.new()
	batch.defer_finish=true
	if cpp:
		if not batch.enable_acceleration():
			push_error("C++ direct/Batch ordering accelerator is unavailable")
			return 1
	else:
		batch.accelerator=RejectingBackend.new()
	# Batch then flush then direct Painter: the direct write must be last.
	var recorder=batch.begin(painter)
	recorder.dot(3,3,0x7f2040ff,1.0)
	batch.finish()
	batch.flush()
	painter.put(3,3,0x7fff4020,1.0)
	var pixel_index: int=3*painter.width+3
	if painter.color[pixel_index]!=0x7fff4020:
		push_error("Direct Painter write was reordered before a flushed Batch command")
		failures+=1
	# Without the barrier, a finished deferred command remains pending and is
	# applied after the direct Painter write. This is intentional: callers must
	# flush at direct/deferred interleaving boundaries.
	painter.clear()
	recorder=batch.begin(painter)
	recorder.dot(3,3,0x7f2040ff,1.0)
	batch.finish()
	painter.put(3,3,0x7fff4020,1.0)
	batch.flush()
	if painter.color[pixel_index]!=0x7f2040ff:
		push_error("Deferred Batch no longer preserves its documented pending-until-flush behavior")
		failures+=1
	# Direct Painter then Batch then flush: the later Batch write must be last.
	painter.clear()
	painter.put(3,3,0x7fff4020,1.0)
	recorder=batch.begin(painter)
	recorder.dot(3,3,0x7f2040ff,1.0)
	batch.finish()
	batch.flush()
	if painter.color[pixel_index]!=0x7f2040ff:
		push_error("Flushed Batch command was reordered before an earlier direct Painter write")
		failures+=1
	if cpp:
		if batch.accelerated_calls!=3 or batch.accelerated_groups!=3 or batch.rejected_calls!=0:
			push_error("C++ direct/Batch ordering did not use three ordered accelerated groups")
			failures+=1
	elif batch.rejected_calls!=6:
		push_error("Rejected-backend direct/Batch ordering did not replay all three groups")
		failures+=1
	return failures

## Independent copy of the original BIG.pool callback; deliberately does not
## call the new Painter primitive or BIG.pool wrapper.
func _pool_oracle(p,x: float,y: float,rx: float,ry: float,c: int,k: float) -> void:
	if k<=0.004 or rx<1 or ry<0.5:
		return
	p.shade(x-rx,y-ry,x+rx,y+ry,func(px: float,py: float,out: Dictionary) -> void:
		var dx: float=(px-x)/rx
		var dy: float=(py-y)/ry
		var d: float=dx*dx+dy*dy
		if d<1:
			var f: float=1-sqrt(d)
			out.l=c
			out.k=f*f*k
	)

func _ellipse_parity(cpp: bool) -> int:
	var failures: int=0
	for flip in [false,true]:
		for angle in [0.0,0.17,-0.37]:
			var expected=PAINTER.new(48,32,-7,5)
			var scalar=PAINTER.new(48,32,-7,5)
			var actual=PAINTER.new(48,32,-7,5)
			var replay=PAINTER.new(48,32,-7,5)
			for p in [expected,scalar,actual,replay]:
				p.place(16.25,30.5,flip,angle)
				p.fade=0.83
				p.light_k=0.7
				p.color.fill(0x12345678)
				p.light.fill(0x7f112233)
			var recorder_batch=BATCH.new()
			recorder_batch.accelerator=RejectingBackend.new()
			var recorder=recorder_batch.begin(actual)
			# Overlap, saturation, clipping, fractional centers, threshold guards,
			# and an entirely off-canvas ellipse.
			for q in [[0.25,-1.5,28.75,8.5,0xff20a0ff,0.9],[3.5,-2.25,19.5,11.25,0xfff08040,2.0],[-19.0,0.0,14.0,5.5,0xff80ff20,0.45],[0.0,0.0,1.0,0.5,0xffffffff,0.6],[100.0,100.0,8.0,3.0,0xffffffff,0.8],[0.0,0.0,8.0,3.0,0xffffffff,0.004],[0.0,0.0,0.9,3.0,0xffffffff,1.0],[0.0,0.0,8.0,0.49,0xffffffff,1.0]]:
				_pool_oracle(expected,q[0],q[1],q[2],q[3],q[4],q[5])
				scalar.elliptical_glow(q[0],q[1],q[2],q[3],q[4],q[5])
				recorder.elliptical_glow(q[0],q[1],q[2],q[3],q[4],q[5])
			var encoded: PackedFloat64Array=recorder_batch.commands.duplicate()
			var config: PackedFloat64Array=recorder_batch.current_config.duplicate()
			recorder_batch.finish()
			replay.place(3,4,false,0.21)
			var saved_config: PackedFloat64Array=recorder_batch._config(replay)
			recorder_batch._replay_group(replay,config,encoded)
			if encoded.size()!=40 or not recorder_batch._valid_commands(encoded) or recorder_batch.rejected_calls!=1 or recorder_batch._config(replay)!=saved_config or actual.color!=expected.color or actual.light!=expected.light or scalar.color!=expected.color or scalar.light!=expected.light or replay.color!=expected.color or replay.light!=expected.light:
				push_error("Elliptical glow scalar/rejected/replay parity failed")
				failures+=1
			if cpp:
				var native_batch=BATCH.new()
				var native_p=PAINTER.new(48,32,-7,5)
				native_p.restore_batch_config(config)
				native_p.color.fill(0x12345678)
				native_p.light.fill(0x7f112233)
				if not native_batch.enable_acceleration():
					failures+=1
				else:
					native_batch._render_group(native_p,config,encoded)
					if native_batch.accelerated_calls!=1 or native_batch.rejected_calls!=0 or native_p.color!=expected.color or native_p.light!=expected.light:
						push_error("Elliptical glow native/oracle parity failed")
						failures+=1
					var shared_expected=PAINTER.new(48,32,-7,5)
					var shared_actual=PAINTER.new(48,32,-7,5)
					for p in [shared_expected,shared_actual]:
						p.place(16.25,30.5,flip,angle)
						p.fade=0.83
						p.light_k=0.7
						p.color.fill(0x12345678)
						p.light.fill(0x7f112233)
					var shared_batch=BATCH.new()
					shared_batch.defer_finish=true
					if not shared_batch.enable_acceleration():
						failures+=1
					else:
						var pool_cases: Array=[[0.25,-1.5,28.75,8.5,0xff20a0ff,0.9],[3.5,-2.25,19.5,11.25,0xfff08040,2.0],[-19.0,0.0,14.0,5.5,0xff80ff20,0.45],[0.0,0.0,1.0,0.5,0xffffffff,0.6],[100.0,100.0,8.0,3.0,0xffffffff,0.8]]
						for group_index in range(2):
							if group_index==1:
								for p in [shared_expected,shared_actual]:
									p.place(18.25,12.5,not flip,angle+0.13)
									p.fade=0.61
									p.light_k=0.45
							var shared_recorder=shared_batch.begin(shared_actual)
							var first: int=0 if group_index==0 else 2
							var last: int=2 if group_index==0 else pool_cases.size()
							for q_index in range(first,last):
								var q: Array=pool_cases[q_index]
								_pool_oracle(shared_expected,q[0],q[1],q[2],q[3],q[4],q[5])
								shared_recorder.elliptical_glow(q[0],q[1],q[2],q[3],q[4],q[5])
							shared_batch.finish()
						shared_batch.flush()
						if shared_batch.accelerated_calls!=1 or shared_batch.accelerated_groups!=2 or shared_batch.rejected_calls!=0 or shared_actual.color!=shared_expected.color or shared_actual.light!=shared_expected.light:
							push_error("Elliptical glow deferred render_batch_many parity failed")
							failures+=1
	return failures

## Independent Original ring callback oracle; deliberately bypasses annular().
func _shockwave_oracle(p,cx: float,cy: float,r: float,w: float,c: int,amount: float) -> void:
	var inner: float=maxf(0.0,r-w)
	p.each(cx-r,cy-r,cx+r,cy+r,func(px: float,py: float,sx: int,sy: int) -> void:
		var dx: float=px-cx
		var dy: float=py-cy
		var d2: float=dx*dx+dy*dy
		if d2>r*r or d2<inner*inner:
			return
		var alpha: float=0.0 if MATH.js_sin(MATH.js_atan2(dy,dx))>0.0 else amount
		p.put(sx,sy,c,alpha)
	)

## Independent Original _lib.js glowDome oracle. The return value counts samples
## below the local y+0.5 scan edge that still lie in Painter.each's screen AABB.
func _glow_dome_oracle(p,cx: float,cy: float,r: float,w: float,c: int,k: float) -> int:
	if k<=0.004 or w<1.0:
		return 0
	var below_scan_edge: Array[int]=[0]
	p.each(cx-r-w,cy-r-w,cx+r+w,cy+0.5,func(px: float,py: float,sx: int,sy: int) -> void:
		var d: float=absf(MATH.hypot(px-cx,py-cy)-r)/w
		if d>=1.0:
			return
		if py-cy>0.5:
			below_scan_edge[0]+=1
		p.add(sx,sy,c,(1.0-d)*(1.0-d)*k)
	)
	return below_scan_edge[0]

## Generic reference for the remaining ABI mode combinations. Traversal still
## comes from Painter.each; writes use the original Color/Light methods.
func _annular_variant_oracle(p,cx: float,cy: float,r: float,w: float,c: int,amount: float,radial_mode: int,target: int,falloff_mode: int,angle_mask: int,scan_x0: float,scan_y0: float,scan_x1: float,scan_y1: float) -> void:
	p.each(cx+scan_x0,cy+scan_y0,cx+scan_x1,cy+scan_y1,func(px: float,py: float,sx: int,sy: int) -> void:
		var dx: float=px-cx
		var dy: float=py-cy
		var d: float=0.0
		if radial_mode==0:
			var d2: float=dx*dx+dy*dy
			var inner: float=maxf(0.0,r-w)
			if d2>r*r or d2<inner*inner:
				return
			if falloff_mode==1:
				d=(r-sqrt(d2))/w
		elif radial_mode==1:
			d=absf(MATH.hypot(dx,dy)-r)/w
			if d>=1.0:
				return
		else:
			return
		if angle_mask==1 and MATH.js_sin(MATH.js_atan2(dy,dx))>0.0:
			return
		var strength: float=amount
		if falloff_mode==1:
			var f: float=1.0-d
			strength=f*f*amount
		if target==0:
			p.put(sx,sy,c,strength)
		else:
			p.add(sx,sy,c,strength)
	)

func _annular_parity(cpp: bool) -> int:
	var failures: int=0
	for flip in [false,true]:
		for angle in [0.0,0.17,-0.37]:
			var expected=PAINTER.new(48,32,-7,5)
			var scalar=PAINTER.new(48,32,-7,5)
			var actual=PAINTER.new(48,32,-7,5)
			var replay=PAINTER.new(48,32,-7,5)
			for p in [expected,scalar,actual,replay]:
				p.place(16.25,30.5,flip,angle)
				p.fade=0.83
				p.light_k=0.7
				p.color.fill(0x12345678)
				p.light.fill(0x7f112233)
			_shockwave_oracle(expected,0.25,-1.5,20.75,5.25,0xff20a0ff,0.85)
			scalar.annular(0.25,-1.5,20.75,5.25,0xff20a0ff,0.85,0,0,0,1,-20.75,-20.75,20.75,20.75)
			var below_scan_edge: int=_glow_dome_oracle(expected,-1.25,0.75,18.5,6.0,0xfff08040,1.35)
			scalar.annular(-1.25,0.75,18.5,6.0,0xfff08040,1.35,1,1,1,0,-24.5,-24.5,24.5,0.5)
			_glow_dome_oracle(expected,0.75,1.25,16.25,5.5,0xff20ff40,1.9)
			scalar.annular(0.75,1.25,16.25,5.5,0xff20ff40,1.9,1,1,1,0,-21.75,-21.75,21.75,0.5)
			_annular_variant_oracle(expected,-0.25,0.5,15.25,4.25,0xffa020f0,1.1,0,1,1,0,-15.25,-15.25,15.25,15.25)
			scalar.annular(-0.25,0.5,15.25,4.25,0xffa020f0,1.1,0,1,1,0,-15.25,-15.25,15.25,15.25)
			_annular_variant_oracle(expected,0.5,-0.25,14.25,4.75,0xff30d0e0,0.75,1,0,0,1,-19.0,-19.0,19.0,0.5)
			scalar.annular(0.5,-0.25,14.25,4.75,0xff30d0e0,0.75,1,0,0,1,-19.0,-19.0,19.0,0.5)
			_shockwave_oracle(expected,55.0,45.0,8.0,2.0,0xffd08020,0.7)
			scalar.annular(55.0,45.0,8.0,2.0,0xffd08020,0.7,0,0,0,1,-8.0,-8.0,8.0,8.0)
			if angle!=0.0 and below_scan_edge<=0:
				push_error("Rotated glowDome oracle did not exercise samples below local y+0.5")
				failures+=1
			if scalar.color!=expected.color or scalar.light!=expected.light:
				push_error("Annular scalar/original oracle parity failed flip="+str(flip)+" angle="+str(angle))
				failures+=1
			var native_batch=BATCH.new()
			if cpp:
				if not native_batch.enable_acceleration():
					push_error("C++ annular accelerator is unavailable")
					failures+=1
					continue
			else:
				native_batch.accelerator=RejectingBackend.new()
			var recorder=native_batch.begin(actual)
			recorder.annular(0.25,-1.5,20.75,5.25,0xff20a0ff,0.85,0,0,0,1,-20.75,-20.75,20.75,20.75)
			recorder.annular(-1.25,0.75,18.5,6.0,0xfff08040,1.35,1,1,1,0,-24.5,-24.5,24.5,0.5)
			recorder.annular(0.75,1.25,16.25,5.5,0xff20ff40,1.9,1,1,1,0,-21.75,-21.75,21.75,0.5)
			recorder.annular(-0.25,0.5,15.25,4.25,0xffa020f0,1.1,0,1,1,0,-15.25,-15.25,15.25,15.25)
			recorder.annular(0.5,-0.25,14.25,4.75,0xff30d0e0,0.75,1,0,0,1,-19.0,-19.0,19.0,0.5)
			recorder.annular(55.0,45.0,8.0,2.0,0xffd08020,0.7,0,0,0,1,-8.0,-8.0,8.0,8.0)
			var encoded: PackedFloat64Array=native_batch.commands.duplicate()
			var config: PackedFloat64Array=native_batch.current_config.duplicate()
			native_batch.finish()
			replay.place(2.0,3.0,false,0.21)
			var saved_config: PackedFloat64Array=native_batch._config(replay)
			native_batch._replay_group(replay,config,encoded)
			var expected_rejections: int=0 if cpp else 1
			if encoded.size()!=96 or not native_batch._valid_commands(encoded) or native_batch.annular_commands!=6 or native_batch.rejected_calls!=expected_rejections or (cpp and native_batch.accelerated_calls!=1) or native_batch._config(replay)!=saved_config or actual.color!=expected.color or actual.light!=expected.light or replay.color!=expected.color or replay.light!=expected.light:
				push_error("Annular C++/rejected fallback/replay parity failed flip="+str(flip)+" angle="+str(angle))
				failures+=1

	# Horizontal axis semantics: atan2(0,-x) produces sin(pi)>0 and is rejected,
	# while atan2(0,+x) produces zero and is accepted.
	var axis_expected=PAINTER.new(32,32)
	var axis_scalar=PAINTER.new(32,32)
	for p in [axis_expected,axis_scalar]:
		p.place(16.5,16.5,false,0.0)
	_shockwave_oracle(axis_expected,0.0,0.0,8.5,2.5,0xffffffff,1.0)
	axis_scalar.annular(0,0,8.5,2.5,0xffffffff,1.0,0,0,0,1,-8.5,-8.5,8.5,8.5)
	if axis_expected.color!=axis_scalar.color or (axis_expected.color[16*32+8]&0xffffffff)==0xffffffff or (axis_expected.color[16*32+24]&0xffffffff)!=0xffffffff:
		push_error("Annular shockwave horizontal-axis mask parity failed")
		failures+=1

	# Preserve atan2's signed-zero branch cut. The same screen sample maps to
	# dx<0 with dy=-0.0 or +0.0 depending on the exact Painter transform.
	for negative_zero in [true,false]:
		var signed_zero_bytes:=PackedByteArray()
		signed_zero_bytes.resize(8)
		if negative_zero:
			signed_zero_bytes[7]=0x80
		var signed_zero_component: float=signed_zero_bytes.decode_double(0)
		var signed_cfg:=PackedFloat64Array([32,32,0,0,16.5,16.5,-1.0,-1.0,signed_zero_component,1.0,1.0])
		var signed_expected=PAINTER.new(32,32)
		var signed_scalar=PAINTER.new(32,32)
		var signed_actual=PAINTER.new(32,32)
		for p in [signed_expected,signed_scalar,signed_actual]:
			p.restore_batch_config(signed_cfg)
		_shockwave_oracle(signed_expected,0.0,0.0,8.5,2.5,0xffffffff,1.0)
		signed_scalar.annular(0,0,8.5,2.5,0xffffffff,1.0,0,0,0,1,-8.5,-8.5,8.5,8.5)
		var signed_dx: float=signed_scalar.from_x(9.5,16.5)
		var signed_dy: float=signed_scalar.from_y(9.5,16.5)
		var signed_angle: float=MATH.js_atan2(signed_dy,signed_dx)
		var signed_sine: float=MATH.js_sin(signed_angle)
		var component_angle: float=MATH.js_atan2(signed_zero_component,-8.0)
		var component_sine: float=MATH.js_sin(component_angle)
		var signed_dy_negative_zero: bool=MATH.is_negative_zero(signed_dy)
		var signed_batch=BATCH.new()
		if cpp:
			if not signed_batch.enable_acceleration():
				push_error("C++ signed-zero annular accelerator is unavailable")
				failures+=1
				continue
		else:
			signed_batch.accelerator=RejectingBackend.new()
		var signed_recorder=signed_batch.begin(signed_actual)
		signed_recorder.annular(0,0,8.5,2.5,0xffffffff,1.0,0,0,0,1,-8.5,-8.5,8.5,8.5)
		signed_batch.finish()
		var left_pixel: int=signed_expected.color[16*32+9]&0xffffffff
		var scalar_pixel: int=signed_scalar.color[16*32+9]&0xffffffff
		var actual_pixel: int=signed_actual.color[16*32+9]&0xffffffff
		var expected_signed_rejections: int=0 if cpp else 1
		var signed_branch_mismatch: bool=(
			(negative_zero and (
				not MATH.is_negative_zero(signed_zero_component)
				or not signed_dy_negative_zero
				or signed_angle>=0.0
				or signed_sine>=0.0
				or left_pixel!=0xffffffff
			))
			or (not negative_zero and (
				MATH.is_negative_zero(signed_zero_component)
				or signed_dy_negative_zero
				or signed_angle<=0.0
				or signed_sine<=0.0
				or left_pixel==0xffffffff
			))
		)
		var signed_parity_mismatch: bool=(
			signed_scalar.color!=signed_expected.color
			or signed_scalar.light!=signed_expected.light
			or signed_actual.color!=signed_expected.color
			or signed_actual.light!=signed_expected.light
			or signed_batch.annular_commands!=1
			or signed_batch.rejected_calls!=expected_signed_rejections
			or (cpp and signed_batch.accelerated_calls!=1)
		)
		if signed_branch_mismatch or signed_parity_mismatch:
			var signed_details: String=(
				"negative_zero="+str(negative_zero)
				+" component="+str(signed_zero_component)
				+" component_negzero="+str(MATH.is_negative_zero(signed_zero_component))
				+" component_angle="+str(component_angle)
				+" component_sin="+str(component_sine)
				+" dx="+str(signed_dx)
				+" dy="+str(signed_dy)
				+" dy_negzero="+str(signed_dy_negative_zero)
				+" angle="+str(signed_angle)
				+" sin="+str(signed_sine)
				+" expected="+str(left_pixel)
				+" scalar="+str(scalar_pixel)
				+" actual="+str(actual_pixel)
				+" rejects="+str(signed_batch.rejected_calls)
				+" accelerated="+str(signed_batch.accelerated_calls)
			)
			push_error("Annular shockwave signed-zero atan2 branch-cut parity failed "+signed_details)
			failures+=1
	var axis_negative_bytes:=PackedByteArray()
	axis_negative_bytes.resize(8)
	axis_negative_bytes[7]=0x80
	var axis_negative_zero: float=axis_negative_bytes.decode_double(0)
	var axis_positive_zero: float=0.0
	var negative_pi: float=MATH.js_atan2(axis_negative_zero,axis_negative_zero)
	var positive_pi: float=MATH.js_atan2(axis_positive_zero,axis_negative_zero)
	var negative_zero_angle: float=MATH.js_atan2(axis_negative_zero,axis_positive_zero)
	var positive_zero_angle: float=MATH.js_atan2(axis_positive_zero,axis_positive_zero)
	if negative_pi!=-PI or positive_pi!=PI or MATH.js_sin(negative_pi)>=0.0 or MATH.js_sin(positive_pi)<=0.0 or not MATH.is_negative_zero(negative_zero_angle) or MATH.is_negative_zero(positive_zero_angle):
		push_error("Annular JS atan2 axis signed-zero semantics failed")
		failures+=1

	# The Light threshold is applied after fade*light_k, as in Painter.add.
	# Raw amount 0.004 is therefore visible when both multipliers are 2.
	var threshold_expected=PAINTER.new(32,32)
	var threshold_scalar=PAINTER.new(32,32)
	var threshold_actual=PAINTER.new(32,32)
	var threshold_replay=PAINTER.new(32,32)
	for p in [threshold_expected,threshold_scalar,threshold_actual,threshold_replay]:
		p.place(16.5,16.5,false,0.17)
		p.fade=2.0
		p.light_k=2.0
	_annular_variant_oracle(threshold_expected,0.0,0.0,11.5,4.5,0xff40c0ff,0.004,1,1,1,0,-16.0,-16.0,16.0,0.5)
	threshold_scalar.annular(0.0,0.0,11.5,4.5,0xff40c0ff,0.004,1,1,1,0,-16.0,-16.0,16.0,0.5)
	var threshold_batch=BATCH.new()
	if cpp:
		if not threshold_batch.enable_acceleration():
			push_error("C++ effective Light threshold annular accelerator is unavailable")
			failures+=1
	else:
		threshold_batch.accelerator=RejectingBackend.new()
	var threshold_recorder=threshold_batch.begin(threshold_actual)
	threshold_recorder.annular(0.0,0.0,11.5,4.5,0xff40c0ff,0.004,1,1,1,0,-16.0,-16.0,16.0,0.5)
	var threshold_encoded: PackedFloat64Array=threshold_batch.commands.duplicate()
	var threshold_config: PackedFloat64Array=threshold_batch.current_config.duplicate()
	threshold_batch.finish()
	var threshold_saved: PackedFloat64Array=threshold_batch._config(threshold_replay)
	threshold_batch._replay_group(threshold_replay,threshold_config,threshold_encoded)
	var lit_pixels: int=0
	for pixel in threshold_expected.light:
		if pixel!=0:
			lit_pixels+=1
	var expected_threshold_rejections: int=0 if cpp else 1
	if lit_pixels<=0 or threshold_encoded.size()!=16 or threshold_batch.annular_commands!=1 or threshold_batch.rejected_calls!=expected_threshold_rejections or (cpp and threshold_batch.accelerated_calls!=1) or threshold_batch._config(threshold_replay)!=threshold_saved or threshold_scalar.light!=threshold_expected.light or threshold_actual.light!=threshold_expected.light or threshold_replay.light!=threshold_expected.light:
		push_error("Annular Light effective fade/light_k threshold parity failed")
		failures+=1

	# Deferred groups exercise opcode15 through render_batch_many, including the
	# rejecting-backend replay path when no C++ accelerator is requested.
	var shared_expected=PAINTER.new(48,32,-7,5)
	var shared_actual=PAINTER.new(48,32,-7,5)
	var shared_batch=BATCH.new()
	shared_batch.defer_finish=true
	if cpp:
		if not shared_batch.enable_acceleration():
			push_error("C++ deferred annular accelerator is unavailable")
			failures+=1
	else:
		shared_batch.accelerator=RejectingBackend.new()
	for group_index in range(2):
		var group_flip: bool=group_index==1
		var group_angle: float=0.17 if group_index==1 else 0.0
		for p in [shared_expected,shared_actual]:
			p.place(17.25+float(group_index),25.5,group_flip,group_angle)
			p.fade=0.61 if group_index==1 else 0.83
			p.light_k=0.45 if group_index==1 else 0.7
		var shared_recorder=shared_batch.begin(shared_actual)
		_shockwave_oracle(shared_expected,0.25,-1.5,15.5,4.5,0xff40a0ff,0.75)
		shared_recorder.annular(0.25,-1.5,15.5,4.5,0xff40a0ff,0.75,0,0,0,1,-15.5,-15.5,15.5,15.5)
		_glow_dome_oracle(shared_expected,-0.5,0.25,14.5,5.0,0xfff08030,1.1)
		shared_recorder.annular(-0.5,0.25,14.5,5.0,0xfff08030,1.1,1,1,1,0,-19.5,-19.5,19.5,0.5)
		shared_batch.finish()
	shared_batch.flush()
	var expected_shared_rejections: int=0 if cpp else 3
	if shared_batch.annular_commands!=4 or shared_batch.accelerated_calls!=(1 if cpp else 0) or shared_batch.accelerated_groups!=(2 if cpp else 0) or shared_batch.rejected_calls!=expected_shared_rejections or shared_actual.color!=shared_expected.color or shared_actual.light!=shared_expected.light:
		push_error("Annular deferred render_batch_many/rejected replay parity failed")
		failures+=1
	return failures
