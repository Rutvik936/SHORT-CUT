shader_type spatial;
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D arm : repeat_enable, filter_linear_mipmap;
varying float height;
void vertex(){height=VERTEX.y;}
void fragment(){
	vec3 base=texture(bark,UV).rgb;
	vec3 maps=texture(arm,UV).rgb;
	float moss=(1.-smoothstep(.15,1.45,height))*smoothstep(.14,.55,base.g);
	ALBEDO=mix(base*vec3(.61,.51,.43),base.g*vec3(.26,.42,.19),moss)*(.58+.42*maps.r);
	NORMAL_MAP=texture(grain,UV).xyz;
	NORMAL_MAP_DEPTH=.77;
	ROUGHNESS=clamp(maps.g*.84,.49,.96);
}
