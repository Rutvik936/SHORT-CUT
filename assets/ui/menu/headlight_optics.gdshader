shader_type spatial;
render_mode diffuse_burley;
uniform float gain = 1.0;
uniform vec3 optical_center;
uniform vec3 optical_right;
uniform vec3 optical_up;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 d = world - optical_center;
	vec2 p = vec2(dot(d,optical_right),dot(d,optical_up)) / 0.083;
	float r = length(p);
	float corrugation = 0.69 + 0.31 * pow(0.5 + 0.5 * cos(p.x * 47.0 + p.y * 1.8), 3.0);
	vec2 core = (p - vec2(-0.10, 0.02)) * vec2(2.4, 1.9);
	float hot = exp(-dot(core, core));
	float edge = 1.0 - smoothstep(0.52, 1.0, r);
	ALBEDO = vec3(0.34, 0.24, 0.13) * corrugation;
	METALLIC = 0.14;
	ROUGHNESS = 0.23;
	EMISSION = gain * (vec3(1.0, 0.62, 0.27) * (0.28 + edge * 0.31) * corrugation
		+ vec3(1.0, 0.95, 0.82) * hot * (0.91 + corrugation * 0.14));
}
