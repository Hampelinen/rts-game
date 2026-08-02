shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.2, 0.5, 0.15, 1.0);
uniform sampler2D gravel_texture : source_color;
uniform sampler2D path_mask : hint_default_black, repeat_disable;
uniform float map_half_size = 60.0;
uniform float gravel_uv_scale = 8.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 mask_uv = (world_pos.xz / map_half_size) * 0.5 + 0.5;
	float mask = texture(path_mask, mask_uv).a;

	vec2 gravel_uv = world_pos.xz / gravel_uv_scale;
	vec3 gravel = texture(gravel_texture, gravel_uv).rgb;

	ALBEDO = mix(base_color.rgb, gravel, mask);
}