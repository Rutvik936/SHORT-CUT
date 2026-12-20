shader_type spatial;
render_mode cull_disabled;
uniform bool bakery = false;
varying vec3 p;
varying float seed;

void vertex(){
	p=bakery ? vec3(VERTEX.x-2.1,VERTEX.y+1.45,-3.76) : VERTEX;
	seed=floor(MODEL_MATRIX[3].x)*.17+MODEL_MATRIX[3].z;
}

float hash(vec2 n){
	return fract(sin(dot(n, vec2(31.7, 48.31)))*3456.71);
}

void fragment(){
	bool tower = abs(p.z+5.65)<.1 || abs(abs(p.x)-8.94)<.1 || abs(p.z+4.91)<.1;
	float u=p.x;
	if(abs(p.x)>8.85 && p.z< -5.8){ u=p.z; }
	vec2 cell=vec2(u/(tower?2.8:2.05)+.04,(p.y-(tower?.41:3.45))/3.6);
	vec2 uv=fract(cell);
	float n=hash(floor(cell)+seed);
	vec3 lamp=mix(vec3(1.,.72,.43),vec3(.85,.91,.99),step(.68,hash(floor(cell)-seed)));
	float power=.023+smoothstep(.27,.63,n)*(.29+.49*uv.y);
	float blind=step(.54,hash(floor(cell)+seed+8.))*step(.92-n*.36,uv.y);
	power*=1.-.63*blind;
	power*=.74+.26*smoothstep(.07,.18,abs(uv.x-.5));
	power*=1.-.72*step(.48,uv.x)*step(uv.x,.495);
	if(p.y<3. && p.z> -4. && p.z< -3.6){
		// The shop panes use the same mesh as the upper windows.
		vec2 shelf=vec2((p.x+5.3)*5.,p.y*2.75);
		vec2 f=fract(shelf);
		float stock=hash(floor(shelf)+seed);
		float label=step(.09,f.x)*step(f.x,.9)*step(.1,f.y)*step(f.y,.42+.5*stock);
		vec3 tea=mix(vec3(.39,.12,.037),vec3(.98,.84,.55),stock);
		lamp=mix(vec3(.38,.25,.18),tea,label);
		power=(.46+.46*f.y)*step(.08,f.y);
		if(p.y>2.43){lamp=vec3(1.,.84,.63);power=.86;}
		if(fract((p.x+5.3)/1.6)<.037){power=.02;}
	}else if(p.y<2. && p.z> -3.){power=.06;}
	ALBEDO=vec3(.068,.096,.142);
	ROUGHNESS=.33;
	SPECULAR=.38;
	EMISSION=lamp*power+vec3(.012,.023,.043)*(.5+uv.y);
}
