shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform bool peripheral = false;
uniform vec3 bike_origin;
uniform vec3 exposure_travel;
uniform vec3 hunter_center; // world offset from the motorcycle

void vertex() {
	// With zero travel the warm-up draw covers no pixels.
	POSITION = vec4(VERTEX.xy * sign(length(exposure_travel)), 1.0, 1.0);
}

void fragment() {
	// Reproject the road and forest over a short exposure. Only use the
	// motorcycle's translation, so panning between shots never smears the image.
	float z = textureLod(depth, SCREEN_UV, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		z = z * 2.0 - 1.0;
	#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 point = view.xyz / view.w;
	vec3 local = mat3(INV_VIEW_MATRIX) * point + (CAMERA_POSITION_WORLD - bike_origin);
	float world_mask = smoothstep(0.0, 0.25, max(abs(local.x) - 0.68, abs(local.z) - 1.28));
	// Protect the live rig (hands, trailing hair and drape included) at any
	// screen position. Fall off across bark instead of cutting a hard halo.
	vec3 relative = local - hunter_center;
	world_mask *= smoothstep(1.25, 2.25, dot(relative,relative));
	if (peripheral) {
		world_mask *= smoothstep(.105,.36,abs(SCREEN_UV.x-.5)) * smoothstep(1.45,3.,-point.z);
	}
	vec3 color = textureLod(scene, SCREEN_UV, 0.0).rgb;
	if (world_mask > .01) {
		vec4 prior = PROJECTION_MATRIX * vec4(point + mat3(VIEW_MATRIX) * exposure_travel, 1.0);
		vec2 flow = prior.xy / max(prior.w, 0.01) * 0.5 + 0.5 - SCREEN_UV;
		// Sample along projected travel. Near trunks streak most, while
		// the vanishing point and distant skyline barely move.
		vec2 step_uv = flow * min(.16667, .0055 / max(length(flow), .0001)) * world_mask;
		color *= .22;
		color += (textureLod(scene, SCREEN_UV - step_uv, 0.0).rgb + textureLod(scene, SCREEN_UV + step_uv, 0.0).rgb) * .18;
		color += (textureLod(scene, SCREEN_UV - 2.0*step_uv, 0.0).rgb + textureLod(scene, SCREEN_UV + 2.0*step_uv, 0.0).rgb) * .13;
		color += (textureLod(scene, SCREEN_UV - 3.0*step_uv, 0.0).rgb + textureLod(scene, SCREEN_UV + 3.0*step_uv, 0.0).rgb) * .08;
	}
	ALBEDO = color;
}
