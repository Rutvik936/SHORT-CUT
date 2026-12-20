shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D dressed : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moulding : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mid_grey : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D warm_grey : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D joints : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slab : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool carved = false;
uniform vec3 origin;
varying vec3 stone;
varying flat float kind;
varying vec3 face;
varying float value;

void vertex() {
	face = NORMAL;
	stone = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin;
	kind = carved ? 3.0 : round(COLOR.g * 255.0);
	value = carved ? 1.0 : COLOR.r;
}

void fragment() {
	vec3 base;
	if (kind == 3.0 || kind == 4.0) base = texture(moulding, UV).rgb;
	else if (kind == 42.0) base = texture(paving, UV).rgb;
	else if (kind == 43.0) base = texture(mid_grey, UV).rgb;
	else if (kind == 44.0) base = texture(warm_grey, UV).rgb;
	else if (kind == 45.0 || kind == 46.0 || kind == 41.0) base = texture(joints, UV).rgb;
	else base = texture(dressed, UV).rgb;

	// Continuous moisture across courses of stone, with finer broken edges.
	vec2 p = vec2(stone.x + stone.z*.69, stone.z*.74 + stone.y);
	float pools = texture(dressed,p*.129).r;
	float grit = texture(dressed,p*.78).g;
	float outside = max(smoothstep(-.05,.26,stone.z),smoothstep(5.35,5.75,abs(stone.x)));
	float base_damp = (1.0 - smoothstep(.08,1.08,stone.y)) * outside;
	float wet = smoothstep(.223,.345,pools*.78+grit*.22+.042*base_damp);
	bool recessed = kind == 45. || kind == 46. || kind == 41. || kind == 27.;
	if (recessed) wet = 0.;
	bool floor_slab = kind >= 42. && kind <= 44.;
	float moss = base_damp * smoothstep(.282,.39,grit*.74+pools*.26);
	// The courtyard slabs have nine courses. Damp growth follows their
	// joints and thickens at the parapet, fading out on the main walkway.
	if ((floor_slab || recessed) && abs(stone.y) < .015 && stone.z > .05 && stone.z < 8.) {
		float rim = max(smoothstep(6.1,8.8,abs(stone.x)),smoothstep(6.,7.92,stone.z));
		float joint = abs(fract(stone.z*1.125+.5)-.5);
		float seam = 1. - smoothstep(.003,.052,joint);
		float patches = smoothstep(.074,.089,.62*grit+.38*pools+.005*rim+.009*seam);
		moss = patches * (.64+.18*rim+.18*seam) * smoothstep(.65,2.1,abs(stone.x));
	} else if (floor_slab) {
		moss = 0.;
	}
	float luma = dot(base,vec3(.3,.55,.15));
	vec3 basalt = mix(base,vec3(luma)*vec3(1.,.98,.96),.56);
	vec3 growth = floor_slab ? vec3(.137,.218,.07) : vec3(.126,.181,.078);
	ALBEDO = mix(basalt,growth,moss*.76)*value*mix(.89,.71,wet);
	METALLIC = 0.;
	ROUGHNESS = mix(clamp(.59+grit*.31,.55,.75),clamp(.26+grit*.26,.22,.39),wet);
	SPECULAR = recessed ? .03 : mix(.51,.61,wet);
	NORMAL_MAP = (kind >= 42. && kind <= 44.) ? texture(slab,UV).rgb : texture(grain,UV).rgb;
	NORMAL_MAP_DEPTH = floor_slab ? mix(.39,.28,wet) : mix(.68,.46,wet);
	if (floor_slab) ROUGHNESS = max(.26,ROUGHNESS-.034);
	// The horizontal returns between the front courses are recessed from
	// direct light. Suppress specular pinholes from the shadowless room pools.
	if (!carved && abs(stone.x)>1.64 && stone.z <= .001 && stone.z > -.071 &&
			stone.y > .6 && abs(face.z)<.7) {
		SPECULAR = 0.;
		ALBEDO *= .24;
		ROUGHNESS = .87;
	}
}