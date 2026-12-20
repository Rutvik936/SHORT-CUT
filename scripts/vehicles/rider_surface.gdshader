shader_type spatial;
render_mode cull_disabled;

uniform sampler2D fabric_or_skin : source_color, filter_linear_mipmap_anisotropic;
uniform float matte = 0.85;
uniform float road_bounce = 0.0;
varying vec3 bar_normal;

void vertex() {
	bar_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 base = texture(fabric_or_skin, UV).rgb * COLOR.rgb;
	ALBEDO = base;
	ROUGHNESS = matte;
	SPECULAR = 0.26;
	// Approximate the indirect return from illuminated asphalt in Compatibility.
	float facing = max(dot(normalize(bar_normal), vec3(-0.34, 0.92, 0.19)), 0.0);
	float rim = pow(1.0-clamp(dot(NORMAL, VIEW),0.0,1.0), 3.0);
	EMISSION = base * vec3(1.0, 0.85, 0.71) * (0.078 + 0.46 * facing * facing + 0.12 * rim) * (0.15 + road_bounce);
}
