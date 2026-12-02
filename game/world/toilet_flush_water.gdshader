// 马桶里的水面（ToiletFlush 用）：平时是浅蓝色半透明的静水；冲水时（swirl → 1）出现旋涡白沫、中间往下陷成漏斗。
// 不依赖网格 UV：按顶点到碗中心（center，网格本地坐标）的距离和角度算。
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 center = vec3(0.0);
uniform float radius = 0.18;
// 冲水强度 0~1
uniform float swirl = 0.0;
// 旋涡转过的角度（ToiletFlush 每帧累加，转速随 swirl 变）
uniform float spin = 0.0;
uniform vec4 water : source_color = vec4(0.62, 0.80, 0.88, 0.62);
uniform vec4 foam : source_color = vec4(0.96, 0.99, 1.0, 0.92);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
	float r = clamp(length(VERTEX.xz - center.xz) / radius, 0.0, 1.0);
	// 漏斗：越靠中间陷得越深
	VERTEX.y -= swirl * 0.05 * (1.0 - r) * (1.0 - r);
}

void fragment() {
	vec2 d = lp.xz - center.xz;
	float r = length(d) / radius;
	float a = atan(d.y, d.x);
	// 三条旋臂，越往里卷得越紧
	float arms = sin(a * 3.0 + r * 10.0 * swirl - spin);
	float f = smoothstep(0.35, 1.0, arms) * swirl;
	f = max(f, smoothstep(0.75, 1.0, r) * swirl * 0.6);  // 边上一圈白沫
	// 静水的细微波纹
	float ripple = 0.5 + 0.5 * sin(r * 34.0 - TIME * 2.5);
	vec3 c = mix(water.rgb, foam.rgb, clamp(f + 0.05 * ripple * (1.0 - swirl), 0.0, 1.0));
	ALBEDO = c;
	ALPHA = mix(water.a, foam.a, f);
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
}
