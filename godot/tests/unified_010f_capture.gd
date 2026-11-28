extends SceneTree
## Targeted 0.10f media only. Uses the real Combat/CommandMap/JumpControl
## world and View.render; workspace.cmd supplies immutable run provenance.
const W = preload("res://lab/unified_motion/spatial_world.gd")
const CommandMap = preload("res://lab/combat_study_006/control.gd")
const Asset = preload("res://lab/authoring/asset.gd")
const View = preload("res://lab/unified_010/view.gd")

const JUMP_EDGE: int = 256
const AIR_ATTACK_TICK: int = 47
const AIR_MAX_TICKS: int = 90
const POST_LANDING_FRAMES: int = 8
const M_SPRINT_TICKS: int = 25
const M_MAX_TICKS: int = 100
const WIDE_OUT_TICKS: int = 40
const WIDE_IN_TICKS: int = 54
const WIDE_GAP: float = 260.0
const FPS: int = 60
const FRAME_PATTERN: String = "frame-%03d.png"

var failures: Array[String] = []
var results: Dictionary = {}
var output_dir: String = ""

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, label: String) -> void:
    if not ok and not failures.has(label):
        failures.append(label)
        print("FAIL ", label)

func make_world(gap: float, document: Dictionary = {}) -> Variant:
    # workshop=true keeps original T WalkControl/JumpControl active;
    # spatial=false keeps this capture scoped to the 0.10f planar combat path.
    return W.new(gap, true, 2, true, 1, document, false, {}, [{}, {}], true, false)

func make_view() -> Variant:
    var view = View.new()
    view.extended = true
    view.reset()
    return view

func native_ready() -> bool:
    var view = make_view()
    return (
        ClassDB.class_exists("PixelFXBodyRaster")
        and ClassDB.class_exists("PixelFXAuraRaster")
        and view.raster != null and view.native_aura != null
    )

func contact_for(world: Variant, slot: int, attack: String) -> Dictionary:
    for event in world.contacts:
        if int(event.get("attacker", -1)) == slot and str(event.get("attack", "")) == attack:
            return event.duplicate(true)
    return {}

func contact_count_for(world: Variant, slot: int, attack: String) -> int:
    var count: int = 0
    for event in world.contacts:
        if int(event.get("attacker", -1)) == slot and str(event.get("attack", "")) == attack:
            count += 1
    return count

func landing_frame_for(world: Variant, slot: int) -> int:
    for landing in world.landings:
        if int(landing[1]) == slot:
            return int(landing[0])
    return -1

func metric_stats(samples: Array) -> Dictionary:
    if samples.is_empty():
        return {"n": 0, "p50_us": 0.0, "p95_us": 0.0, "p99_us": 0.0, "max_us": 0.0, "over_16667us": 0}
    var sorted: Array = samples.duplicate()
    sorted.sort()
    var over_budget: int = 0
    for sample in sorted:
        if float(sample) > 16667.0:
            over_budget += 1
    return {
        "n": sorted.size(),
        "p50_us": float(sorted[ceili(sorted.size() * 0.50) - 1]),
        "p95_us": float(sorted[ceili(sorted.size() * 0.95) - 1]),
        "p99_us": float(sorted[ceili(sorted.size() * 0.99) - 1]),
        "max_us": float(sorted[-1]),
        "over_16667us": over_budget
    }

func metric_bundle(sim_samples: Array, render_samples: Array, png_samples: Array) -> Dictionary:
    return {
        "simulation": metric_stats(sim_samples),
        "cpu_render": metric_stats(render_samples),
        "png_write": metric_stats(png_samples),
        "note": "Independent timings; percentiles are not summed. PNG write is capture I/O, not gameplay frame time."
    }

func save_frame(view: Variant, world: Variant, folder: String, frame: int) -> Dictionary:
    var before: PackedByteArray = world.save()
    var render_start: int = Time.get_ticks_usec()
    var image: Image = view.render(world)
    var render_us: int = Time.get_ticks_usec() - render_start
    if image == null:
        return {"ok": false}
    if image.get_width() != View.WIDTH or image.get_height() != 420:
        return {"ok": false}
    if before != world.save():
        return {"ok": false}
    var png_start: int = Time.get_ticks_usec()
    var save_error: int = image.save_png(folder.path_join(FRAME_PATTERN % frame))
    var png_us: int = Time.get_ticks_usec() - png_start
    return {"ok": save_error == OK, "render_us": render_us, "png_us": png_us}

