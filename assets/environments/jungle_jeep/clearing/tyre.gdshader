shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pitting : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 hub;
varying vec3 point;
varying vec3 n;
void vertex() {
	point=VERTEX-hub;
	// Push the compressed rubber sideways along the existing contact patch.
	if (hub.y < .36) {
		float load_mask = 1. - smoothstep(.053,.159,VERTEX.y);
		VERTEX.x += point.x * .26 * load_mask;
		VERTEX.z += point.z * .21 * load_mask;
		VERTEX.y = mix(VERTEX.y,.05,load_mask);
	} else if(hub.y>.425){
		VERTEX.y -= .022*(1.-smoothstep(.075,.23,VERTEX.y));
	}
	n=NORMAL;
}
void fragment(){
	vec2 radial=point.yz;
	float r=length(radial);
	float angle=atan(radial.y,radial.x);
	float across=point.x/.091;
	float shoulder=1.-smoothstep(.42,.95,abs(n.x));
	vec4 grit=texture(pitting,vec2(angle*.63662,across*.22));
	float dirt=smoothstep(.49,.81,grit.b+.1*shoulder);
	float lug=angle*5.729578+abs(across)*.46+step(0.,across)*.38;
	float tread=abs(fract(lug)-.5);
	float groove=smoothstep(.32,.42,tread);
	float channel=1.-smoothstep(.038,.095,abs(abs(across)-.39));
	float rim=smoothstep(.002,.005,abs(r-.241))*smoothstep(.001,.004,abs(r-.298));
	float ribs=.035*cos(560.*r)+.04*cos(angle*52.);
	float relief=mix((.86+ribs)*rim,1.-.75*max(groove,channel),shoulder);
	vec3 rubber=mix(vec3(.117,.116,.106),vec3(.29,.232,.173),dirt*.82);
	ALBEDO=rubber*(.28+.96*relief);
	ROUGHNESS=clamp(.46+.43*grit.a+.09*groove,.43,.95);
	vec2 slope=vec2(dFdx(relief),dFdy(relief));
	NORMAL=normalize(NORMAL+vec3(-slope*.72,0.));
	NORMAL_MAP=vec3(grit.rg,1.);
	NORMAL_MAP_DEPTH=.5;
}


