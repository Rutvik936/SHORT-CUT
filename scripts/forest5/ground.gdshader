shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D floor_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D mineral : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D basalt_map : repeat_enable, filter_linear_mipmap;
uniform bool stone;
uniform vec3 ports[4];
varying vec3 offset;
varying float blend;
varying vec3 p;
varying vec3 axis;

void vertex() {
	// World scale for the scattered, differently stretched basalt meshes.
	p = stone ? mat3(MODEL_MATRIX) * VERTEX : VERTEX;
	offset = vec3(0.);
	blend = 0.;
	if (!stone) {
		for (int i=0; i<4; i++) {
			vec2 d = abs(VERTEX.xz - ports[i].xz);
			if (max(d.x,d.y) < 14.) {
				offset = ports[i];
				blend = 1.-smoothstep(8.,13.,max(d.x,d.y));
			}
		}
	}
	axis = stone ? normalize(MODEL_NORMAL_MATRIX * NORMAL) : NORMAL;
}

// Match texture phase around each bend, without stretching the repeating maps.
vec2 phase(vec2 v){return (fract(v+.5)-.5)*blend;}
void fragment() {
	vec3 n = normalize(axis);
	vec2 uv = p.xz * .295;
	vec2 shift=offset.xz*.295;
	vec3 cover = texture(grass, uv * .57 - phase(shift*.57) + vec2(.35,.76), .85).rgb;
	vec3 litter = texture(floor_map, uv - phase(shift) + .06 * cover.rg, .72).rgb;
	float patch = texture(floor_map, uv.yx * .27 - phase(shift.yx*.27), 2.).g;
	float path = smoothstep(.08, .94, COLOR.r + .37 * (patch - .31));
	float grains = texture(mineral, uv * 1.22 - phase(shift*1.22), .55).r;
	float variation = .72 + .50 * patch + .35 * (grains - .32);
	vec3 soil = vec3(.215, .169, .132) * variation;
	vec3 duff = mix(soil, litter * vec3(.59, .53, .44), .29 + .39 * (1. - path));
	vec3 humus = cover * vec3(.33, .36, .275) + vec3(.033, .026, .017);
	vec3 base = mix(humus, duff, path) * (.72 + .32 * COLOR.g);
	float rock = stone ? 1. : smoothstep(.025, .95, COLOR.b + (patch-.38)*.4);
	// Project on all three axes to avoid long streaks on vertical cuts.
	if (rock > .001) {
		vec3 w = n*n;
		w *= w;
		w /= dot(w,vec3(1.));
		vec3 q = p * .258;
		q.y *= 1.67;
		q.y += .12 * q.x - .16 * q.z;
		vec3 delta = offset * .258;
		delta.y = 1.67*delta.y+.12*delta.x-.16*delta.z;
		q -= blend*(fract(delta+.5)-.5);
		vec3 detail = texture(basalt_map,q.zy,.46).rgb * w.x
			+ texture(basalt_map,q.xz,.46).rgb * w.y
			+ texture(basalt_map,q.xy,.46).rgb * w.z;
		float seam = smoothstep(.025,.146,detail.b);
		float moss = smoothstep(.40, .78, .65*detail.g + .17*n.y + .51*cover.g);
		vec3 basalt = mix(vec3(.107,.113,.12),vec3(.14,.115,.096),smoothstep(.18,.78,detail.g));
		basalt = mix(basalt, vec3(.079,.094,.061), moss);
		float shade = (.55 + .61*detail.r + .35*detail.g + .20*grains) * (.66+.34*seam);
		base = mix(base, basalt * shade, rock);
		// Use variation in the baked ridges for a shallow relief response to the LED.
		vec3 dx=dFdx(VERTEX);
		vec3 dy=dFdy(VERTEX);
		vec3 sx=cross(dy,NORMAL);
		vec3 sy=cross(NORMAL,dx);
		float det=dot(dx,sx);
		vec3 grad=dFdx(shade)*sx + dFdy(shade)*sy;
		NORMAL=normalize(NORMAL-.007*rock*sign(det)*grad/max(abs(det),.0000001));
	}
	ALBEDO = base * (.95 + .05 * max(0., n.y));
	ROUGHNESS = .985;
	SPECULAR = 0.;
}
