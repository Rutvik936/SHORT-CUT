shader_type sky;

uniform sampler2D moon_surface : source_color, filter_linear_mipmap, repeat_disable;

vec2 star_seed(vec2 cell) {
	vec3 h = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.xx + h.yz) * h.zy);
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	float elevation = max(direction.y, 0.0);
	vec3 night = mix(vec3(0.027, 0.039, 0.070), vec3(0.008, 0.014, 0.034),
		smoothstep(0.0, 0.70, elevation));
	night *= mix(0.52, 1.0, smoothstep(-0.20, 0.0, direction.y));

	vec2 grid = SKY_COORDS * vec2(560.0, 280.0);
	vec2 seed = star_seed(floor(grid));
	vec2 offset = (seed - 0.5) * 0.63;
	float radius = mix(0.075, 0.18, seed.y);
	float star = (1.0 - smoothstep(radius * 0.25, radius, length(fract(grid) - 0.5 - offset)));
	star *= step(0.973, seed.x) * mix(0.26, 0.73, seed.y) * smoothstep(0.055, 0.25, elevation);
	night += vec3(0.92, 0.96, 1.0) * star;

	vec3 moon = normalize(vec3(-0.27, 0.41, -0.87));
	vec3 east = normalize(cross(vec3(0.0, 1.0, 0.0), moon));
	vec3 north = cross(moon, east);
	vec2 disc = vec2(dot(direction, east), -dot(direction, north)) / 0.022;
	if (dot(direction, moon) > 0.99 && length(disc) < 1.03) {
		float mask = 1.0 - smoothstep(0.93, 1.03, length(disc));
		vec3 surface = texture(moon_surface, disc * 0.5 + 0.5).rgb;
		night = mix(night, surface * vec3(0.83, 0.87, 0.95), mask);
	}
	COLOR = night;
}
