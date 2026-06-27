shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool clockwise = true;
uniform bool removal_mode = false;
uniform vec4 fill_colour : source_color = vec4(1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);

	vec2 centered_uv = UV - vec2(0.5);
	float angle = atan(centered_uv.y, centered_uv.x);

	const float TOP = -1.57079632679;

	float clockwise_position =
		mod(angle - TOP + TAU, TAU) / TAU;

	float anticlockwise_position =
		mod(TOP - angle + TAU, TAU) / TAU;

	float angular_position = clockwise
		? clockwise_position
		: anticlockwise_position;

	float clamped_progress = clamp(progress, 0.0, 1.0);

	float fill_mask = step(
		angular_position,
		clamped_progress
	);

	float removal_mask = step(
		1.0 - clamped_progress,
		angular_position
	);

	float radial_mask = removal_mode
		? removal_mask
		: fill_mask;

	COLOR = vec4(
		fill_colour.rgb,
		fill_colour.a * tex.a * radial_mask
	);
}
