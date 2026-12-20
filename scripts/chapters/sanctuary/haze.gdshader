shader_type canvas_item;
uniform int shot;
uniform float age;
float hash(vec2 p){return fract(sin(dot(p,vec2(71.91,31.57)))*43758.5);}
float haze(vec2 p){
	vec2 i=floor(p), f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
void fragment(){
	vec2 uv=UV;
	bool fire=shot==3 || shot==4 || shot==5;
	float mist=haze(uv*vec2(5.,9.)+vec2(-.14,.08)*age);
	float flicker=.6+.2*sin(age*13.)+.15*sin(age*24.8);
	vec3 tint=vec3(.48,.54,.59);
	float strength=mist*mist*.1*smoothstep(.21,.85,uv.y);
	if (fire){
		tint=vec3(1.,.46,.14);
		strength=(.05+.14*float(shot==5))*mist*flicker;
		vec2 p=uv*vec2(29.,14.)+vec2(.35,1.45)*age;
		float id=hash(floor(p));
		strength+=step(.91,id)*.8*(1.-smoothstep(.0,.048,length(fract(p)-vec2(.5,id*.7))))*uv.y;
	}
	if(shot==7 || shot==1){
		vec2 delta=(uv-(shot==7?vec2(.81,.75):vec2(.33,.54)))*vec2(1.78,1.);
		tint=vec3(1.,.53,.16);
		strength=.18*flicker*(1.-smoothstep(.0,.21,length(delta)));
	}
	COLOR=vec4(tint,COLOR.a*strength*smoothstep(.0,1.,age));
}