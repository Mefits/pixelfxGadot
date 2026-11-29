extends RefCounted
## Rasterizes a tapered, twisting surface along a presentation-space Bezier.
## Phase and anchors are explicit so a replay can sample any tick directly.
static func draw(painter, points: PackedVector2Array, half_width: float, phase: float, turns: float, palette: PackedInt64Array, sections: int = 32) -> void:
	if points.size() != 4 or palette.size() != 3 or half_width <= 0.0:
		return
	sections = clampi(sections, 4, 128)
	var last_left := points[0]
	var last_right := points[0]
	for i in range(1, sections + 1):
		var u := float(i) / sections
		var center := points[0].bezier_interpolate(points[1], points[2], points[3], u)
		var tangent := points[0].bezier_derivative(points[1], points[2], points[3], u)
		var roll := cos(phase + TAU * turns * u)
		var offset := tangent.normalized().orthogonal() * half_width * sin(PI * u) * roll
		var left := center - offset
		var right := center + offset
		var face := palette[0] if roll < 0.0 else palette[1]
		painter.poly([last_left, left, right], face)
		painter.poly([last_left, right, last_right], face)
		if roll > 0.2:
			painter.line(last_right.x, last_right.y, right.x, right.y, palette[2])
		last_left = left
		last_right = right