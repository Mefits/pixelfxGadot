extends Node2D
## Live Native PixelFX preview inside the existing toolkit lab.
const SURFACE=preload("res://addons/pixelfx/native/surface.gd")
const FX=preload("res://addons/pixelfx/effects/crit_hit.gd")
const RUNTIME=preload("res://addons/pixelfx/native/runtime.gd")
var surface
var fx
var label: Label
var help: Label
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
	surface.position=Vector2(156,60)
	surface.scale=Vector2.ONE*3.0
	surface.configure(FX.SIZE.x,FX.SIZE.y)
	var layer:=CanvasLayer.new()
	layer.layer=20
	add_child(layer)
	var title:=Label.new()
	title.position=Vector2(24,18)
	title.text="NATIVE PIXELFX / CRITICAL HIT"
	title.add_theme_font_size_override("font_size",22)
	layer.add_child(title)
	help=Label.new()
	help.position=Vector2(24,50)
	help.text="SPACE replay | A backend | M mirror | P pause | B background | ESC back"
	layer.add_child(help)
	label=Label.new()
	label.position=Vector2(24,80)
	layer.add_child(label)
	_create_fx()
	queue_redraw()

func _create_fx() -> void:
	fx=RUNTIME.new(FX.META,func(options): return FX.new(options),{"x":FX.PIVOT.x,"y":FX.PIVOT.y,"flip":mirrored})
	cpp=fx.impl.enable_acceleration(cpp)
	playing=true
	gap=0.0

func _draw() -> void:
	draw_rect(Rect2(0,0,960,540),Color("#aaa99d") if bright else Color("#0b101a"))
	var floor_y: float=60.0+float(FX.PIVOT.y)*3.0
	draw_rect(Rect2(120,floor_y,720,540-floor_y),Color("#c8c7bb") if bright else Color("#151e2b"))
	draw_line(Vector2(120,floor_y),Vector2(840,floor_y),Color("#6a7180") if bright else Color("#45566c"),2.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_tree().change_scene_to_file("res://lab/main.tscn")
			KEY_SPACE,KEY_R:
				auto_repeat=true
				_create_fx()
			KEY_A:
				cpp=fx.impl.enable_acceleration(not cpp)
			KEY_M:
				mirrored=not mirrored
				_create_fx()
			KEY_P:
				playing=not playing
			KEY_B:
				bright=not bright
				queue_redraw()

func _process(delta: float) -> void:
	var start: int=Time.get_ticks_usec()
	if playing:
		fx.update(minf(delta,0.1))
		if fx.done():
			playing=false
			gap=0.55
	elif auto_repeat:
		gap-=delta
		if gap<=0.0:
			_create_fx()
	surface.painter.clear()
	fx.draw(surface.painter)
	surface.present()
	samples.append(float(Time.get_ticks_usec()-start)/1000.0)
	clock+=delta
	if clock>=1.0:
		samples.sort()
		var n: int=samples.size()
		var p95: float=samples[clampi(int(ceil(n*0.95))-1,0,n-1)] if n>0 else 0.0
		label.text="%s | p95 %.2f ms | %.2f / %.2f s | seed %d | %s" % ["C++ batch" if cpp else "GDScript",p95,fx.time,FX.DURATION,fx.options.get("seed",3),"PLAYING" if playing else "HOLD"]
		samples.clear()
		clock=0.0
