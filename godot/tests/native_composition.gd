extends SceneTree
const COMPOSER=preload("res://addons/pixelfx/native/composer.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const FROST=preload("res://addons/pixelfx/effects/frost_nova.gd")
const EXPLOSION=preload("res://addons/pixelfx/effects/small_explosion.gd")
const CRIT=preload("res://addons/pixelfx/effects/crit_hit.gd")
const BIG=preload("res://addons/pixelfx/effects/big_explosion.gd")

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
	var cpp: bool=OS.get_cmdline_user_args().has("--cpp")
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
	var row: Dictionary={"cpp":cpp,"ticks":97,"effects":5,"draw_p95_ms":_p95(draw_ms),"simulation_p95_ms":_p95(sim_ms),"clear_p95_ms":_p95(clear_ms),"rgba_conversion_p95_ms":_p95(convert_ms),"calls":c.batch.accelerated_calls,"groups":c.batch.accelerated_groups,"rejected":c.batch.rejected_calls,"lobe_commands":c.batch.lobe_commands,"elliptical_glow_commands":c.batch.elliptical_glow_commands,"failures":failures}
	print(JSON.stringify(row))
	var out: String=ProjectSettings.globalize_path("res://../reports/native-effects")
	DirAccess.make_dir_recursive_absolute(out)
	var f:=FileAccess.open(out.path_join("mixed_"+("cpp" if cpp else "gd")+".json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(row,"  "))
	quit(0 if failures==0 else 1)
