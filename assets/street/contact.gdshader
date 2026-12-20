shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
void fragment() {
	vec2 d = abs(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.001, 0.002, 0.003);
	ALPHA = (1.0 - smoothstep(0.43, 1.0, length(d*d))) * 0.51;
}
