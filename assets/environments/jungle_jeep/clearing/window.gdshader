shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pitting : repeat_enable, filter_linear_mipmap;
uniform sampler2D canopy : source_color, repeat_enable,filter_linear_mipmap;
varying vec3 point;
void vertex(){point=VERTEX;}
void fragment(){
	vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
	vec2 xy=vec2(point.x+point.z,point.y);
	vec4 film=texture(pitting,xy*1.8);
	vec4 branch=texture(canopy,ray.xy*.52+ray.zy*.24);
	float grazing=pow(1.-abs(dot(NORMAL,VIEW)),3.);
	float dirt=smoothstep(.61,.78,film.b);
	float sky=(1.-branch.a*.68)*smoothstep(-.4,.63,ray.y);
	ALBEDO=mix(vec3(.052,.064,.065),vec3(.21,.181,.149),dirt);
	EMISSION=vec3(.082,.132,.176)*(.35+grazing)*sky;
	ROUGHNESS=.29+dirt*.49;
	SPECULAR=.27;
}