func air_trace(slot: int, capture: bool, end_frame: int = -1, folder: String = "") -> Dictionary:
    var world = make_world(26.0)
    var view = make_view() if capture else null
    if capture:
        DirAccess.make_dir_recursive_absolute(folder)

    var started: bool = false
    var grounded_before_contact: bool = false
    var contact: Dictionary = {}
    var contact_frame: int = -1
    var landing_frame: int = -1
    var hitstop_frames: int = 0
    var frames_written: int = 0
    var max_frame: int = end_frame
    var sim_samples: Array[float] = []
    var render_samples: Array[float] = []
    var png_samples: Array[float] = []

    for frame in range(AIR_MAX_TICKS):
        var left: Dictionary = {}
        var right: Dictionary = {}
        var command: Dictionary = {}
        if frame == 0:
            command = {"edge": JUMP_EDGE}
            if slot == 0:
                left = command
            else:
                right = command
        elif frame == AIR_ATTACK_TICK:
            # World.normalize routes this through the real CommandMap using
            # the attacker's live airborne state: LIGHT becomes air_cross.
            command = {"edge": CommandMap.LIGHT}
            if slot == 0:
                left = command
            else:
                right = command

        var target_grounded_before_step: bool = not world.airborne(1 - slot)
        var sim_start: int = Time.get_ticks_usec()
        world.step(left, right)
        var sim_us: int = Time.get_ticks_usec() - sim_start
        if capture:
            sim_samples.append(float(sim_us))

        if frame == AIR_ATTACK_TICK:
            started = (
                world.actors[slot].action == "air_cross"
                and world.jumps[slot].state == 2
                and world.airborne(slot)
                and not world.airborne(1 - slot)
            )

        if contact.is_empty():
            var found: Dictionary = contact_for(world, slot, "air_cross")
            if not found.is_empty():
                contact = found
                contact_frame = frame
                grounded_before_contact = target_grounded_before_step

        if world.freeze > 0:
            hitstop_frames += 1
        if landing_frame < 0 and landing_frame_for(world, slot) >= 0:
            landing_frame = frame

        if capture:
            var saved: Dictionary = save_frame(view, world, folder, frame)
            check(bool(saved.get("ok", false)), "native PNG air_cross slot " + str(slot) + " frame " + str(frame))
            if bool(saved.get("ok", false)):
                frames_written += 1
                render_samples.append(float(saved.render_us))
                png_samples.append(float(saved.png_us))

        if end_frame >= 0 and frame >= end_frame:
            break
        if end_frame < 0 and landing_frame >= 0 and frame >= landing_frame + POST_LANDING_FRAMES:
            max_frame = frame
            break

    var hit_count: int = contact_count_for(world, slot, "air_cross")
    var expected_hp: int = 100 - int(world.rule_for("air_cross").get("damage", 0))
    var ok: bool = (
        started
        and not contact.is_empty()
        and str(contact.get("result", "")) == "hit"
        and str(contact.get("anchor", "")) == "hand_far"
        and grounded_before_contact
        and hit_count == 1
        and int(world.actors[1 - slot].hp) == expected_hp
        and hitstop_frames > 0
        and landing_frame > contact_frame
        and max_frame >= landing_frame + POST_LANDING_FRAMES
        and (not capture or frames_written == max_frame + 1)
    )

    return {
        "ok": ok,
        "slot": slot,
        "target_slot": 1 - slot,
        "start_frame": AIR_ATTACK_TICK,
        "started_in_jumpcontrol_flight": started,
        "target_grounded_at_marker": grounded_before_contact,
        "contact": contact,
        "contact_frame": contact_frame,
        "contact_count": hit_count,
        "target_hp": int(world.actors[1 - slot].hp),
        "hitstop_frames": hitstop_frames,
        "landing_frame": landing_frame,
        "last_frame": max_frame,
        "frames": frames_written,
        "expected_frames": max_frame + 1 if max_frame >= 0 else 0,
        "metrics": metric_bundle(sim_samples, render_samples, png_samples),
        "render_read_only": true
    }

