shader_type spatial;
varying vec3 world;
float grain(vec3 p) { return fract(sin(dot(p, vec3(109.1, 89.3, 151.7))) * 13897.67); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float stain = grain(floor(world * 44.0));
	float paint = smoothstep(0.36, 0.39, world.y) * (1.0 - smoothstep(0.51, 0.54, world.y));
	vec3 stone = mix(vec3(0.09,0.085,0.071),vec3(0.23,0.21,0.173),stain);
	ALBEDO = mix(stone, vec3(0.23,0.072,0.039), paint * smoothstep(0.1,0.45,stain));
	ROUGHNESS = 0.94;
}
