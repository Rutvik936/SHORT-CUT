shader_type spatial;
render_mode specular_disabled;
uniform sampler2D enamel : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex() { local_pos = VERTEX; }
void fragment() {
	vec3 paint = texture(enamel, UV).rgb;
	float grit = texture(enamel, UV * 0.41 + vec2(.3,.7)).g;
	float oxidation = smoothstep(.025, .09, grit) * (1.0 - smoothstep(.025,.11,paint.g));
	float scar = abs(fract(local_pos.y * 9. + local_pos.z * .86 + grit * .15) - .5);
	float scrape = (1. - smoothstep(.005, .014 + fwidth(scar), scar)) * smoothstep(.044,.085,grit);
	vec3 aged = mix(paint, vec3(.135,.043,.013), oxidation * .70);
	ALBEDO = mix(aged * (.81 + grit), vec3(.21,.155,.09), scrape * .72);
	ROUGHNESS = .92;
}
