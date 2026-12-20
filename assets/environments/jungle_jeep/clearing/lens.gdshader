shader_type spatial;
render_mode cull_disabled;
varying vec2 p;
void vertex(){
	p=vec2(abs(VERTEX.x+.0425)-.399,VERTEX.y-.913)*12.2;
}
void fragment(){
	float r=length(p);
	float lens=1.-smoothstep(.65,1.,r);
	float flute=.83+.13*cos(p.x*40.)+.04*cos(p.y*32.);
	ALBEDO=vec3(.5,.38,.21)*flute;
	ROUGHNESS=.28;
	EMISSION=mix(vec3(.33,.21,.105),vec3(1.28,1.02,.67),lens)*flute+vec3(.39,.36,.31)*(1.-smoothstep(.0,.43,r));
}
