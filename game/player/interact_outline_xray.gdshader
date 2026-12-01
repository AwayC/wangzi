// 准星对准物体的描边外壳，不做深度测试的版本（嵌在框里的门扇：描边画在门框上面）。其余同 interact_outline.gdshader。
// 挂在"平滑法线副本"网格上：顶点在屏幕空间沿法线往外推固定像素，只画模板里没有物体的地方 = 轮廓外一圈。
// 原网格的 material_overlay 先把物体像素写进模板（值 1）。
// 平滑法线：同一位置的顶点法线取平均，方盒子的面在转角处不会被推开出缺口。
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, fog_disabled, shadows_disabled;
stencil_mode read, compare_not_equal, 1;

uniform vec4 color : source_color = vec4(1.0, 0.86, 0.3, 1.0);
// 1080p 下的宽度（像素），按画面高度缩放
uniform float width = 4.0;

void vertex() {
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec4 clip = PROJECTION_MATRIX * view_pos;
	vec2 dir = (PROJECTION_MATRIX * vec4(view_n, 0.0)).xy;
	float len = length(dir);
	dir = len > 1e-5 ? dir / len : vec2(0.0);
	// 斜方向按较大的分量补足：方盒子转角法线是对角线，两条边都要推满宽度（否则只有 70%）
	dir /= max(max(abs(dir.x), abs(dir.y)), 0.7071);
	float px = width * VIEWPORT_SIZE.y / 1080.0;
	clip.xy += dir * px * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
