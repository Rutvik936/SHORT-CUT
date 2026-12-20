shader_type spatial;
render_mode cull_disabled;
uniform sampler2D coat:source_color,filter_linear_mipmap;
void fragment(){
	vec3 base=texture(coat,UV).rgb;
	vec2 flank=vec2(UV2.x,1.-UV2.y);
	vec2 grid=flank*vec2(9.,11.);
	grid.x+=floor(grid.y)*.5;
	vec2 cell=floor(grid);
	vec3 rand=fract(sin(vec3(dot(cell,vec2(7.13,45.22)),dot(cell,vec2(65.13,17.4)),dot(cell,vec2(31.3,87.5))))*1312.);
	float d=length(fract(grid)-.5+(rand.xy-.5)*.51);
	float spot=1.-smoothstep(.09+.08*rand.z,.204+.067*rand.z,d);
	spot*=smoothstep(.83,.97,flank.y)*(1.-smoothstep(1.34,1.46,flank.y))*smoothstep(-.36,-.18,flank.x)*step(.17,rand.y);
	ALBEDO=mix(base*vec3(.91,.83,.75),base*.32+vec3(.59,.56,.49),spot);
	ROUGHNESS=.96;
	SPECULAR=.12;
}
