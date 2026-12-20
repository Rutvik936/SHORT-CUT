shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 focus = vec2(0.5);
uniform float strength = 0.0;

void fragment() {
	vec2 ray = SCREEN_UV - focus;
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float peripheral = smoothstep(0.19, 0.70, length(ray * aspect));
	vec2 offset = ray * peripheral * strength;
	vec2 warped = SCREEN_UV + offset * 0.031;
	vec3 color = texture(scene_color, warped).rgb;
	color.r = texture(scene_color, warped + offset * 0.004).r;
	color.b = texture(scene_color, warped - offset * 0.004).b;
	color *= 1.0 - peripheral * strength * 0.29;
	COLOR = vec4(color, 1.0);
}
