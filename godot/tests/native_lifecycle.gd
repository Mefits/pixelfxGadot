extends SceneTree
## Source-level contract fixture for the Native registry/Runtime/Composer seam.
## The host snapshot below is deliberately a mock; this is not Combat proof.
const REGISTRY=preload("res://addons/pixelfx/native/registry.gd")
const COMPOSER=preload("res://addons/pixelfx/native/composer.gd")
const PAINTER=preload("res://addons/pixelfx/native/painter.gd")
const BIG_SHAPES=preload("res://addons/pixelfx/native/big_explosion_shapes.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const EXPECTED_IDS=[
	"arcane/arcane-beam","explosions/big-explosion","explosions/small-explosion",
	"ice/frost-nova","impacts/blunt-hit","impacts/crit-hit","melee/sword-slash"
]

var failures: int=0
var actor_calls: int=0
var actor_saw_back: bool=false
var column_draw_xs: Array[float]=[]

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool,label: String) -> void:
	if not ok:
		push_error("Native lifecycle contract: "+label)
		failures+=1

func _new(c,id: String,seed_value: int,x: float=256.0) -> Variant:
	return REGISTRY.create(c,id,{"seed":seed_value,"x":x,"y":320.0})

func _render(c,effects: Array,p) -> void:
	p.clear()
	c.draw(p,effects)

func _actor_snapshot(p,event: Dictionary) -> void:
	actor_calls+=1
	for pixel in p.color:
		if pixel!=0:
			actor_saw_back=true
			break
	p.place(float(event.socket.x),float(event.socket.y))
	p.dot(0,0,0xff12ab34)

func _record_column_lobe(_p,x: float,_y: float,_r: float,_fr: Array,_sm: Array,_fire: float,_glow: float,_a: float,_z: float=0.0,_dark: int=0,_style: int=0) -> void:
	column_draw_xs.append(x)

