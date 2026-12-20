shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float speed;
uniform float storm;
uniform vec2 drift;
varying float shine;
void vertex(){
	vec3 seed = INSTANCE_CUSTOM.xyz;
	float wind = 1.28 + sin(TIME*0.78)*0.63;
	vec3 v = vec3(wind,-13.0+seed.z*4.,speed);
	vec3 p = fract(seed+vec3(drift.x,v.y*TIME,drift.y)/vec3(15.,8.,17.))*vec3(15.,8.,17.)-vec3(7.5,2.,16.);
	vec3 tip = v * (0.008+seed.y*.009) * VERTEX.y;
	VERTEX = p + tip + vec3(VERTEX.x*.009,0.,0.);
	shine = (0.18+0.29*seed.x)*smoothstep(0.,.95,-p.z)*smoothstep(0.,.23,p.y);
}
void fragment(){
	ALBEDO=vec3(.49,.58,.66);
	ALPHA=shine*(1.-abs(UV.y*2.-1.))*smoothstep(0.,.4,storm);
}
