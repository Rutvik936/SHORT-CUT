shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D bark:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D detail:hint_normal,repeat_enable,filter_linear_mipmap;
varying vec3 point;
varying float seed;
void vertex(){
	point=VERTEX;
	seed=fract(dot(MODEL_MATRIX[1].xyz,vec3(.7,.19,.36))+length(MODEL_MATRIX[0].xyz)*3.1);
}
void fragment(){
	vec2 uv=vec2(UV.x*3.,point.y*.64);
	vec3 grain=texture(bark,uv).rgb;
	float patch=texture(bark,uv*.29+vec2(.38,seed)).g;
	float band=smoothstep(.15,.55,patch)*smoothstep(.12,.48,grain.g);
	vec3 dry=grain*mix(vec3(.47,.37,.31),vec3(.39,.385,.354),seed);
	float base=1.-smoothstep(-5.09,-3.84,point.y+patch*.47);
	vec3 bark_tint=mix(dry,grain.g*vec3(.21,.32,.151),max(band*.8,base*.67));
	ALBEDO=bark_tint*(1.-.52*base);
		EMISSION=vec3(.018,.023,.027)*grain*(1.-base*.78);
	NORMAL_MAP=texture(detail,uv).rgb;
	NORMAL_MAP_DEPTH=.73;
	ROUGHNESS=.88+.1*band;
	SPECULAR=.16;
}
