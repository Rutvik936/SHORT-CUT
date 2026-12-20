shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;

uniform sampler2D frames : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec4 motion;
void vertex() {
	// Keep the base fixed to the cotton tip, even viewed from above.
	vec3 anchor = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(anchor,vec3(14.537,5.73,2.391)));
	float t = TIME*(.92+seed*.17)+seed*30.;
	float pulse = sin(t*9.7)*.56 + sin(t*17.3)*.29 + sin(t*23.4)*.15;
	motion = vec4(t*6., pulse, sin(t*3.1)*.063+sin(t*7.7)*.028,seed);
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 pos = (VIEW_MATRIX*vec4(anchor,1.)).xyz;
	pos.xy += (VERTEX.xy+vec2(0.,.028))*size;
	POSITION = PROJECTION_MATRIX*vec4(pos,1.);
}

vec4 sample_wick(vec2 p,float f) {
	// Ping-pong the photographic frames to avoid a hard wrap.
	float i = 7.-abs(mod(f,14.)-7.);
	return texture(frames,vec2((i+clamp(p.x,.02,.98))*.125,clamp(p.y,.01,.99)));
}
void fragment() {
	float h = (.64-UV.y)*3.54 / (1.+.09*motion.y+.065*(motion.w-.5));
	vec2 q = vec2((UV.x-.5)*8.4+.5-motion.z*h*h,1.-h);
	vec4 fire = mix(sample_wick(q,floor(motion.x)),sample_wick(q,floor(motion.x)+1.),smoothstep(0.,1.,fract(motion.x)));
	float r = length((UV-.5)*vec2(1.1,.94));
	float halo = pow(max(0.,1.-r*2.),3.)*(.42+.049*motion.y);
	vec3 core = mix(fire.rgb,vec3(1.,.91,.54),.28)*(1.12+.05*motion.y);
	ALBEDO = core*fire.a + vec3(1.,.48,.112)*halo;
	ALPHA = 1.;
}