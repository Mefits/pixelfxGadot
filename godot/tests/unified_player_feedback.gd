extends SceneTree

const Walk = preload("res://lab/walk_control.gd")
const World = preload("res://lab/unified_motion/spatial_world.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok and not failures.has(label):
		failures.append(label)
		print("FAIL ", label)

func make_world(gap: float):
	return World.new(gap, true, 2, true, 1, {}, false, {}, [{}, {}], true, false)

func exercise_attack(edge: int, slot: int, gap: float, guarded: bool = false) -> Dictionary:
	var w = make_world(gap)
	var first_action := ""
	for t in 100:
		var a: Dictionary = {"edge": edge} if t == 0 and slot == 0 else {"guard": guarded and slot == 1}
		var b: Dictionary = {"edge": edge} if t == 0 and slot == 1 else {"guard": guarded and slot == 0}
		w.step(a, b)
		if t == 0:
			first_action = str(w.actors[slot].action)
	var found: Dictionary = {}
	for ev in w.contacts:
		if int(ev.attacker) == slot:
			found = ev
	return {
		"edge": edge,
		"slot": slot,
		"gap": gap,
		"action": first_action,
		"event": found,
		"contacts": w.contacts.size(),
		"hp": int(w.actors[1 - slot].hp),
		"final_gap": w.root_x(1) - w.root_x(0)
	}

func run() -> void:
	var movement = Walk.new()
	movement.travel_limit = 1000.
	for _t in 80:
		movement.step(1, true)
	var forward_speed: float = float(movement.ground_speed)
	var zero_tick := -1
	var reverse_top_tick := -1
	var max_reverse_step: float = 0.
	var previous_x: float = float(movement.x)
	for t in 60:
		movement.step(-1, true)
		max_reverse_step = maxf(max_reverse_step, absf(float(movement.x) - previous_x))
		previous_x = float(movement.x)
		if zero_tick < 0 and movement.ground_speed <= 0.:
			zero_tick = t + 1
		if reverse_top_tick < 0 and movement.ground_speed <= -Walk.RUN_SPEED * .99:
			reverse_top_tick = t + 1
	check(zero_tick > 0 and zero_tick <= 6, "sprint reversal crosses zero within six ticks")
	check(reverse_top_tick > 0 and reverse_top_tick <= 12, "sprint reversal reaches full opposite speed within twelve ticks")
	check(max_reverse_step <= Walk.RUN_SPEED / 60. + .0001, "sprint reversal has no root teleport")

	var attacks: Array = []
	for edge in [1, 2, 4, 512, 1024, 2048]:
		for slot in 2:
			var point_blank: Dictionary = exercise_attack(edge, slot, 14.)
			var close: Dictionary = exercise_attack(edge, slot, 18.)
			var blocked: Dictionary = exercise_attack(edge, slot, 14., true)
			attacks.append({"edge": edge, "slot": slot, "point_blank": point_blank, "close": close, "blocked": blocked})
			check(point_blank.event.get("result", "") == "hit" and point_blank.hp < 100, "point-blank hit resolves edge %d slot %d" % [edge, slot])
			check(close.event.get("result", "") == "hit" and close.hp < 100, "close hit resolves edge %d slot %d" % [edge, slot])
			check(blocked.event.get("result", "") == "block" and blocked.hp == 100, "point-blank guard resolves edge %d slot %d" % [edge, slot])
		if edge != 512:
			for slot in 2:
				var far: Dictionary = exercise_attack(edge, slot, 52.)
				check(far.event.get("result", "") == "miss" and far.hp == 100, "far-range miss remains edge %d slot %d" % [edge, slot])

	# Snapshot while reverse acceleration is still active, then replay the same
	# input stream from a fresh world and compare every authoritative state.
	var replay_a = make_world(300.)
	for _t in 80:replay_a.step({"forward":true,"sprint":true},{})
	for _t in 3:replay_a.step({"back":true,"sprint":true},{})
	var reverse_snapshot:PackedByteArray=replay_a.save()
	var replay_b = make_world(300.)
	replay_b.restore(reverse_snapshot)
	var replay_equal:bool=true
	for _t in 24:
		replay_a.step({"back":true,"sprint":true},{})
		replay_b.step({"back":true,"sprint":true},{})
		if replay_a.save()!=replay_b.save():replay_equal=false
	check(replay_equal, "reverse acceleration snapshot and replay are exact")

	print("UNIFIED_PLAYER_FEEDBACK ", JSON.stringify({
		"movement": {
			"initial_forward_speed": forward_speed,
			"reverse_zero_tick": zero_tick,
			"reverse_top_tick": reverse_top_tick,
			"max_root_step": max_reverse_step
		},
		"attacks": attacks,
		"failures": failures
	}))
	quit(0 if failures.is_empty() else 1)
