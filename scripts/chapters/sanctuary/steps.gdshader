shader_type spatial;
render_mode cull_disabled;
uniform sampler2D skin : source_color;
uniform sampler2D detail : hint_normal;
uniform sampler2D rough;
uniform vec2 step_pair;
uniform float voice;
void vertex() {
	// The imported priest faces local -X. Keep the dhoti continuous across the centre seam.
	float side = smoothstep(-.035,.035,VERTEX.z)*2.-1.;
	float leg = 1.-smoothstep(.13,.489,VERTEX.y);
	VERTEX.x -= step_pair.x*leg*side*.109;
	VERTEX.y += max(0.,side*step_pair.y)*leg*.041;
	float lip=1.-smoothstep(.0,1.,length((VERTEX-vec3(-.091,.881,0.))*vec3(80.,105.,68.)));
	VERTEX.y-=.002*voice*lip;
}
void fragment(){
	ALBEDO=texture(skin,UV).rgb;
	ROUGHNESS=texture(rough,UV).g;
	NORMAL_MAP=texture(detail,UV).rgb;
	NORMAL_MAP_DEPTH=.68;
}