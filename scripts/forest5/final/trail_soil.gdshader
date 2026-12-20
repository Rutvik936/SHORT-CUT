shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D floor_map:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D grass:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D detail:hint_normal,repeat_enable,filter_linear_mipmap;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec2 uv=local.xz*.305;
	vec3 verge=texture(grass,uv*.57).rgb;
	vec3 litter=texture(floor_map,uv+.05*verge.rg).rgb;
	float patch=texture(floor_map,uv.yx*.22,1.).g;
	float middle=local.x-.63*sin(.22*local.z)-.39*cos(.33*local.z);
	float wear=1.-smoothstep(.48,2.95,abs(middle)+.81*(patch-.34)+.5*(verge.g-.25));
	float grain=dot(litter,vec3(.38,.47,.15));
	float moss=smoothstep(.21,.56,patch+.31*verge.g-.31*wear);
	vec3 brown=mix(vec3(.064,.046,.032),vec3(.339,.243,.164),grain);
	vec3 green=mix(vec3(.026,.05,.035),vec3(.136,.225,.115),grain);
	vec3 soil=mix(brown,green,moss)+.054*litter;
	float shade=(.73+.33*COLOR.g)*(.76+.63*patch);
	float flecks=texture(floor_map,uv*.47+.05*verge.rg,1.).g;
	float pool=smoothstep(.22,.74,flecks+.28*patch)*.35;
	vec3 floor_tint=mix(soil,.031+verge*vec3(.17,.254,.166),.69*(1.-wear));
	float contact=mix(.52,1.,COLOR.a)*mix(.7,1.,wear);
	float fade=smoothstep(26.,34.,-local.z);
	vec3 old_soil=mix(.033+verge*vec3(.33,.36,.275),mix(vec3(.215,.169,.132),litter*vec3(.59,.53,.44),.29),COLOR.r);
	ALBEDO=mix(old_soil,floor_tint*shade*contact*(.595+pool)+vec3(.009,.011,.01),fade);
	// Low reflected skylight retains wet leaf detail in the deepest shade.
	EMISSION=fade*contact*(vec3(.009,.013,.014)+floor_tint*(.053+.066*wear));
	NORMAL_MAP=texture(detail,uv).rgb;
	NORMAL_MAP_DEPTH=.55;
	ROUGHNESS=.86+.13*patch;
	SPECULAR=.095;
}
