extends SceneTree
## Per-pixel write trace for Native Big Explosion, paired with
## tools/trace_big_explosion_original.mjs. This is a CI diagnostic, not a test.
const PAINTER = preload("res://tests/native_trace_painter.gd")
const TRACE_PARTICLES = preload("res://tests/native_trace_particles.gd")
const RUNTIME = preload("res://addons/pixelfx/native/runtime.gd")
const BIG_EXPLOSION = preload("res://addons/pixelfx/effects/big_explosion.gd")

const TARGETS = {
	"default": {
		30: [[202,258],[208,259],[209,259],[210,259],[200,260],[209,260]],
		34: [[203,256],[202,257],[203,257],[202,258],[206,258],[206,259]],
		39: [[200,254]],
		40: [[216,258],[216,259],[216,260]],
		41: [[228,261]],
		44: [[209,257],[208,258],[209,258],[208,259]],
		49: [[252,258],[253,258]]
	},
	"transformed": {
		29: [[154,255],[154,256]],
		35: [[130,249]],
		38: [[213,265],[214,265],[215,265],[213,266]],
		44: [[150,251]],
		48: [[106,245]]
	}
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cases: Array[Dictionary] = [
		{"variant":"default", "options":{"x":180.0,"y":262.0}},
		{"variant":"transformed", "options":{"x":180.0,"y":262.0,"seed":37,"flip":true,"angle":0.17,"light":0.7}}
	]
	var records: Array[Dictionary] = []
	var particle_records: Array[Dictionary] = []
	var total_records: int = 0
	for item in cases:
		var variant: String = item.variant
		var fx = RUNTIME.new(BIG_EXPLOSION.META, func(options): return BIG_EXPLOSION.new(options), item.options)
		var old_particles = fx.impl.particles
		var trace_particles = TRACE_PARTICLES.new(1,old_particles.ground,old_particles.sparks,old_particles.rng)
		trace_particles.trace_variant=variant
		trace_particles.list=old_particles.list
		trace_particles.t=old_particles.t
		trace_particles.capacity=old_particles.capacity
		trace_particles.peak_count=old_particles.peak_count
		trace_particles.capacity_drops=old_particles.capacity_drops
		trace_particles.haze=old_particles.haze
		trace_particles.on_land=old_particles.on_land
		trace_particles.fire_ramp=old_particles.fire_ramp
		trace_particles.smoke_ramp=old_particles.smoke_ramp
		trace_particles.hot=old_particles.hot
		fx.impl.particles=trace_particles
		fx.impl.blazes.ps=trace_particles
		var painter = PAINTER.new(360, 300)
		for frame in range(217):
			painter.clear()
			var points: Array = TARGETS[variant].get(frame, [])
			painter.configure_trace(variant, frame, points)
			trace_particles.trace_frame=frame if TARGETS[variant].has(frame) else -1
			fx.draw(painter)
			fx.update(1.0 / 30.0)
		var case_records: Array = painter.trace_records
		for record in case_records:
			records.append(record)
		for particle_record in trace_particles.trace_records:
			particle_records.append(particle_record)
		total_records += case_records.size()
	var output_dir: String = ProjectSettings.globalize_path("res://../reports/native-effects/diagnostic")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var payload: Dictionary = {
		"source": "native GDScript Runtime + Big Explosion + tracing Painter",
		"diagnostic_run": 46249358034,
		"diagnostic_repo_commit": "93ac439f9e66a6082030854566cfb11d0b4da0ea",
		"original_submodule_commit": OS.get_environment("ORIGINAL_SUBMODULE_SHA"),
		"native_repo_commit": OS.get_environment("GITHUB_SHA"),
		"frames_rendered_per_variant": 217,
		"targets": TARGETS,
		"records": records,
		"particle_records": particle_records
	}
	var path: String = output_dir.path_join("big_explosion_native_trace.json")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write trace output: " + path)
		quit(1)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	var counts: Dictionary = {"default_records":0,"transformed_records":0,"total_records":total_records,"particle_records":particle_records.size(),"target_pixels":_target_count(TARGETS)}
	for record in records:
		var key: String = str(record.variant) + "_records"
		counts[key] = int(counts.get(key,0)) + 1
	counts["output"] = path
	print(JSON.stringify(counts))
	quit(0)

func _target_count(all_targets: Dictionary) -> int:
	var count: int = 0
	for frames in all_targets.values():
		for points in frames.values():
			count += points.size()
	return count
