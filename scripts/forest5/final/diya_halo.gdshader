shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform float strength;
uniform vec3 tint:source_color;
varying float view_factor;
void vertex(){
	vec4 view=MODELVIEW_MATRIX[3];
	// Depth-tested haze follows the source. Never draw a flare over the player.
	view_factor=smoothstep(.72,2.7,-view.z)*(1.-smoothstep(42.,68.,-view.z));
	view.xy+=VERTEX.xy;
	POSITION=PROJECTION_MATRIX*view;
}
void fragment(){
	vec2 point=(UV-.5)*2.;
	float r=dot(point,point);
	float rim=1.-smoothstep(.38,1.,r);
	float haze=exp(-4.4*r)+.65*exp(-31.*r);
	float amount=strength*haze*rim*view_factor;
	if(amount<.001)discard;
	ALBEDO=tint*amount;
	ALPHA=1.;
}
