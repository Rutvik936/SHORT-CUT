shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float opacity = 0.0;
uniform float phase = 0.0;

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	point.y += 0.15 * sin(point.x * 5.0 + phase - TIME * 4.0);
	float turbulence = 0.12 * sin(point.y * 9.0 - point.x * 5.0 + phase)
		+ 0.065 * sin(point.x * 15.0 + point.y * 11.0 - TIME * 8.0);
	float falloff = 1.0 - smoothstep(0.05, 1.0, length(point) + turbulence);
	ALBEDO = vec3(0.011, 0.014, 0.019);
	ALPHA = opacity * falloff * falloff;
}
