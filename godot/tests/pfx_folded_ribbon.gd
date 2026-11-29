extends SceneTree
const Ribbon = preload("res://addons/pixelfx/composer/folded_ribbon.gd")
const Painter = preload("res://addons/pixelfx/native/painter.gd")

func sample(phase: float) -> PackedByteArray:
	var painter = Painter.new(96, 64)
	var path := PackedVector2Array([Vector2(6,50), Vector2(32,-10), Vector2(64,74), Vector2(90,12)])
	Ribbon.draw(painter, path, 8.0, phase, 1.5, PackedInt64Array([0xff403050,0xffe35d37,0xffffe1a3]))
	return painter.rgba_bytes()

func _initialize() -> void:
	var first := sample(0.3)
	var ok := first == sample(0.3) and first != sample(1.3) and first.count(0) < first.size()
	print("folded ribbon replay / phase variation: ", ok)
	quit(0 if ok else 1)