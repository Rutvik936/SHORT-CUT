shader_type spatial;
render_mode cull_disabled;
varying vec3 world_p;
void vertex(){ world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	float lobby=1.0-smoothstep(2.42,2.83,world_p.y);
	float bay=step(.49,fract(floor(world_p.x*.51)*.379+floor(world_p.y*.37)*.193));
	float occupied=max(lobby*.84,bay*.52);
	float story=fract((world_p.y-.12)/2.79);
	float ceiling=smoothstep(.71,.81,story)*(1.0-smoothstep(.88,.96,story));
	float strip=(1.0-smoothstep(.014,.055,abs(story-.762)))*smoothstep(.12,.28,fract(world_p.x*.53));
	float fresnel=pow(1.0-max(dot(normalize(NORMAL),normalize(VIEW)),0.0),4.0);
	float mullion=1.0-smoothstep(.013,.031,abs(fract(world_p.x*.464)-.5));
	ALBEDO=mix(vec3(.067,.098,.139),vec3(.143,.108,.069),occupied*.72)*(1.0-mullion*.41);
	ROUGHNESS=mix(.295,.22,fresnel);
	METALLIC=.28;
	SPECULAR=.54;
	EMISSION=vec3(.73,.40,.16)*occupied*(.09+.29*ceiling+.49*strip)*(1.0-fresnel*.67)*(1.0-mullion*.37);
}