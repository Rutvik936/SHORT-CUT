shader_type spatial;
render_mode cull_disabled;
uniform sampler2D soil : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool trail = false;
varying vec2 ground;
void vertex() {
	ground=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
	vec2 p=ground+vec2(47.75,530.);
	vec2 uv=ground*.63;
	vec3 base=texture(soil,uv).rgb;
	vec3 m=texture(arm,uv).rgb;
	vec3 grass=texture(moss,ground*.35).rgb*vec3(.45,.5,.34);
	float patch=texture(soil,ground*.153).g;
	vec2 outside=abs(p-vec2(.75,0.))/vec2(6.,5.);
	float blend=smoothstep(.33,1.,max(outside.x,outside.y)+.44*(patch-.32));
	float trodden=1.-smoothstep(.45,2.5,length(p-vec2(2.7,-1.92)));
	float dirt=clamp(1.-blend+.6*trodden+.4*(patch-.28),0.,1.);
	vec3 leaf_litter=mix(base,vec3(dot(base,vec3(.25,.59,.16))),.22)*vec3(.46,.50,.51)*(.44+.81*patch);
	vec3 albedo=mix(grass,leaf_litter,dirt);
	// Broad chassis occlusion and the four points where rubber meets soil.
	vec2 wheel=abs(p-vec2(-.09,-.04))-vec2(1.035,.713);
	float shade=smoothstep(.03,.51,length(wheel*vec2(.86,1.25)));
	float chassis=smoothstep(.52,1.16,length(p/vec2(2.04,1.08)));
	float contact=mix(.12,1.,shade)*mix(.26,1.,chassis);
	if(trail){
		float local=1.-smoothstep(3.,5.6,length(p-vec2(2.6,-2.)));
		albedo=mix(texture(soil,ground*.70).rgb*vec3(.40,.38,.29),albedo,local);
		dirt*=local;
	}
	ALBEDO=albedo*contact*(.63+.37*m.r);
	ROUGHNESS=mix(.96,clamp(m.g*.69+.06,.4,.93),dirt);
	NORMAL_MAP=texture(normal_tex,uv).xyz;
	NORMAL_MAP_DEPTH=.76*dirt;
	SPECULAR=.35*dirt;
}



