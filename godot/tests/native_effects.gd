extends SceneTree
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const RUNTIME=preload("res://addons/pixelfx/native/runtime.gd")
const SURFACE=preload("res://addons/pixelfx/native/surface.gd")
const SCRIPTS={
	"sword_slash":preload("res://addons/pixelfx/effects/sword_slash.gd"),
	"blunt_hit":preload("res://addons/pixelfx/effects/blunt_hit.gd"),
	"arcane_beam":preload("res://addons/pixelfx/effects/arcane_beam.gd"),
	"crit_hit":preload("res://addons/pixelfx/effects/crit_hit.gd"),
	"frost_nova":preload("res://addons/pixelfx/effects/frost_nova.gd"),
	"small_explosion":preload("res://addons/pixelfx/effects/small_explosion.gd"),
	"big_explosion":preload("res://addons/pixelfx/effects/big_explosion.gd")}
const FIX="res://tests/fixtures/native_effects/"
var failures: int=0

func _initialize() -> void:
	call_deferred("_run")

func _p95(values: Array[float]) -> float:
	values.sort()
	return values[mini(values.size()-1,int(floor(values.size()*0.95)))]

func _run() -> void:
	var args: PackedStringArray=OS.get_cmdline_user_args()
	var cpp: bool=args.has("--cpp")
	var capture: bool=args.has("--capture")
	var manifest: Variant=JSON.parse_string(FileAccess.get_file_as_string(FIX+"manifest.json"))
	if not manifest is Dictionary:
		push_error("Missing independent original fixture manifest")
		quit(1)
		return
	var out: String=ProjectSettings.globalize_path("res://../reports/native-effects")
	DirAccess.make_dir_recursive_absolute(out)
	var results: Array=[]
	for c in manifest.cases:
		var script: GDScript=SCRIPTS[c.name]
		if not script.can_instantiate():
			push_error("Cannot instantiate "+str(c.name))
			quit(1)
			return
		var fx=RUNTIME.new(script.META,func(o): return script.new(o),c.options)
		if cpp and not fx.impl.enable_acceleration():
			push_error("Missing C++ backend: "+str(c.key))
			quit(1)
			return
		var compare_backends: bool=cpp and args.has("--compare-backends")
		var fx_gd=null
		var p_gd=null
		if compare_backends:
			fx_gd=RUNTIME.new(script.META,func(o): return script.new(o),c.options)
			p_gd=PAINTER.new(int(c.size[0]),int(c.size[1]))
		var w: int=int(c.size[0])
		var h: int=int(c.size[1])
		var stride: int=w*h*4
		var frames: int=int(c.frames)
		var gold: PackedByteArray=FileAccess.get_file_as_bytes(FIX+c.key+".bin")
		if gold.size()!=frames*stride*2:
			push_error("Invalid fixture length: "+str(c.key))
			quit(1)
			return
		var p=PAINTER.new(w,h)
		var render_ms: Array[float]=[]
		var update_ms: Array[float]=[]
		var clear_ms: Array[float]=[]
		var bytes_ms: Array[float]=[]
		var present_ms: Array[float]=[]
		var save_ms: Array[float]=[]
		var color_diff: int=0
		var light_diff: int=0
		var diff: int=0
		var diff_frames: int=0
		var max_frame_diff: int=0
		var hard_diff: int=0
		var max_rgb_delta: int=0
		var backend_diff: int=0
		var backend_hard_diff: int=0
		var backend_max_rgb_delta: int=0
		var vp: SubViewport
		var left
		var right
		var frame_dir: String=out.path_join(c.key)
		var visual: bool=capture and (c.variant=="default" or (c.variant=="transformed" and c.name in ["frost_nova","small_explosion","big_explosion"]))
		if visual:
			DirAccess.make_dir_recursive_absolute(frame_dir)
			vp=SubViewport.new()
			vp.size=Vector2i(w*2+4,h)
			vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			root.add_child(vp)
			var bg:=ColorRect.new()
			bg.size=Vector2(vp.size)
			bg.color=Color8(18,24,36)
			vp.add_child(bg)
			left=SURFACE.new()
			right=SURFACE.new()
			vp.add_child(left)
			vp.add_child(right)
			left.configure(w,h)
			right.configure(w,h)
			right.position.x=w+4
		for i in range(frames):
			var t: int=Time.get_ticks_usec()
			p.clear()
			clear_ms.append((Time.get_ticks_usec()-t)/1000.0)
			t=Time.get_ticks_usec()
			fx.draw(p)
			render_ms.append((Time.get_ticks_usec()-t)/1000.0)
			t=Time.get_ticks_usec()
			var col: PackedByteArray=p.rgba_bytes()
			var light: PackedByteArray=p.rgba_bytes(true)
			bytes_ms.append((Time.get_ticks_usec()-t)/1000.0)
			if compare_backends:
				p_gd.clear()
				fx_gd.draw(p_gd)
				var gd_col: PackedByteArray=p_gd.rgba_bytes()
				var gd_light: PackedByteArray=p_gd.rgba_bytes(true)
				for j in range(0,stride,4) if col!=gd_col or light!=gd_light else []:
					if col.decode_u32(j)!=gd_col.decode_u32(j):
						backend_diff+=1
						var rgb_delta: int=0
						for k in range(3):
							rgb_delta=maxi(rgb_delta,absi(int(col[j+k])-int(gd_col[j+k])))
						backend_max_rgb_delta=maxi(backend_max_rgb_delta,rgb_delta)
						if rgb_delta>1 or col[j+3]!=gd_col[j+3]:
							backend_hard_diff+=1
					if light.decode_u32(j)!=gd_light.decode_u32(j):
						backend_diff+=1
						backend_hard_diff+=1
			var base: int=i*stride*2
			var ec: PackedByteArray=gold.slice(base,base+stride)
			var el: PackedByteArray=gold.slice(base+stride,base+stride*2)
			if col!=ec or light!=el:
				diff_frames+=1
				var frame_diff: int=0
				for j in range(0,stride,4):
					if args.has("--diagnose"):
						if col.decode_u32(j)!=ec.decode_u32(j):
							print("COLOR ",c.key," ",i," x=",int(j/4)%w," y=",int(j/4/w)," ",col.decode_u32(j)," / ",ec.decode_u32(j))
						if light.decode_u32(j)!=el.decode_u32(j):
							print("LIGHT ",c.key," ",i," x=",int(j/4)%w," y=",int(j/4/w)," ",light.decode_u32(j)," / ",el.decode_u32(j))
					var cd: bool=col.decode_u32(j)!=ec.decode_u32(j)
					var ld: bool=light.decode_u32(j)!=el.decode_u32(j)
					frame_diff+=int(cd)+int(ld)
					color_diff+=int(cd)
					light_diff+=int(ld)
					if cd:
						var rgb_delta: int=0
						for k in range(3):
							rgb_delta=maxi(rgb_delta,absi(int(col[j+k])-int(ec[j+k])))
						max_rgb_delta=maxi(max_rgb_delta,rgb_delta)
						if rgb_delta>1 or col[j+3]!=ec[j+3]:
							hard_diff+=1
					if ld:
						hard_diff+=1
				diff+=frame_diff
				max_frame_diff=maxi(max_frame_diff,frame_diff)
				print(c.key," frame ",i," packed differences ",frame_diff)
			if visual:
				left.painter.color=ec.to_int32_array()
				left.painter.light=el.to_int32_array()
				right.painter.color=col.to_int32_array()
				right.painter.light=light.to_int32_array()
				t=Time.get_ticks_usec()
				left.present()
				right.present()
				present_ms.append((Time.get_ticks_usec()-t)/1000.0)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var got: Image=vp.get_texture().get_image()
				t=Time.get_ticks_usec()
				if got.save_png(frame_dir.path_join("%04d.png"%i))!=OK:
					failures+=1
				save_ms.append((Time.get_ticks_usec()-t)/1000.0)
			t=Time.get_ticks_usec()
			fx.update(1.0/float(c.fps))
			update_ms.append((Time.get_ticks_usec()-t)/1000.0)
			if compare_backends:
				fx_gd.update(1.0/float(c.fps))
		if visual:
			vp.queue_free()
		var calls: int=fx.impl.batch.accelerated_calls
		var rejected: int=fx.impl.batch.rejected_calls
		var lobe_commands: int=fx.impl.batch.lobe_commands
		var back_slots: int=0
		var front_slots: int=0
		var max_back_slots: int=0
		var max_front_slots: int=0
		var total_back_slots: int=0
		var total_front_slots: int=0
		var particle_peak: int=0
		var particle_capacity: int=0
		var particle_capacity_drops: int=0
		var particle_system=fx.impl.get("particles")
		if particle_system!=null:
			particle_peak=int(particle_system.peak_count)
			particle_capacity=int(particle_system.capacity)
			particle_capacity_drops=int(particle_system.capacity_drops)
		if fx.impl.get("last_back_slots")!=null:
			back_slots=int(fx.impl.get("last_back_slots"))
		if fx.impl.get("last_front_slots")!=null:
			front_slots=int(fx.impl.get("last_front_slots"))
		if fx.impl.get("max_back_slots")!=null:
			max_back_slots=int(fx.impl.get("max_back_slots"))
		if fx.impl.get("max_front_slots")!=null:
			max_front_slots=int(fx.impl.get("max_front_slots"))
		if fx.impl.get("total_back_slots")!=null:
			total_back_slots=int(fx.impl.get("total_back_slots"))
		if fx.impl.get("total_front_slots")!=null:
			total_front_slots=int(fx.impl.get("total_front_slots"))
		var row: Dictionary={"case":c.key,"frames":frames,"different_frames":diff_frames,"different_packed_pixels":diff,
			"max_frame_packed_differences":max_frame_diff,
			"hard_differences":hard_diff,"max_rgb_delta":max_rgb_delta,"backend_differences":backend_diff,
			"backend_hard_differences":backend_hard_diff,"backend_max_rgb_delta":backend_max_rgb_delta,"render_p95_ms":_p95(render_ms),
			"update_p95_ms":_p95(update_ms),"cpp":cpp,"calls":calls,"rejected":rejected,"lobe_commands":lobe_commands,
			"color_differences":color_diff,"light_differences":light_diff,
			"clear_p95_ms":_p95(clear_ms),"rgba_conversion_p95_ms":_p95(bytes_ms),
			"two_surface_present_p95_ms":_p95(present_ms) if visual else null,
			"png_save_p95_ms":_p95(save_ms) if visual else null,
			"back_command_slots":back_slots,"front_command_slots":front_slots,
			"max_back_command_slots":max_back_slots,"max_front_command_slots":max_front_slots,
			"avg_back_command_slots":float(total_back_slots)/maxi(1,frames),
			"avg_front_command_slots":float(total_front_slots)/maxi(1,frames),
			"particle_peak_count":particle_peak,"particle_capacity":particle_capacity,
			"particle_capacity_drops":particle_capacity_drops}
		results.append(row)
		print(JSON.stringify(row))
		# Measured Original/V8 vs Godot RGB-only drift on both Linux and
		# Windows: legacy effect budgets from 5af3221; Big Explosion from
		# 11b3889. Blunt <=18, Beam <=13, Frost <=371,
		# Small Explosion <=9 and Big Explosion <=23 pixels per complete
		# sequence. Every such
		# pixel has max RGB delta 1; alpha and Light are exact. These are
		# explicit regression budgets, not claims of exact pixel parity.
		# Per-frame caps prevent the total budget hiding a concentrated
		# bad frame. --strict removes all cross-runtime allowances.
		var allowed: int=0
		var frame_allowed: int=0
		if not args.has("--strict"):
			if c.name in ["arcane_beam","blunt_hit"]:
				allowed=32
				frame_allowed=8
			elif c.name=="frost_nova":
				allowed=400
				frame_allowed=48
			elif c.name=="small_explosion":
				allowed=12
				frame_allowed=6
			elif c.name=="big_explosion":
				allowed=32
				frame_allowed=8
		# Same-engine GDScript/C++ parity is strict even where the original
		# V8-to-Godot reference allows a bounded one-channel rounding window.
		var backend_allowed: int=0
		if hard_diff>0 or diff>allowed or max_frame_diff>frame_allowed or (compare_backends and (backend_hard_diff>0 or backend_diff>backend_allowed)) or (cpp and (calls<=0 or rejected>0)):
			failures+=1
		if c.name=="big_explosion" and (particle_capacity!=4096 or particle_peak<=0 or particle_capacity_drops!=0 or (cpp and lobe_commands<=0)):
			push_error("Big Explosion invariant failed: peak="+str(particle_peak)+" capacity="+str(particle_capacity)+" drops="+str(particle_capacity_drops)+" lobe_commands="+str(lobe_commands))
			failures+=1
	var f:=FileAccess.open(out.path_join("metrics_"+("cpp" if cpp else "gd")+("_capture" if capture else "")+".json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"upstream":manifest.upstream,"cases":results}, "\t"))
	quit(1 if failures>0 else 0)
