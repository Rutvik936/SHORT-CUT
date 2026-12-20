shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 local;
float hash(vec2 p){vec3 p3=fract(p.xyx*.1031);p3+=dot(p3,p3.yzx+33.33);return fract((p3.x+p3.y)*p3.z);}
float grain(vec2 p){
	vec2 i=floor(p),u=fract(p);
	u=u*u*(3.-2.*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
}
void vertex(){local=VERTEX;}
void fragment(){
	vec2 p=vec2(atan(local.z,local.x),local.y)*vec2(22.,6.);
	p.x+=1.2*grain(p*.32)+.37*grain(p*1.7);
	float furrow=grain(p);
	float bark=grain(p*vec2(3.1,1.3));
	float ridge=smoothstep(.22,.74,furrow*.66+bark*.34);
	ALBEDO=mix(vec3(.051,.042,.04),vec3(.29,.215,.164),ridge)*(.58+.65*grain(p*8.));
	ROUGHNESS=1.;
}