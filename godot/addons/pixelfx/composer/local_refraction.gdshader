shader_type canvas_item;
render_mode unshaded;
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 center;
uniform float radius;
uniform float phase;
void fragment() {
	vec2 px = SCREEN_UV / SCREEN_PIXEL_SIZE - center;
	vec2 lens = px / vec2(0.77, 1.12);
	float radial = length(lens) / max(radius, 0.01);
	float shoulder = smoothstep(0.4, 0.83, radial) * (1.0 - smoothstep(0.85, 1.5, radial));
	vec2 shear = vec2(-lens.y, lens.x) / max(1.0, length(lens));
	vec2 offset = shear * shoulder * (4.5 + 2.5 * sin(phase + radial * 5.0));
	COLOR = texture(backdrop, SCREEN_UV + offset * SCREEN_PIXEL_SIZE);
}