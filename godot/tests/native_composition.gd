extends SceneTree
const COMPOSER=preload("res://addons/pixelfx/native/composer.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const SURFACE=preload("res://addons/pixelfx/native/surface.gd")
const FROST=preload("res://addons/pixelfx/effects/frost_nova.gd")
const EXPLOSION=preload("res://addons/pixelfx/effects/small_explosion.gd")
const CRIT=preload("res://addons/pixelfx/effects/crit_hit.gd")
const BIG=preload("res://addons/pixelfx/effects/big_explosion.gd")
const ORIGINAL_SUBMODULE_SHA="5294518ce7c72e48b6100a744596e0acf57f2826"
const CAPTURE_TICKS=[0,24,48,72,96]

func _initialize() -> void:
	call_deferred("_run")

func _make(c) -> Array:
	return [
		c.create(FROST,{"x":135,"y":195,"seed":4}),
		c.create(FROST,{"x":235,"y":195,"seed":37,"flip":true,"angle":0.11}),
		c.create(EXPLOSION,{"x":185,"y":195,"seed":7,"size":0.75}),
		c.create(CRIT,{"x":185,"y":155,"seed":19}),
		c.create(BIG,{"x":185,"y":195,"seed":11})
	]

func _actor(p) -> void:
	p.place(135,195)
	p.circle(0,-24,12,0xff665544)
	p.place(235,195,true)
	p.circle(0,-24,12,0xff446677)

func _p95(a: Array[float]) -> float:
	a.sort()
	return a[mini(a.size()-1,int(floor(a.size()*0.95)))]

func _run() -> void:
	var args: PackedStringArray=OS.get_cmdline_user_args()
	var cpp: bool=args.has("--cpp")
	var capture: bool=args.has("--capture")
	if capture and not cpp:
		push_error("Mixed composition capture requires the C++ backend")
		quit(1)
		return
	var native_commit: String=OS.get_environment("GITHUB_SHA")
	var original_commit: String=OS.get_environment("ORIGINAL_SUBMODULE_SHA")
	var capture_dir: String=ProjectSettings.globalize_path("res://../reports/native-effects/mixed_composition")
	var capture_viewport: SubViewport
	var capture_left
	var capture_right
	var capture_frames: Array=[]
	if capture:
		if native_commit.is_empty() or original_commit!=ORIGINAL_SUBMODULE_SHA:
			push_error("Mixed capture provenance is missing or Original submodule SHA is not locked")
			quit(1)
			return
		if DirAccess.dir_exists_absolute(capture_dir):
			push_error("Refusing to overwrite an existing mixed composition capture directory")
			quit(1)
			return
		if DirAccess.make_dir_recursive_absolute(capture_dir)!=OK:
			push_error("Unable to create mixed composition capture directory")
			quit(1)
			return
		capture_viewport=SubViewport.new()
		capture_viewport.size=Vector2i(772,240)
		capture_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		get_root().add_child(capture_viewport)
		var background:=ColorRect.new()
		background.size=Vector2(772,240)
		background.color=Color8(18,24,36)
		capture_viewport.add_child(background)
		capture_left=SURFACE.new()
		capture_right=SURFACE.new()
		capture_viewport.add_child(capture_left)
		capture_viewport.add_child(capture_right)
		capture_left.configure(384,240)
		capture_right.configure(384,240)
		capture_right.position.x=388
	var c=COMPOSER.new()
	if cpp and not c.enable_acceleration():
		push_error("Missing C++ composition backend")
		quit(1)
		return
	var ref=COMPOSER.new()
	var live: Array=_make(c)
	var oracle: Array=_make(ref)
	var p=PAINTER.new(384,240)
	var q=PAINTER.new(384,240)
	var draw_ms: Array[float]=[]
	var sim_ms: Array[float]=[]
	var clear_ms: Array[float]=[]
	var convert_ms: Array[float]=[]
	var failures: int=0
	# A host-owned mock combat snapshot: presentation receives values, not
	# this mutable dictionary. This test does not claim to test Combat Lab.
	var snapshot: Dictionary={"tick":0,"hp":[100,100],"fighters":[[135,195],[235,195]]}
	for tick in range(97):
		snapshot.tick=tick
		var before: int=hash(snapshot)
		var time0: int=Time.get_ticks_usec()
		p.clear()
		clear_ms.append((Time.get_ticks_usec()-time0)/1000.0)
		time0=Time.get_ticks_usec()
		c.draw(p,live,Callable(self,"_actor"))
		draw_ms.append((Time.get_ticks_usec()-time0)/1000.0)
		time0=Time.get_ticks_usec()
		var pixels: PackedByteArray=p.rgba_bytes()
		var light: PackedByteArray=p.rgba_bytes(true)
		convert_ms.append((Time.get_ticks_usec()-time0)/1000.0)
		if tick%8==0:
			q.clear()
			ref.draw(q,oracle,Callable(self,"_actor"))
			if p.color!=q.color or p.light!=q.light:
				push_error("Mixed layer/backend parity at tick "+str(tick))
				failures+=1
			p.clear()
			c.draw(p,live,Callable(self,"_actor"))
			if p.rgba_bytes()!=pixels or p.rgba_bytes(true)!=light:
				push_error("Repeated render changed pixels at tick "+str(tick))
				failures+=1
		if hash(snapshot)!=before:
			failures+=1
		if capture and CAPTURE_TICKS.has(tick):
			# Capture only ticks already rendered by the GDScript oracle above.
			capture_left.painter.color=q.color.duplicate()
			capture_left.painter.light=q.light.duplicate()
			capture_right.painter.color=p.color.duplicate()
			capture_right.painter.light=p.light.duplicate()
			capture_left.present()
			capture_right.present()
			await RenderingServer.frame_post_draw
			var capture_image: Image=capture_viewport.get_texture().get_image()
			var capture_name: String="%04d.png" % capture_frames.size()
			if capture_image.is_empty() or capture_image.get_width()!=772 or capture_image.get_height()!=240:
				push_error("Mixed composition SubViewport readback returned an invalid image at tick "+str(tick))
				failures+=1
			else:
				var save_error: Error=capture_image.save_png(capture_dir.path_join(capture_name))
				if save_error!=OK:
					push_error("Unable to save mixed composition capture "+capture_name)
					failures+=1
				else:
					capture_frames.append({"index":capture_frames.size(),"tick":tick,"file":capture_name,"width":772,"height":240})
		time0=Time.get_ticks_usec()
		for fx in live:
			fx.update(1.0/60.0)
		sim_ms.append((Time.get_ticks_usec()-time0)/1000.0)
		for fx in oracle:
			fx.update(1.0/60.0)
		# Both independently seeded copies follow the same changing socket.
		if tick==48:
			live[1].set_placement(225,195,false,-0.11)
			oracle[1].set_placement(225,195,false,-0.11)
	if cpp and (c.batch.accelerated_groups<=c.batch.accelerated_calls or c.batch.rejected_calls!=0 or c.batch.lobe_commands<=0 or c.batch.elliptical_glow_commands<=0):
		failures+=1
	# Rebuild presentation from event seeds and replay fixed ticks; compare
	# the rebuilt state against the independently advanced oracle.
	var rebuilt: Array=_make(c)
	for tick in range(97):
		for fx in rebuilt:
			fx.update(1.0/60.0)
		if tick==48:
			rebuilt[1].set_placement(225,195,false,-0.11)
	p.clear()
	q.clear()
	c.draw(p,rebuilt,Callable(self,"_actor"))
	ref.draw(q,oracle,Callable(self,"_actor"))
	if p.color!=q.color or p.light!=q.light:
		failures+=1
	var row: Dictionary={"cpp":cpp,"ticks":97,"effects":5,"draw_p95_ms":_p95(draw_ms),"simulation_p95_ms":_p95(sim_ms),"clear_p95_ms":_p95(clear_ms),"rgba_conversion_p95_ms":_p95(convert_ms),"calls":c.batch.accelerated_calls,"groups":c.batch.accelerated_groups,"rejected":c.batch.rejected_calls,"lobe_commands":c.batch.lobe_commands,"elliptical_glow_commands":c.batch.elliptical_glow_commands,"capture_frames":capture_frames.size(),"failures":failures}
	if capture:
		var manifest: Dictionary={
			"schema":1,
			"scene":"native_mixed_composition",
			"native_repo_commit":native_commit,
			"original_submodule_commit":original_commit,
			"left_backend":"Native GDScript oracle Composer",
			"right_backend":"Native C++ Composer",
			"source_size":[384,240],
			"capture_size":[772,240],
			"tick_rate":60,
			"total_ticks":97,
			"capture_ticks":CAPTURE_TICKS,
			"effects":[
				{"id":"frost_nova","seed":4,"placement":[135,195]},
				{"id":"frost_nova","seed":37,"placement":[235,195],"flip":true,"angle":0.11,"placement_update_after_draw_tick":48,"updated_placement":[225,195,false,-0.11]},
				{"id":"small_explosion","seed":7,"placement":[185,195],"size":0.75},
				{"id":"crit_hit","seed":19,"placement":[185,155]},
				{"id":"big_explosion","seed":11,"placement":[185,195]}
			],
			"host_actor_callback":[{"x":135,"y":195,"radius":12,"color":"0xff665544"},{"x":235,"y":195,"radius":12,"color":"0xff446677","flip":true}],
			"composer_order":["all backs","flush","host actor callback","all fronts","flush"],
			"combat_snapshot":"mock host snapshot only; not a Combat rollback test",
			"captures":capture_frames
		}
		var manifest_file:=FileAccess.open(capture_dir.path_join("manifest.json"),FileAccess.WRITE)
		if manifest_file==null:
			push_error("Unable to write mixed composition capture manifest")
			failures+=1
		else:
			manifest_file.store_string(JSON.stringify(manifest,"  "))
			manifest_file.close()
		row["capture_manifest"]="reports/native-effects/mixed_composition/manifest.json"
		if capture_viewport!=null:
			capture_viewport.queue_free()
		row["failures"]=failures
	print(JSON.stringify(row))
	var out: String=ProjectSettings.globalize_path("res://../reports/native-effects")
	DirAccess.make_dir_recursive_absolute(out)
	var f:=FileAccess.open(out.path_join("mixed_"+("cpp" if cpp else "gd")+".json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(row,"  "))
	quit(0 if failures==0 else 1)
