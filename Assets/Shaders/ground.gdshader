shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.2, 0.5, 0.15, 1.0);
uniform sampler2D gravel_texture : source_color;
uniform sampler2D path_mask : hint_default_black, repeat_disable;
uniform sampler2D explored_mask : hint_default_black, repeat_disable;
uniform sampler2D visible_mask : hint_default_black, repeat_disable;
uniform float map_half_size = 30.0;
uniform float gravel_uv_scale = 8.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 mask_uv = (world_pos.xz / (map_half_size * 2.0)) + 0.5;

	float path = texture(path_mask, mask_uv).a;
	vec3 gravel = texture(gravel_texture, world_pos.xz / gravel_uv_scale).rgb;
	vec3 terrain_color = mix(base_color.rgb, gravel, path);

	float explored = texture(explored_mask, mask_uv).a;
	float visible = texture(visible_mask, mask_uv).a;

	float fog_darken;
	if (explored < 0.05) {
		fog_darken = 0.0;    // outforskat – helt svart, 0.0 för helt svart, testar lite nu
	} else if (visible > 0.1) {
		fog_darken = 1.0;    // synligt just nu – full färg
	} else {
		fog_darken = 0.45;   // utforskat, men inte synligt just nu – dämpat grått
	}

	ALBEDO = terrain_color * fog_darken;
}