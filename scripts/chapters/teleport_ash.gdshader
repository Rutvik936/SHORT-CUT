shader_type spatial;
render_mode cull_disabled;
uniform sampler2D dye : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform float dissolve;
varying vec3 pos;
void vertex(){
	pos=VERTEX;
}
void fragment(){
	vec4 cloth=texture(dye,UV)*tint;
	if(cloth.a<.33) discard;
	float x=pos.x*26.+pos.z*15.+sin(pos.y*9.+dissolve*3.);
	float thread=sin(x+2.*cos(pos.y*6.0))+0.55*sin(3.3*x+pos.y*15.);
	float edge=dissolve*1.52-.23-pos.y*.60+thread*.135;
	if(edge>0.) discard;
	float ash=smoothstep(-.42,0.,edge);
	ALBEDO=mix(cloth.rgb,vec3(.004,.001,.002),ash);
	ROUGHNESS=.88;
	SPECULAR=.08*(1.-ash);
}
