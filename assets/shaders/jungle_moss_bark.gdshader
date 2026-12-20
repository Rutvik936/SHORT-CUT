shader_type spatial;
render_mode diffuse_lambert,specular_disabled;
uniform sampler2D bark : source_color, repeat_enable, filter_linear_mipmap;
varying float height;
void vertex(){ height = VERTEX.y; }
void fragment(){
	vec3 grain = texture(bark,UV).rgb;
	float moss = (1.0-smoothstep(0.05,1.5,height))*smoothstep(0.09,0.45,grain.g);
	ALBEDO = mix(grain*vec3(0.30,0.26,0.22), grain.g*vec3(0.19,0.32,0.12), moss);
	ROUGHNESS = 0.94;
}
