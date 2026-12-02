// 冲水时沿马桶内壁往下流的水（ToiletFlush 用）：斜着绕圈往下的水流条纹，flow = 0 时完全透明。
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform vec3 center = vec3(0.0);
uniform float flow = 0.0;
uniform float spin = 0.0;
uniform vec4 water : source_color = vec4(0.70, 0.86, 0.93, 1.0);

varying vec3 lp;

void fragment() {
	vec2 d = lp.xz - center.xz;
	float a = atan(d.y, d.x);
	// 斜向条纹：绕着碗转、同时往下走
	float s = sin(a * 12.0 + lp.y * 60.0 + spin * 2.2);
	float streak = smoothstep(0.2, 1.0, s);
	ALBEDO = mix(water.rgb, vec3(1.0), streak * 0.7);
	ALPHA = flow * (0.25 + 0.55 * streak);
	ROUGHNESS = 0.05;
	SPECULAR = 0.7;
}

void vertex() {
	lp = VERTEX;
}
