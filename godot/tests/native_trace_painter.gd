extends "res://addons/pixelfx/native/painter.gd"
## Test-only Painter subclass that records writes at a small set of screen pixels.

var trace_variant: String = ""
var trace_frame: int = -1
var trace_points: Dictionary = {}
var trace_records: Array[Dictionary] = []

func configure_trace(variant: String, frame: int, points: Array) -> void:
	trace_variant = variant
	trace_frame = frame
	trace_points.clear()
	for point in points:
		trace_points[Vector2i(int(point[0]), int(point[1]))] = true

func _record(operation: String, sx: int, sy: int, source_color: int, alpha: float, prior: int) -> void:
	if not trace_points.has(Vector2i(sx, sy)):
		return
	var index: int = (sy - oy) * width + (sx - ox)
	if index < 0 or index >= color.size():
		return
	trace_records.append({
		"variant": trace_variant,
		"frame": trace_frame,
		"x": sx,
		"y": sy,
		"operation": operation,
		"source_color": source_color & 0xffffffff,
		"alpha": alpha,
		"prior_pixel": prior & 0xffffffff,
		"after_pixel": color[index] & 0xffffffff,
		"transform": {"tx": tx, "ty": ty, "flip": mirror, "cs": cs, "sn": sn}
	})

func put(sx: int, sy: int, c: int, a: float = 1.0) -> void:
	var index: int = (sy - oy) * width + (sx - ox)
	var prior: int = color[index] if index >= 0 and index < color.size() else 0
	super.put(sx, sy, c, a)
	_record("put", sx, sy, c, a, prior)

func blend_px(sx: int, sy: int, c: int, a: float) -> void:
	var index: int = (sy - oy) * width + (sx - ox)
	var prior: int = color[index] if index >= 0 and index < color.size() else 0
	super.blend_px(sx, sy, c, a)
	_record("blendPx", sx, sy, c, a, prior)
