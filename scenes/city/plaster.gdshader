shader_type spatial;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 pigment : source_color;
varying vec3 p;
void vertex(){ p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
	vec2 uv=vec2(p.x+p.z,p.y);
	float grain=texture(concrete,uv*.23).r;
	float runoff=texture(concrete,uv*vec2(.37,.038)).g;
	float damp=1.-smoothstep(.2,.85+runoff,p.y);
	ALBEDO=pigment*(.65+grain*.39+runoff*.24)*(1.-.29*damp);
	ROUGHNESS=.87;
}