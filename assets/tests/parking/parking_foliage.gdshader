shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float parking_wind = 0.0;
uniform float parking_cutoff = .42;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_atlas : hint_normal, filter_linear_mipmap;
uniform sampler2D arm_atlas : filter_linear_mipmap;
void vertex() {
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.41, 0.21));
	float upper = clamp(VERTEX.y * 0.27, 0.0, 1.0);
	VERTEX.x += sin(TIME * 0.82 + phase + VERTEX.z * 0.7) * upper * 0.032 * parking_wind;
	VERTEX.z += cos(TIME * 0.64 + phase + VERTEX.x * 0.7) * upper * 0.021 * parking_wind;
}
void fragment() {
	vec4 leaf = texture(atlas, UV);
	vec3 arm = texture(arm_atlas, UV).rgb;
	ALBEDO = leaf.rgb * COLOR.rgb * vec3(0.87, 0.93, 0.76);
	NORMAL_MAP = texture(normal_atlas, UV).rgb;
	NORMAL_MAP_DEPTH = 0.34;
	AO = max(arm.r, 0.56);
	ROUGHNESS = clamp(arm.g * 0.90, 0.30, 0.78);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = parking_cutoff;
	BACKLIGHT = leaf.rgb * 0.19;
}