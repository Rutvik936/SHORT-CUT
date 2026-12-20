shader_type spatial;
uniform sampler2D mortar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
uniform vec3 paint : source_color = vec3(.70,.64,.55);
uniform bool perimeter = false;
uniform bool joints = true;
varying vec3 p;
varying vec3 n;
void vertex(){ p=VERTEX; n=NORMAL; }
void fragment(){
	vec2 wall = vec2(abs(n.x)>.6 ? p.z:p.x,p.y);
	vec2 st = abs(n.y)>.7?p.xz:wall;
	float noise=texture(grit,st*.58).r;
	float grain=texture(mortar,st*.33).r;
	float wash=texture(mortar,st*vec2(.34,.082)).g;
	float rain=texture(grit,st*vec2(.37,.024)).g;
	float seam=0.;
	if(joints) {
		vec2 line=abs(fract((wall+vec2(0.,.47))/vec2(2.1714,1.25)+.5)-.5);
		seam=1.-smoothstep(.001,.009,min(line.x,line.y));
	}
	float base = smoothstep(.03,.68+.23*rain,p.y);
	float wear = clamp(.47+.56*grain+.24*noise+.27*wash,.65,1.18);
	ALBEDO=paint*wear*(.70+.3*base)*(1.-.27*seam);
	ROUGHNESS = clamp(.68+noise*.31+.08*seam,.65,.97);
	if(perimeter && abs(n.x)>.6){
		// Soft local wall wash directly beneath each of the six existing sconces.
		float dz = abs(p.z-clamp(round((p.z-.5)/3.5),0.,2.)*3.5-.5);
		float fall=1.76-p.y;
		float pool=(1.-smoothstep(.0,.23+.71*max(0.,fall),dz))*smoothstep(-.02,.045,fall)*exp(-1.67*abs(fall));
		EMISSION=ALBEDO*vec3(1.,.86,.65)*pool*1.2;
	}
}
