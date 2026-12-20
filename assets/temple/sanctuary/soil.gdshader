shader_type spatial;
uniform sampler2D litter : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 center;
varying vec2 p;
void vertex(){p = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
void fragment(){
	vec3 moss = texture(grass,p*.18).rgb;
	vec3 soil = texture(litter,p*.31+moss.rg*.035).rgb;
	float blend = 1. - smoothstep(13.,20.,length(p-center));
	ALBEDO = mix(COLOR.rgb,mix(soil*.59,moss*.48,smoothstep(.22,.6,moss.g)),blend);
	EMISSION = vec3(.04,.044,.041)*(1.-blend);
	ROUGHNESS = .87;
	SPECULAR = .2;
}