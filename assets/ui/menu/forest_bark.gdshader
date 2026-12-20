shader_type spatial;
varying vec3 world;

float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash2(i),hash2(i + vec2(1,0)),f.x),mix(hash2(i + vec2(0,1)),hash2(i + vec2(1)),f.x),f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 grain = vec2((world.x + world.z * 0.73) * 29.0, world.y * 1.2);
	float ridges = noise2(grain) * 0.58 + noise2(grain * vec2(3.0, 2.0)) * 0.42;
	float moss = (1.0 - smoothstep(0.1, 1.5, world.y)) * noise2(grain * 0.4) * 0.65;
	ALBEDO = mix(mix(vec3(0.034, 0.025, 0.020),vec3(0.12, 0.085, 0.060),ridges),
		vec3(0.057, 0.072, 0.037),moss);
	ROUGHNESS = 0.88;
	NORMAL_MAP = vec3(0.5 + (ridges - 0.5) * 0.52,0.5,0.92);
}
