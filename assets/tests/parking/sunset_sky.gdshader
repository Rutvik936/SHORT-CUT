shader_type sky;
float hash2(vec2 p) { return fract(sin(dot(p,vec2(31.73,127.6))) * 43278.4); }
float noise2(vec2 p) {
	vec2 g=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(g),hash2(g+vec2(1,0)),f.x),mix(hash2(g+vec2(0,1)),hash2(g+vec2(1)),f.x),f.y);
}
void sky() {
	vec3 d=EYEDIR;
	float lift=max(d.y,0.0);
	vec3 sun=normalize(vec3(-0.74,0.093,0.66));
	float side=max(dot(normalize(vec3(d.x,0.001,d.z)),normalize(vec3(sun.x,0.001,sun.z))),0.0);
	float near_horizon=exp(-lift*6.4);
	vec3 blue=mix(vec3(.32,.23,.36),vec3(.052,.105,.28),smoothstep(.0,.65,lift));
	vec3 col=blue+vec3(.67,.235,.047)*near_horizon*pow(side,.62);
	vec2 locus=d.xz/max(d.y+.21,.13)*3.1;
	float detail=noise2(locus*.8)+noise2(locus*1.83)*.51+noise2(locus*4.3)*.22;
	float cloud=smoothstep(.72,1.10,detail)*smoothstep(.018,.083,lift)*(1.0-smoothstep(.40,.76,lift));
	col=mix(col,vec3(.26,.17,.24)+vec3(.55,.17,.040)*near_horizon*side,cloud*.81);
	col+=vec3(.72,.22,.036)*pow(max(dot(d,sun),0.0),21.0)+vec3(3.0,1.65,.46)*smoothstep(.99965,.99987,dot(d,sun));
	COLOR=mix(col,vec3(.27,.20,.16),smoothstep(.0,.16,-d.y));
}
