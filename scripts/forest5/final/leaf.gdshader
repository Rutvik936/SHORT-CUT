shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
uniform bool midnight=false;
varying vec3 pos;
varying float height;
void vertex(){
	height=VERTEX.y;
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float bend=1.-smoothstep(.55,2.1,distance(CAMERA_POSITION_WORLD.xz,p.xz));
	VERTEX.y-=smoothstep(.26,1.4,VERTEX.y)*bend*.82;
	VERTEX.x+=.018*VERTEX.y*sin(TIME*1.4+3.1*p.z+1.6*p.x);
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	if(distance(CAMERA_POSITION_WORLD,pos)<.23)discard;
	ALBEDO=COLOR.rgb*(.82+.18*abs(NORMAL.y));
	if(midnight){
		float light=.53+.34*smoothstep(.22,1.5,height)+.095*sin(pos.x*2.7+pos.z*1.83);
		vec3 olive=vec3(.69,.78,.47)*dot(ALBEDO,vec3(.24,.62,.14));
		ALBEDO=mix(ALBEDO,olive,.74)*light;
	}
	ROUGHNESS=.96;
}