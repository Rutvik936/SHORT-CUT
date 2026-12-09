shader_type spatial;
render_mode cull_disabled;
varying vec3 world_p;
void vertex(){ world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	float lobby=1.0-smoothstep(2.40,2.87,world_p.y);
	float selected=step(.49,fract(floor(world_p.x*.51)*.379+floor(world_p.y*.37)*.193));
	float glow=max(lobby*.84,selected*.50);
	float story=fract((world_p.y-.12)/2.79);
	float ceiling=smoothstep(.71,.79,story)*(1.0-smoothstep(.92,.97,story));
	float strip=(1.0-smoothstep(.022,.067,abs(story-.745)))*smoothstep(.1,.26,fract(world_p.x*.52));
	float counter=1.0-smoothstep(.015,.065,abs(story-.40));
	ALBEDO=mix(vec3(.065,.105,.17),vec3(.17,.105,.050),glow);
	ROUGHNESS=.255;
	METALLIC=.19;
	SPECULAR=.64;
	EMISSION=vec3(.50,.21,.062)*glow*(.17+.60*ceiling+1.00*strip-.10*counter);
}
