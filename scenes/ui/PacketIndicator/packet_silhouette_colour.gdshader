shader_type canvas_item;

uniform vec4 fill_colour : source_color = vec4(1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);

	COLOR = vec4(
		fill_colour.rgb,
		fill_colour.a * tex.a
	);
}
