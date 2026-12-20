shader_type canvas_item;
render_mode unshaded;

// Compensate for bilinear softness during the slow subpixel push.
// Bound the correction so bright lamps and silhouettes keep clean edges.
void fragment() {
	vec2 x = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 y = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	vec3 center = texture(TEXTURE, UV).rgb;
	vec3 mean = 0.25 * (texture(TEXTURE, UV + x).rgb + texture(TEXTURE, UV - x).rgb
		+ texture(TEXTURE, UV + y).rgb + texture(TEXTURE, UV - y).rgb);
	COLOR.rgb += clamp((center - mean) * 0.42, vec3(-0.016), vec3(0.016));
}
