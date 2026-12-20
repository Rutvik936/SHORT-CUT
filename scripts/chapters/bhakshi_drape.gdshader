shader_type spatial;
render_mode cull_disabled;

uniform sampler2D fabric : source_color, filter_linear_mipmap;
uniform sampler2D weave : hint_normal, filter_linear_mipmap;
uniform bool locks = false;
uniform vec3 nape;
uniform mat3 head_basis;
uniform float prone = 0.0;
uniform float sway = 0.0;
uniform bool perched = false;

void vertex() {
	// Rig +Z points forward. Gather the centre folds behind the neck,
	// leaving the outside folds to hang over the hips instead of the shins.
	if (locks && perched) {
		vec3 strand = VERTEX - nape;
		float tip = smoothstep(0.19, 0.51, length(strand));
		VERTEX.x += tip * (0.029 * sway + 0.095 * sign(strand.x));
		VERTEX.y -= tip * max(0.0, strand.y + length(strand) * 0.78);
		// Keep the long ends to either side of the eye line.
		VERTEX.z -= tip * max(VERTEX.z - 0.11, 0.0);
	} else if (locks) {
		// Measure from the ear line in head space, so the crown and the short
		// forehead strands stay attached even when the face turns upward.
		vec3 local = transpose(head_basis) * (VERTEX - nape);
		float length_below = max(0.0, 0.108 - local.y);
		float loose = smoothstep(0.0, 0.126, length_below) * prone;
		float side = smoothstep(-0.055, 0.055, local.x) * 2.0 - 1.0;
		vec3 down = vec3(0.0, -1.0, 0.0);
		vec3 hang = normalize(down + vec3(0.40 * side, 0.0, -0.06));
		vec3 tip = VERTEX + (hang * 0.76 + head_basis[1] * 0.39) * length_below;
		// Lay excess length away from the face along the floor.
		float excess = max(0.0, 0.014 - tip.y);
		tip.x += side * excess * 0.42;
		tip.z -= excess * (0.13 + 0.29 * head_basis[1].z);
		tip.y += excess;
		VERTEX = mix(VERTEX, tip, loose);
	} else if (perched) {
		// Follow the skinned thighs. Fold the centre panel back down
		// behind the neck and gather the hem above the dangling shins.
		float side = smoothstep(0.118, 0.206, abs(VERTEX.x));
		float drape = 1.0 - smoothstep(0.205, 0.365, VERTEX.y);
		float front = mix(-0.035, 0.182, side);
		VERTEX.z -= drape * max(VERTEX.z - front, 0.0);
		float tuck = smoothstep(-0.22, -0.01, VERTEX.z);
		VERTEX.y += max(0.024 - VERTEX.y, 0.0) * tuck * 0.91;
		VERTEX.x += 0.012 * sway * drape;
	} else {
		float fold = smoothstep(0.19, 0.39, abs(VERTEX.x)) * prone;
		VERTEX.x *= 1.0 - 0.24 * fold;
		float excess = max(0.0, 0.018 - VERTEX.y);
		VERTEX.z -= 0.78 * excess;
		VERTEX.y += excess;
	}
}

void fragment() {
	vec4 tex = texture(fabric, UV);
	ALBEDO = tex.rgb;
	if (locks) {
		if (tex.a < 0.33) discard;
	} else {
		NORMAL_MAP = texture(weave,UV).rgb;
		NORMAL_MAP_DEPTH = 0.62;
	}
	ROUGHNESS = 0.87;
}


