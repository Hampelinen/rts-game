shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D explored_mask : hint_default_black, repeat_disable;
uniform sampler2D visible_mask : hint_default_black, repeat_disable;
uniform float map_half_size = 30.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (world_pos.xz / (map_half_size * 2.0)) + 0.5;
	float explored = texture(explored_mask, uv).a;
	float visible = texture(visible_mask, uv).a;

	float alpha;
	if (explored < 0.05) {
		alpha = 1.0;
	} else if (visible > 0.1) {
		alpha = 0.0;
	} else {
		alpha = 0.55;
	}
	ALBEDO = vec3(0.0);
	ALPHA = alpha;
}