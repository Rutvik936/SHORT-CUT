shader_type spatial;
render_mode depth_draw_never, shadows_disabled, specular_disabled;
uniform sampler2D skin : source_color, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float side = 1.0;
uniform float weight = 0.0;
uniform float sample_distance = 1.0;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.xy += vec2(side * 0.009, -0.012) * clip.w * sample_distance * weight;
	POSITION = clip;
}
void fragment() {
	ALBEDO = texture(skin, UV).rgb * tint.rgb;
	ALPHA = weight * (0.25 / sample_distance);
}
