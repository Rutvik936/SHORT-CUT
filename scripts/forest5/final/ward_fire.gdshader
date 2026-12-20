shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_add;
uniform float time;
uniform float heat;
varying float seed;

float hash(vec2 p) {
	vec3 v=fract(p.xyx*.1031);
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise(vec2 p) {
	vec2 i=floor(p),u=fract(p);
	u=u*u*(3.-2.*u);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
}
void vertex() {
	seed=INSTANCE_CUSTOM.x;
	vec4 anchor=MODELVIEW_MATRIX[3];
	anchor.xy+=vec2(VERTEX.x,(VERTEX.y+.42)*(.45+.55*heat))*INSTANCE_CUSTOM.yz;
	POSITION=PROJECTION_MATRIX*anchor;
}
void fragment() {
	float y=1.-UV.y;
	float t=time*(2.8+seed)+seed*31.;
	vec2 p=vec2(UV.x*3.+seed*21.,y*3.1-t*1.42);
	float drift=noise(vec2(seed*32.,y*2.-t));
	float x=abs(2.*UV.x-1.+.65*(drift-.5)*y+.22*y*sin(t+seed));
	float tongue=noise(p)+.42*noise(p*2.7)+.21*noise(p*6.2);
	float energy=1.-x-y*1.23+.61*(tongue-.73);
	vec3 orange=mix(vec3(.94,.052,.005),vec3(1.,.51,.059),smoothstep(.15,.83,energy));
	ALBEDO=mix(orange,vec3(1.,.858,.405),smoothstep(.74,1.19,energy));
	ALPHA=.78*heat*smoothstep(.03,.46,energy)*smoothstep(.01,.17,y)*(1.-smoothstep(.8,1.,y));
}
