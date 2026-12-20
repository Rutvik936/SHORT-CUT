shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

void fragment() {
	vec2 d = abs(UV*2.-1.);
	float falloff = length(d*d);
	float core = 1.-smoothstep(.39,1.,falloff);
	ALBEDO = vec3(.009,.011,.015);
	ALPHA = core * (.78-.16*falloff);
}
