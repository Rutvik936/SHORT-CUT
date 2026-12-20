shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 edge : source_color;
uniform float pixels = 1.5;
uniform float fade = 1.0;
uniform bool box = false;

void vertex() {
	// Offset in screen pixels, so a close fist never turns the silhouette into a wash.
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	vec3 view_n = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec2 dir = view_n.xy * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	dir /= max(length(dir), .001);
	if (box) {
		vec4 center = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0., 0., 0., 1.);
		dir = sign(clip.xy * center.w - center.xy * clip.w);
	}
	clip.xy += dir * (2.0 * pixels / VIEWPORT_SIZE) * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = edge.rgb;
	ALPHA = edge.a * fade;
}