func m_jab_trace(capture: bool, end_frame: int = -1, folder: String = "") -> Dictionary:
    var document: Dictionary = Asset.read(Asset.DIR + "jab.json")
    if document.is_empty() or not Asset.problem(document).is_empty():
        return {"ok": false, "error": "M jab source document missing or invalid"}

    var world = make_world(52.0, document)
    var view = make_view() if capture else null
    if capture:
        DirAccess.make_dir_recursive_absolute(folder)

    var sprint_entry: Dictionary = {}
    var sprint_root: float = 0.0
    var action_started: bool = false
    var transition_seeded: bool = false
    var root_preserved: bool = false
    var sprint_modifier_retained: bool = false
    var transition_delta: float = 0.0
    var contact: Dictionary = {}
    var contact_frame: int = -1
    var target_grounded_before_contact: bool = false
    var hitstop_frames: int = 0
    var frames_written: int = 0
    var max_frame: int = end_frame
    var peak_sprint_speed: float = 0.0
    var sim_samples: Array[float] = []
    var render_samples: Array[float] = []
    var png_samples: Array[float] = []

    for frame in range(M_MAX_TICKS):
        var command: Dictionary = {}
        if frame < M_SPRINT_TICKS:
            command = {"forward": true, "sprint": true}
        elif frame == M_SPRINT_TICKS:
            sprint_entry = world.players[0].pose.duplicate(true)
            sprint_root = world.root_x(0)
            command = {"forward": true, "sprint": true, "edge": CommandMap.LIGHT}

        if frame < M_SPRINT_TICKS:
            peak_sprint_speed = maxf(peak_sprint_speed, absf(float(world.walkers[0].ground_speed)))

        var target_grounded_before_step: bool = not world.airborne(1)
        var sim_start: int = Time.get_ticks_usec()
        world.step(command, {})
        var sim_us: int = Time.get_ticks_usec() - sim_start
        if capture:
            sim_samples.append(float(sim_us))

        if frame == M_SPRINT_TICKS:
            action_started = world.actors[0].action == "jab"
            transition_seeded = world.players[0].previous == sprint_entry
            root_preserved = absf(world.root_x(0) - sprint_root) < 0.001
            sprint_modifier_retained = bool(world.sprints[0])

        if frame > M_SPRINT_TICKS and frame <= M_SPRINT_TICKS + 8:
            for channel in ["chest", "head", "shoulder_near", "elbow_near", "shoulder_far", "elbow_far"]:
                transition_delta = maxf(
                    transition_delta,
                    absf(wrapf(
                        float(world.players[0].pose.angles[channel]) - float(sprint_entry.angles[channel]),
                        -180.0, 180.0
                    ))
                )

        if contact.is_empty():
            var found: Dictionary = contact_for(world, 0, "jab")
            if not found.is_empty():
                contact = found
                contact_frame = frame
                target_grounded_before_contact = target_grounded_before_step

        if world.freeze > 0:
            hitstop_frames += 1

        if capture:
            var saved: Dictionary = save_frame(view, world, folder, frame)
            check(bool(saved.get("ok", false)), "native PNG M jab frame " + str(frame))
            if bool(saved.get("ok", false)):
                frames_written += 1
                render_samples.append(float(saved.render_us))
                png_samples.append(float(saved.png_us))

        if end_frame >= 0 and frame >= end_frame:
            break
        if end_frame < 0 and contact_frame >= 0 and frame >= contact_frame + POST_LANDING_FRAMES:
            max_frame = frame
            break

    var hit_count: int = contact_count_for(world, 0, "jab")
    var ok: bool = (
        not world.authored_signature.is_empty()
        and action_started
        and transition_seeded
        and root_preserved
        and sprint_modifier_retained
        and transition_delta > 1.0
        and peak_sprint_speed >= 120.0
        and not contact.is_empty()
        and str(contact.get("result", "")) == "hit"
        and str(contact.get("anchor", "")) == "hand_near"
        and target_grounded_before_contact
        and hit_count == 1
        and int(world.actors[1].hp) == 92
        and hitstop_frames > 0
        and max_frame >= contact_frame + POST_LANDING_FRAMES
        and (not capture or frames_written == max_frame + 1)
    )

    return {
        "ok": ok,
        "source": Asset.DIR + "jab.json",
        "authored_signature": world.authored_signature,
        "sprint_ticks": M_SPRINT_TICKS,
        "sprint_peak_speed": peak_sprint_speed,
        "action_start_frame": M_SPRINT_TICKS,
        "action_started": action_started,
        "transition_seeded_from_sprint_pose": transition_seeded,
        "transition_root_preserved": root_preserved,
        "sprint_modifier_retained": sprint_modifier_retained,
        "transition_delta_deg": transition_delta,
        "target_grounded_at_marker": target_grounded_before_contact,
        "contact": contact,
        "contact_frame": contact_frame,
        "contact_count": hit_count,
        "target_hp": int(world.actors[1].hp),
        "hitstop_frames": hitstop_frames,
        "last_frame": max_frame,
        "frames": frames_written,
        "expected_frames": max_frame + 1 if max_frame >= 0 else 0,
        "metrics": metric_bundle(sim_samples, render_samples, png_samples),
        "render_read_only": true
    }

