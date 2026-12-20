shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float sweep;
void fragment(){
	vec2 step_uv=vec2(sweep*.0042,.00052);
	float fade=(1.-smoothstep(.05,.35,abs(SCREEN_UV.y-.47)))*min(1.,abs(sweep));
	vec3 base=textureLod(screen,SCREEN_UV,0.).rgb;
	vec3 trails=textureLod(screen,SCREEN_UV-step_uv,0.).rgb+textureLod(screen,SCREEN_UV-2.*step_uv,0.).rgb;
	COLOR=vec4(mix(base,trails*.5,.39*fade),1.);
}
