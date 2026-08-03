shader_type canvas_item;

uniform sampler2D explored_mask : hint_default_black;
uniform sampler2D visible_mask : hint_default_black;

void fragment() {
	float explored = texture(explored_mask, UV).a;
	float visible = texture(visible_mask, UV).a;

	float alpha;
	if (explored < 0.05) {
		alpha = 1.0;
	} else if (visible > 0.1) {
		alpha = 0.0;
	} else {
		alpha = 0.55;
	}
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}