func wide_arena_trace(capture: bool, folder: String = "") -> Dictionary:
    var world = make_world(WIDE_GAP)
    var view = make_view()
    if capture:
        DirAccess.make_dir_recursive_absolute(folder)

    var wide_frame: int = -1
    var close_frame: int = -1
    var max_gap: float = 0.0
    var min_gap: float = INF
    var max_speed: Array[float] = [0.0, 0.0]
    var frames_written: int = 0
    var total_frames: int = WIDE_OUT_TICKS + WIDE_IN_TICKS
    var sim_samples: Array[float] = []
    var render_samples: Array[float] = []
    var png_samples: Array[float] = []

    for frame in range(total_frames):
        var outward: bool = frame < WIDE_OUT_TICKS
        var command: Dictionary = {"sprint": true}
        if outward:
            command.back = true
        else:
            command.forward = true

        var sim_start: int = Time.get_ticks_usec()
        world.step(command, command.duplicate(true))
        var sim_us: int = Time.get_ticks_usec() - sim_start
        if capture:
            sim_samples.append(float(sim_us))
        for slot in 2:
            max_speed[slot] = maxf(max_speed[slot], absf(float(world.walkers[slot].ground_speed)))

        if capture:
            var saved: Dictionary = save_frame(view, world, folder, frame)
            check(bool(saved.get("ok", false)), "native PNG wide arena frame " + str(frame))
            if bool(saved.get("ok", false)):
                frames_written += 1
                render_samples.append(float(saved.render_us))
                png_samples.append(float(saved.png_us))
        else:
            view.camera(world)

        var gap: float = absf(world.root_x(1) - world.root_x(0))
        max_gap = maxf(max_gap, gap)
        min_gap = minf(min_gap, gap)

        if view.camera_zoomed and wide_frame < 0:
            wide_frame = frame
        elif wide_frame >= 0 and not view.camera_zoomed and close_frame < 0:
            close_frame = frame

    var final_gap: float = absf(world.root_x(1) - world.root_x(0))
    var ok: bool = (
        wide_frame >= 0
        and close_frame > wide_frame
        and max_gap > 350.0
        and final_gap < 310.0
        and max_speed[0] >= 120.0
        and max_speed[1] >= 120.0
        and min_gap >= float(world.PUSH_GAP) - 0.001
        and view.density == 2
        and (not capture or frames_written == total_frames)
    )

    return {
        "ok": ok,
        "initial_gap": WIDE_GAP,
        "max_gap": max_gap,
        "min_gap": min_gap,
        "final_gap": final_gap,
        "max_sprint_speed": max_speed,
        "outward_frames": WIDE_OUT_TICKS,
        "inward_frames": WIDE_IN_TICKS,
        "wide_camera_frame": wide_frame,
        "close_camera_frame": close_frame,
        "wide_density": 1,
        "close_density": 2,
        "frames": frames_written,
        "expected_frames": total_frames,
        "metrics": metric_bundle(sim_samples, render_samples, png_samples),
        "render_read_only": true
    }

