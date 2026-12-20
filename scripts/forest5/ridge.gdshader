shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform mat4 local_space;
uniform bool architecture;
uniform float mist;
uniform sampler2D basalt : repeat_enable, filter_linear_mipmap;
uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.);
varying vec3 p;
varying vec3 axis;
void vertex(){
	p=(local_space*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=mat3(local_space)*MODEL_NORMAL_MATRIX*NORMAL;
}
// Two radial shadow maps, six faces per row, baked in temple space.
uniform sampler2D depths : repeat_disable, filter_linear;
float lamp(vec3 pos,vec3 n,float side){
	vec3 d=pos-vec3(.89*side,.83,.39);
	float r=length(d);
	if(r>4.6)return 0.;
	vec3 a=abs(d);
	float face;
	vec2 uv;
	if(a.x>=max(a.y,a.z)){
		face=step(d.x,0.); uv=d.yz/a.x;
	}else if(a.y>=a.z){
		face=2.+step(d.y,0.); uv=d.xz/a.y;
	}else{
		face=4.+step(d.z,0.); uv=d.xy/a.z;
	}
	vec2 tile=vec2(face,step(0.,side));
	vec2 coord=tile+clamp(.5+.5*uv,vec2(.009),vec2(.991));
	float lit=0.;
	for(int i=0;i<4;i++){
		vec2 tap=vec2(float(i%2),float(i/2))-.5;
		float depth=5.*textureLod(depths,(coord+.009*tap)/vec2(6.,2.),0.).r;
		lit+=.25*smoothstep(-.059-.02*r,.004,depth-r);
	}
	float t=TIME+side*8.9;
	float pulse=1.+.032*sin(11.*t+sin(4.*t))+.021*sin(18.6*t)+.013*sin(31.*t);
	float diffuse=max(0.,dot(n,-d/r));
	return pulse*(.16+lit*(.19+.82*diffuse))*(1.-smoothstep(2.1,4.6,r))*5.9/(.84+r*r);
}
void fragment(){
	vec3 n=normalize(axis);
	float facing=max(0.,dot(n,normalize(vec3(.35,.7,.55))));
	ALBEDO=vec3(.047,.062,.076)*(.78+.22*facing)*(.7+.3*smoothstep(-8.,0.,p.y));
	if(!architecture){ALBEDO*=.52+.61*texture(basalt,p.xy*.21).r+.34*texture(basalt,p.xy*.057).g;}
	if(architecture){
		vec3 stone=texture(paint,UV).rgb*tint.rgb;
		float sky=.21+.79*max(0.,dot(n,normalize(vec3(.46,.83,.32))));
		vec3 moon=vec3(.34,.51,.74)*sky*(.62+.38*smoothstep(2.,4.,p.y));
		float fire=lamp(p,n,1.)+lamp(p,n,-1.);
		float tier=length(p-vec3(-5.7,1.79,4.05));
		fire+=(1.38+.07*sin(TIME*13.))*exp(-1.79*tier);
		fire+=.88*exp(-1.32*length(p-vec3(0.,1.25,-12.2)));
		fire+=.72*exp(-1.05*length(p-vec3(0.,1.37,.26)));
		vec3 warm=vec3(1.,.438,.115)*fire;
		vec3 radiance=(stone+.028)*warm;
		ALBEDO=stone*moon+radiance/(1.+.68*radiance.r);
	}
	ALBEDO=mix(ALBEDO,vec3(.067,.094,.116),mist);
}
