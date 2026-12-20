shader_type spatial;
uniform sampler2D uniform_map : source_color, filter_linear_mipmap;
uniform float lean = 0.0;
uniform float glance = 0.0;
uniform float breath = 0.0;

void vertex() {
	// Weights in seated local space. Keep feet and seat fixed.
	float torso = smoothstep(0.64, 1.17, VERTEX.y);
	float chest = smoothstep(0.72, 0.97, VERTEX.y);
	float angle = glance * smoothstep(1.065, 1.18, VERTEX.y);
	mat2 turn = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle)));
	VERTEX.xz = turn * VERTEX.xz;
	NORMAL.xz = turn * NORMAL.xz;
	VERTEX.z += torso * lean + 0.004 * chest * breath;
	VERTEX.y += 0.005 * chest * breath;
}
void fragment() {
	ALBEDO = texture(uniform_map,UV).rgb;
	ROUGHNESS = 0.82;
}
