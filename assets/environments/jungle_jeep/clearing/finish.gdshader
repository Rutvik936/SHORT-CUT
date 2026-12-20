shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pitting : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D enamel : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 paint : source_color = vec3(.41,.375,.275);
uniform float factory_paint = 0.0;
uniform float scale_uv = 1.6;
uniform float metal = .27;
uniform float edge_wear = .17;
varying vec3 pos;
varying vec3 norm;

void vertex(){
	pos=VERTEX;
	norm=NORMAL;
}

void fragment(){
	vec3 a=abs(norm);
	vec2 coord = a.y>max(a.x,a.z) ? pos.xz : (a.x>a.z ? pos.zy : pos.xy);
	vec4 wear=texture(pitting,coord*scale_uv);
	float mottling=texture(pitting,coord*scale_uv*.31+.37).b;
	float edge=1.-max(a.x,max(a.y,a.z));
	float grime=1.-smoothstep(.05,.62,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).y);
	float damage=wear.b + .50*(mottling-.51) + edge*edge_wear + .105*grime;
	vec3 base=mix(paint,texture(enamel,UV).rgb*.52+paint*.57,factory_paint);
	vec3 oxide=mix(vec3(.155,.083,.044),vec3(.46,.234,.104),mottling);
	float chip=smoothstep(.58,.71,damage)*smoothstep(.03,.18,metal);
	float scrape=smoothstep(.83,.95,wear.b)*(1.-smoothstep(.25,.59,wear.a));
	vec3 coat=mix(base,oxide,chip);
	if (paint.r > .52 && abs(pos.z)>.118) {
		// Give the stamped beads an exposed edge and a narrow dirt seam.
		float line=abs(abs(pos.x)-abs(pos.y)-.012);
		float stamp=(1.-smoothstep(.125,.149,abs(pos.x)))*smoothstep(.019,.049,abs(pos.x));
		coat*=1.+stamp*(.39*(1.-smoothstep(.002,.013,line))-.29*(1.-smoothstep(.001,.006,abs(line-.015))));
	}
	if(factory_paint>.5 && pos.z < -1.085 && abs(pos.x+.042)<.318 && pos.y>.515 && pos.y<.923){
		float grille=smoothstep(.23,.30,abs(fract((pos.x+.042)*14.3+.5)-.5));
		coat*=mix(.12,.84,grille);
	}
	coat=mix(coat,vec3(.55,.50,.41),scrape);
	ALBEDO=coat*(.58+.63*mottling+.21*wear.b)*mix(1.,.74,grime);
	METALLIC=mix(metal*(1.-chip*.82),.72,scrape);
	ROUGHNESS=clamp(wear.a+.09*grime+.11*chip+.28*(1.-smoothstep(.03,.18,metal)),.27,.93);
	NORMAL_MAP=vec3(wear.rg,1.);
	NORMAL_MAP_DEPTH=.57;
}


