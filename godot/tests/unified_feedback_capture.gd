extends SceneTree
## Native visual evidence for the owner feedback: responsive sprint reversal
## and authored hand contact at the minimum pushbox gap.
const W = preload("res://lab/unified_motion/spatial_world.gd")
const CommandMap = preload("res://lab/combat_study_006/control.gd")
const View = preload("res://lab/unified_010/view.gd")
const FPS: int = 60
const RUN_SPEED: float = 128.
const FRAME_PATTERN: String = "frame-%03d.png"

var failures: Array[String] = []
var output_dir: String = ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok and not failures.has(label):
		failures.append(label)
		print("FAIL ", label)

func make_world(gap: float):
	return W.new(gap, true, 2, true, 1, {}, false, {}, [{}, {}], true, false)

func make_view():
	var view = View.new()
	view.extended = true
	view.reset()
	return view

func save_frame(view, world, folder: String, frame: int) -> bool:
	var before: PackedByteArray = world.save()
	var image: Image = view.render(world)
	if image == null or image.get_width() != View.WIDTH or image.get_height() != 420:
		return false
	if before != world.save():
		return false
	return image.save_png(folder.path_join(FRAME_PATTERN % frame)) == OK

func point_blank_trace(capture: bool, folder: String = "") -> Dictionary:
	var world = make_world(14.)
	var view = make_view() if capture else null
	if capture:
		DirAccess.make_dir_recursive_absolute(folder)
	var contact: Dictionary = {}
	var contact_frame: int = -1
	var frames: int = 0
	for frame in 36:
		var command: Dictionary = {"edge": CommandMap.LIGHT} if frame == 0 else {}
		var target_grounded: bool = not world.airborne(1)
		world.step(command, {})
		if contact.is_empty():
			for event in world.contacts:
				if int(event.attacker) == 0 and str(event.attack) == "jab":
					contact = event.duplicate(true)
					contact_frame = frame
					check(target_grounded, "point-blank target remains grounded at hit")
		if capture:
			check(save_frame(view, world, folder, frame), "point-blank native frame %d" % frame)
			frames += 1
	var ok: bool = (
		contact_frame >= 0
		and str(contact.get("result", "")) == "hit"
		and str(contact.get("hurt_region", "")) == "arm"
		and float(contact.get("distance", INF)) <= float(world.RADIUS)
		and int(world.actors[1].hp) == 92
		and world.contacts.size() == 1
		and (not capture or frames == 36)
	)
	return {"ok": ok, "gap": 14., "contact_frame": contact_frame, "contact": contact, "hp": world.actors[1].hp, "frames": frames, "expected_frames": 36}

func reverse_trace(capture: bool, folder: String = "") -> Dictionary:
	var world = make_world(260.)
	var view = make_view() if capture else null
	if capture:
		DirAccess.make_dir_recursive_absolute(folder)
	var zero_tick: int = -1
	var top_tick: int = -1
	var max_root_step: float = 0.
	var previous_x: float = world.root_x(0)
	var frames: int = 0
	for frame in 100:
		var command: Dictionary = {"forward": true, "sprint": true} if frame < 80 else {"back": true, "sprint": true}
		world.step(command, {})
		if frame >= 80:
			var speed: float = float(world.walkers[0].ground_speed)
			if zero_tick < 0 and speed <= 0.:
				zero_tick = frame - 79
			if top_tick < 0 and speed <= -RUN_SPEED * .99:
				top_tick = frame - 79
			max_root_step = maxf(max_root_step, absf(world.root_x(0) - previous_x))
		previous_x = world.root_x(0)
		if capture:
			check(save_frame(view, world, folder, frame), "sprint reversal native frame %d" % frame)
			frames += 1
	var ok: bool = zero_tick > 0 and zero_tick <= 6 and top_tick > 0 and top_tick <= 12 and max_root_step <= RUN_SPEED / 60. + .0001 and (not capture or frames == 100)
	return {"ok": ok, "forward_frames": 80, "reverse_frames": 20, "reverse_zero_tick": zero_tick, "reverse_full_speed_tick": top_tick, "max_root_step": max_root_step, "frames": frames, "expected_frames": 100}

func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		print("FAIL missing workspace --output directory")
		quit(1)
		return
	output_dir = str(args[0])
	DirAccess.make_dir_recursive_absolute(output_dir)
	var point_preflight: Dictionary = point_blank_trace(false)
	check(bool(point_preflight.ok), "point-blank Jab contact preflight")
	var reverse_preflight: Dictionary = reverse_trace(false)
	check(bool(reverse_preflight.ok), "responsive sprint reversal preflight")
	var point_result: Dictionary = point_preflight
	var reverse_result: Dictionary = reverse_preflight
	if bool(point_preflight.ok):
		point_result = point_blank_trace(true, output_dir.path_join("point_blank_jab"))
		check(bool(point_result.ok), "point-blank native capture")
	if bool(reverse_preflight.ok):
		reverse_result = reverse_trace(true, output_dir.path_join("sprint_reverse"))
		check(bool(reverse_result.ok), "sprint reversal native capture")
	var manifest: Dictionary = {
		"suite": "Unified Combat Lab player feedback capture",
		"fps": FPS,
		"resolution": [View.WIDTH, 420],
		"renderer": "View.render(World)",
		"world": "res://lab/unified_motion/spatial_world.gd",
		"scenarios": {"point_blank_jab": point_result, "sprint_reverse": reverse_result},
		"failures": failures
	}
	var file := FileAccess.open(output_dir.path_join("capture-manifest.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(manifest, "\t"))
		file.close()
	else:
		failures.append("capture manifest write failed")
	print("UNIFIED_FEEDBACK_CAPTURE ", JSON.stringify({"scenarios": manifest.scenarios, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
