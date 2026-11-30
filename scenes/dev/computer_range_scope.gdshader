shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_color : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 aim_uv;
uniform vec2 field_size = vec2(600.0, 248.0);

void fragment() {
	vec2 offset = (UV - aim_uv) * field_size;
	float distance_to_aim = length(offset);
	vec3 color = texture(scene_color, SCREEN_UV).rgb * 0.30;
	if (distance_to_aim < 58.0) {
		vec2 sample_uv = clamp(aim_uv + (UV - aim_uv) / 1.85, vec2(0.0), vec2(1.0));
		vec2 sample_screen = SCREEN_UV + (sample_uv - UV) * field_size * SCREEN_PIXEL_SIZE;
		color = texture(scene_color, sample_screen).rgb;
	}
	if (abs(distance_to_aim - 58.0) < 1.2) {
		color = vec3(0.91, 0.80, 0.57);
	}
	vec2 axis = abs(offset);
	if (max(axis.x, axis.y) < 15.0 && min(axis.x, axis.y) < 0.75 && max(axis.x, axis.y) > 3.0) {
		color = vec3(0.95, 0.90, 0.73);
	}
	COLOR = vec4(color, 1.0);
}
