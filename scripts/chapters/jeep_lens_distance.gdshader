shader_type spatial;
render_mode unshaded, blend_add, fog_disabled, depth_draw_never;

// Distant image of the existing lamps. Keep depth testing so foreground trunks
// occlude the lenses. Fade out before the actual lamp geometry resolves.
varying float strength;
void vertex() {
	vec3 offset = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	strength = smoothstep(25.0, 43.0, length(offset)) * (1.0 - smoothstep(55.0, 66.0, length(offset)))
		* smoothstep(0.66, 0.88, normalize(offset).x);
	// Project the distant glint onto the mist along the line of sight. Preserve
	// its angular size and depth test it against nearby trees and branches.
	vec4 flare = MODEL_MATRIX[3];
	flare.xyz += offset * 0.65;
	VERTEX.xy *= 0.35;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],flare);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.044, 0.112, r);
	float halo = pow(max(0.0, 1.0-r), 3.8);
	ALBEDO = vec3(1.0,0.94,0.83)*core + vec3(0.43,0.29,0.155)*halo;
	ALPHA = strength;
}
