shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.64, 0.76, 0.79, 0.13);
uniform float gain = 1.0;
uniform bool beam = false;
uniform bool halo = false;
float rand2(vec2 p) { return fract(sin(dot(p, vec2(91.7, 217.1))) * 43839.2); }
float noise2(vec2 p) {
	vec2 g = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(rand2(g),rand2(g + vec2(1,0)),f.x),mix(rand2(g + vec2(0,1)),rand2(g + vec2(1)),f.x),f.y);
}
void fragment() {
	float along = UV.x;
	float cross = abs(UV.y * 2.0 - 1.0);
	float profile = (1.0 - smoothstep(0.02, 0.98, cross));
	float longitudinal = sin(PI * along);
	float scatter = mix(0.53, 1.0, noise2(UV * vec2(7.5,5.4) + vec2(TIME * 0.095, 0)));
	if (beam) {
		profile = exp(-cross * cross * 3.9) * (1.0 - smoothstep(0.62, 1.0, cross));
		longitudinal = (0.72 + smoothstep(0.0, 0.065, along) * 0.28)
			* exp(-along * 2.25) * (1.0 - smoothstep(0.68, 1.0, along));
		scatter = mix(0.84, 1.0, scatter);
	}
	ALBEDO = tint.rgb;
	ALPHA = tint.a * profile * longitudinal * scatter * gain;
	if (halo) {
		float radius = length(UV * 2.0 - 1.0);
		ALPHA = tint.a * exp(-radius * radius * 9.0) * (1.0 - smoothstep(0.61,1.0,radius)) * gain;
	}
}
