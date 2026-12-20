shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D leaf : source_color,repeat_enable,filter_linear_mipmap;
void fragment(){
	vec4 foliage=texture(leaf,UV);
	ALPHA=foliage.a;
	ALPHA_SCISSOR_THRESHOLD=.44;
	ALBEDO=foliage.rgb*vec3(.39,.55,.42);
	ROUGHNESS=.93;
	FOG=vec4(.004,.008,.014,.32*smoothstep(4.,16.,length(VERTEX)));
}

