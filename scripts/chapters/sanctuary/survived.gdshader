shader_type canvas_item;
render_mode unshaded;

void fragment() {
	// Keep the central illustration square, and dissolve its edges into out-of-focus trees.
	float aspect=SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
	float x=(UV.x-.5)*aspect;
	vec2 uv=vec2(.5+x,UV.y+.075);
	float edge=smoothstep(.34,.5,abs(x));
	vec3 art=textureLod(TEXTURE,uv,edge*3.).rgb;
	vec3 trees=textureLod(TEXTURE,vec2(.5+x*.53,UV.y*.59+.32),3.0).rgb;
	vec3 ink=vec3(.022,.053,.043);
	float sides=smoothstep(.28,.83,abs(x));
	float base=smoothstep(.44,.855,UV.y);
	vec3 scene=mix(art,trees*.48,edge);
	COLOR.rgb=mix(ink,scene,(1.-sides)*(1.-base));
}