shader_type canvas_item;
float speckle(vec2 p) { return fract(sin(dot(p, vec2(59.3,217.2))) * 21942.4); }
void fragment() {
	float strength = COLOR.a;
	float grain = speckle(floor(UV * vec2(190.0,58.0)));
	float edge = 0.73 + speckle(vec2(floor(UV.y * 40.0),2.1)) * 0.26;
	float feather = 1.0 - smoothstep(edge - 0.37,edge,UV.x);
	float brush = feather * smoothstep(0.0, 0.14, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y));
	float line = 1.0 - smoothstep(0.008,0.014,UV.x);
	COLOR = vec4(mix(vec3(0.25,0.043,0.037),vec3(0.85,0.29,0.22),line),
		strength * max(brush * (0.53 + grain * 0.33),line));
}