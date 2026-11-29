extends SceneTree
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const RUNTIME=preload("res://addons/pixelfx/native/runtime.gd")
const SURFACE=preload("res://addons/pixelfx/native/surface.gd")
const SCRIPTS={
	"sword_slash":preload("res://addons/pixelfx/effects/sword_slash.gd"),
	"blunt_hit":preload("res://addons/pixelfx/effects/blunt_hit.gd"),
	"arcane_beam":preload("res://addons/pixelfx/effects/arcane_beam.gd"),
	"crit_hit":preload("res://addons/pixelfx/effects/crit_hit.gd")}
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
		var diff: int=0
		var diff_frames: int=0
		var hard_diff: int=0
		var max_rgb_delta: int=0
		var backend_diff: int=0
		var backend_hard_diff: int=0
		var backend_max_rgb_delta: int=0
		var vp: SubViewport
		var left
		var right
		var frame_dir: String=out.path_join(c.key)
		var visual: bool=capture and c.variant=="default"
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
			p.clear()
			var t: int=Time.get_ticks_usec()
			fx.draw(p)
			render_ms.append((Time.get_ticks_usec()-t)/1000.0)
			var col: PackedByteArray=p.rgba_bytes()
			var light: PackedByteArray=p.rgba_bytes(true)
			if compare_backends:
				p_gd.clear()
				fx_gd.draw(p_gd)
				var gd_col: PackedByteArray=p_gd.rgba_bytes()
				var gd_light: PackedByteArray=p_gd.rgba_bytes(true)
				for j in range(0,stride,4):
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
				print(c.key," frame ",i," packed differences ",frame_diff)
			if visual:
				left.painter.color=ec.to_int32_array()
				left.painter.light=el.to_int32_array()
				right.painter.color=col.to_int32_array()
				right.painter.light=light.to_int32_array()
				left.present()
				right.present()
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var got: Image=vp.get_texture().get_image()
				if got.save_png(frame_dir.path_join("%04d.png"%i))!=OK:
					failures+=1
			t=Time.get_ticks_usec()
			fx.update(1.0/float(c.fps))
			update_ms.append((Time.get_ticks_usec()-t)/1000.0)
			if compare_backends:
				fx_gd.update(1.0/float(c.fps))
		if visual:
			vp.queue_free()
		var calls: int=fx.impl.batch.accelerated_calls
		var rejected: int=fx.impl.batch.rejected_calls
		var row: Dictionary={"case":c.key,"frames":frames,"different_frames":diff_frames,"different_packed_pixels":diff,
			"hard_differences":hard_diff,"max_rgb_delta":max_rgb_delta,"backend_differences":backend_diff,
			"backend_hard_differences":backend_hard_diff,"backend_max_rgb_delta":backend_max_rgb_delta,"render_p95_ms":_p95(render_ms),
			"update_p95_ms":_p95(update_ms),"cpp":cpp,"calls":calls,"rejected":rejected}
		results.append(row)
		print(JSON.stringify(row))
		# V8 and Godot/libm can differ at a truncation boundary during
		# repeated true-alpha blending of equal RGB values. Linux CI
		# observed 18/13 one-unit RGB differences in Blunt; Beam 13.
		# Strict remains available. No alpha or light changes allowed.
		var allowed: int=32 if c.name in ["arcane_beam","blunt_hit"] and not args.has("--strict") else 0
		# Same-engine GDScript/C++ parity is strict even where the original
		# V8-to-Godot reference allows a bounded one-channel rounding window.
		var backend_allowed: int=0
		if hard_diff>0 or diff>allowed or (compare_backends and (backend_hard_diff>0 or backend_diff>backend_allowed)) or (cpp and (calls<=0 or rejected>0)):
			failures+=1
	var f:=FileAccess.open(out.path_join("metrics_"+("cpp" if cpp else "gd")+".json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"upstream":manifest.upstream,"cases":results}, "\t"))
	quit(1 if failures>0 else 0)
