shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float age;
uniform bool ring;
void fragment(){
	vec2 p = 2.0 * UV - 1.0;
	float r = length(p);
	float collapse = smoothstep(0.44, 0.70, age);
	float power = (0.12 * smoothstep(0.,0.08,age) + 0.88 * smoothstep(.08,.145,age))
		* (1.0 - .52 * smoothstep(.235,.39,age)) * (1.0 - smoothstep(.42,.53,age));
	if (ring) {
		float d = abs(r - mix(.77,.09,collapse));
		float hot = exp(-d*46.0);
		ALBEDO = vec3(1.,.048,.007) + hot*vec3(0.,.24,.012);
		ALPHA = (hot + .52*exp(-d*9.0))*smoothstep(.42,.475,age)*(1.0-smoothstep(.52,.70,age));
	} else {
		float core = exp(-dot(p,p)*5.5);
		ALBEDO = vec3(.71,.002,.033) + core*vec3(.08,.012,.001);
		ALPHA = power*(.15*core+.46*exp(-r*r*2.95))*(1.-smoothstep(.70,1.,r));
	}
}
