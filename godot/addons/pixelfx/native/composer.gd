extends RefCounted
## One Painter and one ordered batch per presentation pass, never gameplay authority.
const BATCH=preload("res://addons/pixelfx/native/batch.gd")
const RUNTIME=preload("res://addons/pixelfx/native/runtime.gd")
var batch=BATCH.new()

func _init() -> void:
	batch.defer_finish=true

func enable_acceleration(enabled: bool=true) -> bool:
	return batch.enable_acceleration(enabled)

## The host owns event identity, spawn tick, placement and effect lifetime.
## Recreate from identical options/seed and fixed ticks after rollback.
func create(script: GDScript,options: Dictionary={}):
	var opts: Dictionary=options.duplicate(true)
	opts["_batch"]=batch
	return RUNTIME.new(script.META,func(o): return script.new(o),opts)

## Ordered visual passes. Caller clears the painter and chooses depth order.
## Actor callback may draw directly; all back groups are flushed first.
func draw(p,effects: Array,draw_actors: Callable=Callable()) -> void:
	for fx in effects:
		fx.draw(p,"back")
	batch.flush()
	if draw_actors.is_valid():
		p.reset()
		draw_actors.call(p)
	for fx in effects:
		fx.draw(p,"front")
	batch.flush()
