shader_type spatial;
render_mode cull_disabled;

uniform sampler2D fabric : source_color, filter_linear_mipmap;
uniform mat3 torso;
uniform vec3 collar;

void vertex() {
	// UV2 holds the baked chain group and rest height, constant across
	// a lock's width. Keep the shoulder-length portion on its own side
	// of the moving torso, independently of head yaw.
	vec3 p = transpose(torso) * (VERTEX - collar);
	float free_length = 1.0 - smoothstep(1.32, 1.47, UV2.y);
	float shoulder = 1.0 - smoothstep(0.18, 0.24, abs(p.x));
	float side = UV2.x < 1.5 ? 1.0 : -1.0;
	float depth = side > 0.0 ? 0.166 : 0.12;
	p.z += side * free_length * shoulder * max(0.0, depth - side * p.z);
	VERTEX = collar + torso * p;
}

void fragment() {
	vec4 tex = texture(fabric, UV);
	if (tex.a < 0.33) discard;
	ALBEDO = tex.rgb;
	ROUGHNESS = 0.87;
}
