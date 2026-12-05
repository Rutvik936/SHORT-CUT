shader_type spatial;
render_mode cull_disabled;

uniform sampler2D asphalt_color : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_arm : filter_linear_mipmap_anisotropic;
uniform float lamp_level = 1.0;
uniform vec3 lamp_position;
uniform vec3 lamp_forward;
varying vec3 world;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(i), grain(i + vec2(1,0)), f.x),
		mix(grain(i + vec2(0,1)), grain(i + vec2(1)), f.x), f.y);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 trail = world.xz;
	vec3 color_map = texture(asphalt_color, UV).rgb;
	vec3 texture_normal = texture(asphalt_normal, UV).rgb;
	vec3 arm = texture(asphalt_arm, UV).rgb;
	float puddle = smoothstep(0.62, 0.83, noise2(trail * vec2(3.2, 1.7)));
	float lane_center = -0.62 - sin(max(-world.z - 1.5, 0.0) * 0.085) * 4.52;
	float edge = abs(world.x - lane_center);
	float weather = noise2(trail * 16.0);
	float marking = (1.0 - smoothstep(0.025, 0.051, abs(edge - 2.53))) * smoothstep(0.33, 0.67, weather);
	vec3 base = color_map * (0.62 + 0.15 * weather) * (1.0 - puddle * 0.15);
	ALBEDO = mix(base, vec3(0.40, 0.36, 0.27), marking * 0.56);
	ROUGHNESS = mix(clamp(arm.g * 0.54, 0.25, 0.55), 0.17, puddle);
	NORMAL_MAP = mix(texture_normal, vec3(0.5,0.5,1.0), puddle * 0.72);
	NORMAL_MAP_DEPTH = 0.39;
	AO = max(0.58, arm.r);
	SPECULAR = 0.63;

	// Wet aggregate catches broken glints inside the actual lamp footprint.
	vec3 to_road = world - lamp_position;
	float reach = length(to_road);
	float cone = pow(max(dot(normalize(to_road), lamp_forward), 0.0), 11.0);
	float pebbles = pow(grain(floor(trail * 133.0)), 9.0) * mix(0.31, 0.82, puddle);
	float fade = exp(-reach * 0.36);
	EMISSION = vec3(0.87, 0.53, 0.26) * cone * pebbles * fade * lamp_level * 0.67;
}