shader_type canvas_item;
// 标题背景换镜头的圆形收缩转场：圈外涂成 color，圈内透明。radius 按半条屏幕对角线算（≥ 1 全露出，0 全遮住）。

uniform float radius = 1.25;
uniform vec4 color : source_color = vec4(0.106, 0.086, 0.251, 1.0);

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (SCREEN_UV - 0.5) * res;
	float d = length(p) / (0.5 * length(res));
	float edge = 1.5 / (0.5 * length(res));
	COLOR = vec4(color.rgb, color.a * smoothstep(radius - edge, radius + edge, d));
}
