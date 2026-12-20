shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float breeze = 1.0;
uniform vec4 leaf_color : source_color = vec4(0.16, 0.23, 0.093, 1.0);
void vertex() {
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.4, 0.25));
	VERTEX.x += sin(TIME * 0.72 + phase) * 0.095 * UV.y * breeze;
	VERTEX.z += cos(TIME * 0.66 + phase) * 0.055 * UV.y * breeze;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float shape = abs(p.x) + pow(abs(p.y), 1.55);
	float vein = (1.0 - smoothstep(0.02, 0.12, abs(p.x))) * 0.035;
	ALBEDO = leaf_color.rgb * COLOR.rgb + vec3(vein) * leaf_color.rgb;
	ROUGHNESS = 0.84;
	ALPHA = 1.0 - smoothstep(0.88, 1.04, shape);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