func write_manifest() -> void:
    var manifest: Dictionary = {
        "suite": "Unified Combat Lab 0.10f targeted native capture",
        "fps": FPS,
        "resolution": [View.WIDTH, 420],
        "frame_pattern": FRAME_PATTERN,
        "renderer": "View.render(World)",
        "world": "res://lab/unified_motion/spatial_world.gd",
        "command_map": "res://lab/combat_study_006/control.gd",
        "view": "res://lab/unified_010/view.gd",
        "native_required": ["PixelFXBodyRaster", "PixelFXAuraRaster"],
        "native_classes_available": {
            "PixelFXBodyRaster": ClassDB.class_exists("PixelFXBodyRaster"),
            "PixelFXAuraRaster": ClassDB.class_exists("PixelFXAuraRaster")
        },
        "workspace_provenance": "workspace.cmd test unified-010 unified_010f_capture --native --output writes revision.json, native.json and result.json",
        "runner_provenance_files": ["revision.json", "native.json", "result.json"],
        "benchmark": false,
        "timing_scope": "Per-frame simulation, CPU render and PNG write measured independently; save/restore and rollback are measured by unified_performance",
        "ffmpeg": false,
        "scenarios": results,
        "failures": failures
    }
    var file := FileAccess.open(output_dir.path_join("capture-manifest.json"), FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(manifest, "\t"))
        file.flush()
        file.close()
    else:
        failures.append("capture manifest write failed")

func run() -> void:
    var args: PackedStringArray = OS.get_cmdline_user_args()
    if args.is_empty():
        print("FAIL missing workspace --output directory")
        quit(1)
        return
    output_dir = str(args[0])
    DirAccess.make_dir_recursive_absolute(output_dir)

    if not native_ready():
        check(false, "PixelFX native classes unavailable; invoke workspace test with --native")
        write_manifest()
        print("UNIFIED_010F_CAPTURE ", JSON.stringify({"failures": failures}))
        quit(1)
        return

    for slot in 2:
        var preflight: Dictionary = air_trace(slot, false)
        check(bool(preflight.get("ok", false)), "air_cross grounded hit / hitstop / landing slot " + str(slot))
        results["air_cross_p%d" % (slot + 1)] = preflight
        if not bool(preflight.get("ok", false)):
            continue
        var folder: String = output_dir.path_join("air_cross_p%d" % (slot + 1))
        var captured: Dictionary = air_trace(slot, true, int(preflight.last_frame), folder)
        check(bool(captured.get("ok", false)), "air_cross native capture slot " + str(slot))
        check(int(captured.get("contact_frame", -1)) == int(preflight.contact_frame), "air_cross deterministic contact slot " + str(slot))
        check(int(captured.get("landing_frame", -1)) == int(preflight.landing_frame), "air_cross deterministic landing slot " + str(slot))
        results["air_cross_p%d" % (slot + 1)] = captured

    var m_preflight: Dictionary = m_jab_trace(false)
    check(bool(m_preflight.get("ok", false)), "sprint-seeded authored M jab hit / hitstop")
    results["m_jab_sprint"] = m_preflight
    if bool(m_preflight.get("ok", false)):
        var m_folder: String = output_dir.path_join("m_jab_sprint")
        var m_captured: Dictionary = m_jab_trace(true, int(m_preflight.last_frame), m_folder)
        check(bool(m_captured.get("ok", false)), "M jab native capture")
        check(int(m_captured.get("contact_frame", -1)) == int(m_preflight.contact_frame), "M jab deterministic contact")
        results["m_jab_sprint"] = m_captured

    var wide_preflight: Dictionary = wide_arena_trace(false)
    check(bool(wide_preflight.get("ok", false)), "wide arena sprint / camera zoom hysteresis")
    results["wide_arena_sprint_camera"] = wide_preflight
    if bool(wide_preflight.get("ok", false)):
        var wide_folder: String = output_dir.path_join("wide_arena_sprint_camera")
        var wide_captured: Dictionary = wide_arena_trace(true, wide_folder)
        check(bool(wide_captured.get("ok", false)), "wide arena native capture")
        results["wide_arena_sprint_camera"] = wide_captured

    write_manifest()
    print("UNIFIED_010F_CAPTURE ", JSON.stringify({"results": results, "failures": failures}))
    quit(0 if failures.is_empty() else 1)
