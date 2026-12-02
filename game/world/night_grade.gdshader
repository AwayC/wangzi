shader_type canvas_item;
// 夜间调色（CampusLighting 的全屏层，在 HUD 下面）：暗部去饱和、偏蓝（人眼在暗处看不清颜色），
// 暗处加胶片颗粒（不会成一块死黑的色块），四周轻微暗角。amount = CampusLighting.night（0 白天 ~ 1 夜里）。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
// 暗部偏的颜色
uniform vec3 dark_tint = vec3(0.62, 0.74, 1.0);
// 暗部去饱和程度
uniform float dark_desat : hint_range(0.0, 1.0) = 0.7;
uniform float grain : hint_range(0.0, 0.2) = 0.045;
uniform float vignette : hint_range(0.0, 1.0) = 0.3;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// 越暗越接近"蓝灰"
	float dark = 1.0 - smoothstep(0.03, 0.4, l);
	vec3 grey = vec3(l) * dark_tint * 1.1;
	vec3 g = mix(c, grey, dark * dark_desat * amount);
	// 颗粒：每秒换 24 次，暗处多、亮处少
	float t = floor(TIME * 24.0);
	float n = hash(floor(FRAGCOORD.xy) + t * vec2(37.0, 17.0)) - 0.5;
	g += n * grain * amount * (0.3 + 0.7 * dark);
	// 暗角
	vec2 d = SCREEN_UV - 0.5;
	d.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float v = smoothstep(0.3, 0.9, length(d));
	g *= 1.0 - v * vignette * amount;
	COLOR = vec4(max(g, vec3(0.0)), 1.0);
}
