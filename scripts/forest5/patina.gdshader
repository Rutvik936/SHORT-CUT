shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 n;
void vertex(){
	p=VERTEX;
	n=NORMAL;
}
void fragment(){
	vec2 uv=p.xz+vec2(.46,.73)*p.y;
	float mottling=texture(grain,uv*.91,.78).r;
	float pores=texture(bark,uv*vec2(.77,1.7)).g;
	float seam=texture(grain,uv.yx*2.1,.6).g;
	float wear=clamp(.46 + mottling*.66 + seam*.38 + pores*.57,.44,1.24);
	vec3 color=COLOR.rgb;
	if(COLOR.a>.5) {
		float soil=1.-smoothstep(.0,.155,p.y+.05*(mottling-.25));
		float hide=1.-smoothstep(.58,.79,color.g/max(.01,color.r));
		float coat=texture(bark,uv.yx*vec2(1.3,.41)).r;
		vec3 flecks=texture(weather,uv*vec2(.77,1.1)+.027*pores).rgb;
		float streaks=texture(weather,uv*vec2(.87,3.86)).r;
		float stain=1.-smoothstep(.18,.56,flecks.g+.22*pores);
		color*=mix(1.,.58+coat*.71+streaks*.36,hide);
		color*=.69+.48*flecks.r+.17*seam;
		color=mix(color,color*vec3(.49,.38,.29),stain);
		color=mix(color,color*vec3(.53,.41,.31),soil);
		color*=.87;
	}
	ALBEDO=color*wear*(.78+.22*max(0.,n.y));
	ROUGHNESS=.97;
	SPECULAR=0.;
}
