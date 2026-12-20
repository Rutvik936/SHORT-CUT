shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float age;
uniform vec3 eye;
uniform vec3 right_dir;
varying float life;
varying float heat;
void vertex(){
	vec4 seed=INSTANCE_CUSTOM;
	float start=seed.x;
	float f=clamp((age-start)/(.70-start),0.,1.);
	float az=seed.y*6.283185;
	vec3 dir=vec3(cos(az),0.,sin(az));
	vec3 origin=vec3(0.,.15+seed.z*1.32,0.)+.21*dir;
	float scale=.028+.048*seed.w;
	vec3 vel=dir*(1.1+3.0*seed.w)+vec3(0.,1.4+seed.y*3.8,0.);
	float t=age-start;
	vec3 centre=origin+vel*t-vec3(0.,2.15*t*t,0.);
	vel.y-=4.3*t;
	if(seed.z<0.){
		origin.y=1.28;
		vec3 end=eye*.94+right_dir*seed.z*sign(dir.x)+vec3(0.,.29*dir.z,0.);
		centre=mix(origin,end,1.-pow(1.-f,2.));
		centre.y+=.4*sin(f*3.14159);
		vel=right_dir*sign(-dir.x)+vec3(0.,cos(f*3.14159),0.);
		scale*=.28;
	}
	vec2 axis=normalize((VIEW_MATRIX*vec4(vel,0.)).xy+vec2(.00001));
	vec4 screen=VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz+centre,1.);
	screen.xy+=scale*(vec2(axis.y,-axis.x)*VERTEX.x+axis*VERTEX.y*(2.25+seed.y*2.6));
	POSITION=PROJECTION_MATRIX*screen;
	life=smoothstep(0.,.032,t)*(1.-smoothstep(.54+.20*seed.w,1.,f));
	heat=seed.w;
}
void fragment(){
	float along=1.-UV.y;
	float width=abs(2.*UV.x-1.);
	float core=(1.-smoothstep(.0,.70,width))*smoothstep(.03,.80,along);
	float flare=(1.-smoothstep(.0,1.,width))*sin(3.14159*along);
	ALBEDO=mix(vec3(1.,.126,.004),vec3(1.,.39+.22*heat,.016),core);
	ALPHA=life*(.55*flare+core*1.4)*(1.-smoothstep(.82,1.,along));
}
