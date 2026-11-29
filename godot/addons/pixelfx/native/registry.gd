extends RefCounted
## Stable lookup for the validated authored Native effects.
## This is only an adapter: Composer still creates Runtime instances and owns
## the shared Painter/Batch presentation path.
const SWORD_SLASH=preload("res://addons/pixelfx/effects/sword_slash.gd")
const BLUNT_HIT=preload("res://addons/pixelfx/effects/blunt_hit.gd")
const ARCANE_BEAM=preload("res://addons/pixelfx/effects/arcane_beam.gd")
const CRIT_HIT=preload("res://addons/pixelfx/effects/crit_hit.gd")
const FROST_NOVA=preload("res://addons/pixelfx/effects/frost_nova.gd")
const SMALL_EXPLOSION=preload("res://addons/pixelfx/effects/small_explosion.gd")
const BIG_EXPLOSION=preload("res://addons/pixelfx/effects/big_explosion.gd")

const MODULES: Dictionary={
	"melee/sword-slash":SWORD_SLASH,
	"impacts/blunt-hit":BLUNT_HIT,
	"arcane/arcane-beam":ARCANE_BEAM,
	"impacts/crit-hit":CRIT_HIT,
	"ice/frost-nova":FROST_NOVA,
	"explosions/small-explosion":SMALL_EXPLOSION,
	"explosions/big-explosion":BIG_EXPLOSION
}

static func ids() -> PackedStringArray:
	var result:=PackedStringArray(MODULES.keys())
	result.sort()
	return result

static func has_effect(effect_id: String) -> bool:
	return MODULES.has(effect_id)

static func metadata(effect_id: String) -> Dictionary:
	if not MODULES.has(effect_id):
		return {}
	var script: GDScript=MODULES[effect_id]
	var result: Dictionary=script.META.duplicate(true)
	result["id"]=effect_id
	return result

## Returns null for an unknown ID or invalid Composer. All registered modules
## expose META and a Dictionary options constructor; Composer supplies _batch.
static func create(composer, effect_id: String, options: Dictionary={}) -> RefCounted:
	if not MODULES.has(effect_id):
		push_error("Unknown Native effect ID: "+effect_id)
		return null
	if composer==null or not composer.has_method("create"):
		push_error("Native effect registry requires a Composer instance")
		return null
	var script: GDScript=MODULES[effect_id]
	if not script.can_instantiate() or not (script.META is Dictionary):
		push_error("Native effect module is not constructible: "+effect_id)
		return null
	# Every registered _init accepts Dictionary options. Constructor failures
	# are Godot script errors (not catchable exceptions); don't mask them.
	return composer.create(script,options.duplicate(true))
