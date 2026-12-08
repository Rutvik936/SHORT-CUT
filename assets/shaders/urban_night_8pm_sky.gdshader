shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.014, 0.025, 0.062);
uniform vec3 mid_sky_color : source_color = vec3(0.024, 0.044, 0.098);
uniform vec3 horizon_haze_color : source_color = vec3(0.082, 0.102, 0.154);
uniform vec3 ground_color : source_color = vec3(0.020, 0.025, 0.038);
uniform float star_intensity : hint_range(0.0, 2.0) = 0.85;
uniform sampler2D mountain_panorama : source_color, filter_linear_mipmap, repeat_enable;
uniform float mountain_strength : hint_range(0.0, 2.0) = 0.92;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 cube_uv(vec3 d) {
	vec3 a = abs(d);
	if (a.y >= a.x && a.y >= a.z) {
		return d.xz / max(a.y, 0.0001) + vec2(11.3, 27.9);
	} else if (a.x >= a.z) {
		return d.zy / max(a.x, 0.0001) + vec2(43.1, 17.7);
	}
	return d.xy / max(a.z, 0.0001) + vec2(71.5, 53.2);
}

float star_layer(vec2 uv, float scale, float density_threshold, float sharpness) {
	vec2 gv = fract(uv * scale) - 0.5;
	vec2 id = floor(uv * scale);
	float rnd = hash21(id);
	if (rnd < density_threshold) {
		return 0.0;
	}
	vec2 offset = vec2(hash21(id + 13.7), hash21(id + 29.3)) - 0.5;
	float d = length(gv - offset * 0.65);
	float brightness = smoothstep(density_threshold, 1.0, rnd);
	return smoothstep(sharpness, 0.0, d) * brightness;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = clamp(dir.y, 0.0, 1.0);

	// 8 PM deep navy sky with subtle urban light-pollution horizon haze (no sunset).
	vec3 sky_col = mix(mid_sky_color, zenith_color, pow(elev, 0.65));
	float haze = pow(1.0 - elev, 5.5);
	sky_col = mix(sky_col, horizon_haze_color, haze * 0.82);

	if (dir.y < 0.0) {
		float down = clamp(-dir.y * 4.0, 0.0, 1.0);
		sky_col = mix(horizon_haze_color * 0.85, ground_color, down);
	} else {
		// Stars fade out naturally into urban horizon light pollution.
		float star_mask = smoothstep(0.07, 0.36, elev) * star_intensity;
		vec2 suv = cube_uv(dir);
		float s1 = star_layer(suv, 95.0, 0.986, 0.16);
		float s2 = star_layer(suv + vec2(5.1, 8.7), 165.0, 0.982, 0.14) * 0.65;
		vec3 star_tint = mix(vec3(0.82, 0.89, 1.0), vec3(1.0, 0.96, 0.88), hash21(floor(suv * 95.0)));
		sky_col += star_tint * (s1 + s2) * star_mask;
	}

	// Layer 4: Seamless 360-degree distant Sahyadri mountain & misty forest panorama at infinity.
	if (mountain_strength > 0.001 && dir.y > -0.06 && dir.y < 0.24) {
		float az = (atan(dir.z, dir.x) + 3.14159265) / 6.28318531;
		float mirror_t = abs(fract(az * 2.0) * 2.0 - 1.0);
		float u = mix(0.16, 0.84, mirror_t);
		float v = clamp(1.0 - (dir.y + 0.04) / 0.26, 0.22, 0.92);
		vec3 mtn = texture(mountain_panorama, vec2(u, v)).rgb * vec3(1.15, 1.28, 1.48);
		float top_fade = smoothstep(0.22, 0.07, dir.y);
		float bot_fade = smoothstep(-0.06, 0.005, dir.y);
		float ridge_blend = top_fade * bot_fade * mountain_strength;
		// Preserve sky glow in valleys while letting mountain silhouettes stand out naturally.
		vec3 mtn_layered = max(sky_col * 0.55, mtn);
		sky_col = mix(sky_col, mtn_layered, ridge_blend);
	}

	COLOR = sky_col;
}
