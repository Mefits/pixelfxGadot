extends Node2D
## Live Native PixelFX preview inside the existing toolkit lab.
const SURFACE=preload("res://addons/pixelfx/native/surface.gd")
const REGISTRY=preload("res://addons/pixelfx/native/registry.gd")
const COMPOSER=preload("res://addons/pixelfx/native/composer.gd")
const UI=preload("res://lab/ui_ru.gd")
var composer=COMPOSER.new()
var effect_ids: PackedStringArray=REGISTRY.ids()
var selected: String="impacts/crit-hit"
var meta: Dictionary
var paused: bool=false
var surface
var fx
var label: Label
var help: Label
var picker: OptionButton
var cpp: bool=true
var mirrored: bool=false
var bright: bool=false
var playing: bool=true
var auto_repeat: bool=true
var gap: float=0.0
var samples: Array[float]=[]
var clock: float=0.0

func _ready() -> void:
	surface=SURFACE.new()
	add_child(surface)
	var layer:=CanvasLayer.new()
	layer.layer=20
	add_child(layer)
	var title:=Label.new()
	title.position=Vector2(24,18)
	title.text="NATIVE PIXELFX / PROJECT N LAB"
	title.add_theme_font_size_override("font_size",22)
	layer.add_child(title)
	help=Label.new()
	help.position=Vector2(24,82)
	help.text="SPACE replay | A backend | M mirror | P pause | B background | ESC back"
	layer.add_child(help)
	label=Label.new()
	label.position=Vector2(24,106)
	layer.add_child(label)
	picker=OptionButton.new()
	picker.position=Vector2(510,14)
	picker.size=Vector2(420,36)
	for id in effect_ids:
		picker.add_item(str(REGISTRY.metadata(id).get("name",id)))
	picker.select(effect_ids.find(selected))
	picker.item_selected.connect(_select_effect)
	layer.add_child(picker)
	cpp=composer.enable_acceleration(cpp)
	_create_fx()
	queue_redraw()

func _select_effect(index: int) -> void:
	selected=effect_ids[index]
	_create_fx()
	picker.release_focus()

func _create_fx() -> void:
	meta=REGISTRY.metadata(selected)
	var dimensions: Vector2i=meta["size"]
	var pivot: Vector2i=meta["origin"]
	var pixel_scale: float=minf(3.0,minf(880.0/dimensions.x,390.0/dimensions.y))
	surface.scale=Vector2.ONE*pixel_scale
	surface.position=Vector2((960.0-dimensions.x*pixel_scale)*0.5,138)
	surface.configure(dimensions.x,dimensions.y)
	fx=REGISTRY.create(composer,selected,{"x":dimensions.x-pivot.x if mirrored else pivot.x,"y":pivot.y,"flip":mirrored})
	playing=true
	paused=false
	gap=0.0
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0,0,960,540),Color("#aaa99d") if bright else Color("#0b101a"))
	if meta.is_empty():
		return
	var floor_y: float=surface.position.y+float(meta["origin"].y)*surface.scale.y
	draw_rect(Rect2(40,floor_y,880,540-floor_y),Color("#c8c7bb") if bright else Color("#151e2b"))
	draw_line(Vector2(40,floor_y),Vector2(920,floor_y),Color("#6a7180") if bright else Color("#45566c"),2.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match UI.physical_key(event):
			KEY_ESCAPE:
				get_tree().change_scene_to_file("res://lab/main.tscn")
			KEY_SPACE,KEY_R:
				auto_repeat=true
				_create_fx()
			KEY_A:
				cpp=composer.enable_acceleration(not cpp)
			KEY_M:
				mirrored=not mirrored
				_create_fx()
			KEY_P:
				paused=not paused
			KEY_B:
				bright=not bright
				queue_redraw()

func _process(delta: float) -> void:
	var start: int=Time.get_ticks_usec()
	if playing and not paused:
		fx.update(minf(delta,0.1))
		if fx.done():
			playing=false
			gap=0.55
	elif auto_repeat and not paused:
		gap-=delta
		if gap<=0.0:
			_create_fx()
	surface.painter.clear()
	composer.draw(surface.painter,[fx])
	surface.present()
	samples.append(float(Time.get_ticks_usec()-start)/1000.0)
	clock+=delta
	if clock>=1.0:
		samples.sort()
		var n: int=samples.size()
		var p95: float=samples[clampi(int(ceil(n*0.95))-1,0,n-1)] if n>0 else 0.0
		var duration: float=float(meta["duration"])
		var elapsed: float=fmod(fx.time,duration) if meta.get("loop",false) else minf(fx.time,duration)
		label.text="%s | p95 %.2f ms | %.2f / %.2f s | seed %d | %s" % ["C++ batch" if cpp else "GDScript",p95,elapsed,duration,fx.options.get("seed",3),"PLAYING" if playing and not paused else "HOLD"]
		samples.clear()
		clock=0.0