func _run() -> void:
	var expected_ids: PackedStringArray=PackedStringArray(EXPECTED_IDS)
	_check(REGISTRY.ids()==expected_ids,"stable authored ID set")
	_check(not REGISTRY.has_effect("lightning/ball-lightning"),"unregistered effects stay out of this validated set")
	_check(REGISTRY.metadata("melee/sword-slash").get("id")=="melee/sword-slash","metadata lookup returns authored META")
	_check(REGISTRY.metadata("missing/id").is_empty(),"unknown metadata is empty")
	var metadata_copy: Dictionary=REGISTRY.metadata("melee/sword-slash")
	metadata_copy.options.palette[0]="#010203"
	_check(REGISTRY.metadata("melee/sword-slash").options.palette[0]!="#010203","metadata nested values are deep-copied")
	var composer=COMPOSER.new()
	var cpp: bool=OS.get_cmdline_user_args().has("--cpp")
	if cpp and not composer.enable_acceleration():
		push_error("Native lifecycle contract: --cpp requested but Composer acceleration is unavailable")
		quit(1)
		return
	var painter=PAINTER.new(512,400)
	var ids: PackedStringArray=REGISTRY.ids()
	var fixtures: Array=[]
	for id in ids:
		var a=_new(composer,id,37)
		var b=_new(composer,id,37)
		_check(a!=null and b!=null,"construct "+id)
		if a==null or b==null:
			continue
		fixtures.append(a)
		# Every selected effect advances through the same fixed tick sequence.
		for tick in range(18):
			a.update(1.0/60.0)
			b.update(1.0/60.0)
		_render(composer,[a],painter)
		var color_a: PackedInt32Array=painter.color.duplicate()
		var light_a: PackedInt32Array=painter.light.duplicate()
		_render(composer,[b],painter)
		_check(painter.color==color_a and painter.light==light_a,"same-seed replay "+id)
		var rebuilt=_new(composer,id,37)
		for tick in range(18):
			rebuilt.update(1.0/60.0)
		_render(composer,[rebuilt],painter)
		_check(painter.color==color_a and painter.light==light_a,"fixed-tick reconstruction "+id)
		_render(composer,[a],painter)
		var repeated_color: PackedInt32Array=painter.color.duplicate()
		var repeated_light: PackedInt32Array=painter.light.duplicate()
		_render(composer,[a],painter)
		_check(painter.color==repeated_color and painter.light==repeated_light,"repeat render is read-only "+id)
		_check(a.time==b.time,"independent instance clocks advance equally "+id)

	# Big Explosion has seeded particle/rock births, so different seeds must
	# produce visibly distinct presentation while the simulation stays isolated.
	var seed_a=_new(composer,"explosions/big-explosion",37)
	var seed_b=_new(composer,"explosions/big-explosion",38)
	for tick in range(30):
		seed_a.update(1.0/60.0)
		seed_b.update(1.0/60.0)
	_render(composer,[seed_a],painter)
	var seeded_pixels: PackedInt32Array=painter.color.duplicate()
	var seeded_light: PackedInt32Array=painter.light.duplicate()
	_render(composer,[seed_b],painter)
	_check(painter.color!=seeded_pixels or painter.light!=seeded_light,"different seeds separate visible authored randomness")

	# The upstream JS sort is stable. Equal-y Column lobes must keep insertion
	# order so overlapping smoke/fire volumes composite identically.
	var column=BIG_SHAPES.Column.new(RNG.new(1),{},Callable(self,"_record_column_lobe"))
	column.lobes.append({"y":-10.0,"x":1.0,"s":8.0,"ph":0.0,"a":1.0,"v":1.0})
	column.lobes.append({"y":-10.0,"x":2.0,"s":8.0,"ph":0.0,"a":1.0,"v":1.0})
	column.lobes.append({"y":-20.0,"x":0.0,"s":8.0,"ph":0.0,"a":1.0,"v":1.0})
	column.draw(painter,-100.0,[0xffffffff],[0xff777777],1.0,1.0)
	_check(column_draw_xs.size()==3 and column_draw_xs[0]<column_draw_xs[1] and column_draw_xs[1]<column_draw_xs[2],"stable Column ordering preserves equal-y insertion order")

	# Mutating caller-owned nested options after creation cannot alter the instance.
	var source_options: Dictionary={"seed":91,"palette":["#112233","#445566"]}
	var owned=REGISTRY.create(composer,"melee/sword-slash",source_options)
	source_options.palette[0]="#ffffff"
	_check(owned.options.palette[0]!="#ffffff","nested option ownership")
	var other=REGISTRY.create(composer,"melee/sword-slash",{"seed":92})
	owned.set_placement(120,140,true,0.37)
	_check(float(owned.options.get("x",0.0))==120.0 and float(owned.options.get("y",0.0))==140.0 and bool(owned.options.get("flip",false)) and is_equal_approx(float(owned.options.get("angle",0.0)),0.37),"host placement, flip and angle")
	_check(float(other.options.get("x",0.0))==0.0 and bool(other.options.get("flip",false))==false and is_equal_approx(float(other.options.get("angle",0.0)),0.0),"placement state is instance-local")
	# Advance beyond the empty t=0 pose so the transform comparison observes pixels.
	owned.update(0.1)
	_render(composer,[owned],painter)
	var placed: PackedInt32Array=painter.color.duplicate()
	owned.set_placement(350,140,false,-0.2)
	_render(composer,[owned],painter)
	_check(painter.color!=placed,"placement transform changes presentation")

	# Arcane Beam is a loop: stop starts the Runtime fade and done follows it.
	var loop_fx=_new(composer,"arcane/arcane-beam",5)
	loop_fx.update(0.1)
	_check(not loop_fx.done(),"loop remains alive before stop")
	loop_fx.stop()
	loop_fx.update(0.15)
	_render(composer,[loop_fx],painter)
	# Runtime.draw assigns fade before the implementation's final front draw;
	# Composer's trailing batch.flush does not reset Painter.fade.
	_check(is_equal_approx(painter.fade,0.5),"stop fade remains on Painter after final front pass")
	_check(not loop_fx.done(),"fade remains alive halfway")
	loop_fx.update(0.16)
	_check(loop_fx.done(),"loop completes after fade")
	loop_fx.stop()
	_check(loop_fx.done(),"repeated stop is idempotent")

	# One-shot completion and repeated casts create fresh independent instances.
	var cast_a=_new(composer,"melee/sword-slash",12)
	var cast_b=_new(composer,"melee/sword-slash",12)
	cast_a.update(0.76)
	_check(cast_a.done() and not cast_b.done(),"one-shot completion is instance-local")
	var cast_c=_new(composer,"melee/sword-slash",12)
	_check(cast_c.time==0.0 and not cast_c.done(),"repeated cast starts at initial lifecycle state")

	# Composer calls the actor pass between back/front scheduling. The snapshot
	# is a mock host event record; rendering must leave its nested data untouched.
	var mock_event: Dictionary={"event_id":17,"tick":240,"seed":37,"socket":{"x":256.0,"y":320.0},"fighter":[{"hp":100}]}
	var snapshot_before: Dictionary=mock_event.duplicate(true)
	actor_calls=0
	actor_saw_back=false
	painter.clear()
	composer.draw(painter,[fixtures[1]],Callable(self,"_actor_snapshot").bind(mock_event))
	_check(actor_calls==1,"Composer invokes host actor pass once")
	_check(actor_saw_back,"Composer flushes effect back layer before host actor pass")
	_check(mock_event==snapshot_before,"render does not mutate mock host event snapshot")

	# The selected seven do not implement set_actor; socket placement is supplied
	# through set_placement. No actor-mask/socket adapter is claimed here.
	for fx in fixtures:
		_check(not fx.impl.has_method("set_actor"),"actor mask input is not exposed by this selected effect set")

	print(JSON.stringify({"test":"native_lifecycle","backend":"cpp" if cpp else "scalar","registered":ids.size(),"failures":failures,"actor_pass_calls":actor_calls,"snapshot":"mock; not Combat proof"}))
	quit(0 if failures==0 else 1)
