shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec3 tungsten : source_color = vec3(1., .765, .51);
uniform vec3 fluorescent : source_color = vec3(.76,.86,.92);
uniform float room_energy : hint_range(0.,2.) = 0.91;
varying vec3 pos;
void vertex() { pos=VERTEX; }

float patch(vec2 p, vec2 half_size) {
	vec2 d = abs(p)-half_size;
	return 1.-smoothstep(-.012,.012,max(d.x,d.y));
}

void fragment() {
	// Glass in the imported office is batched. Use the actual lintels and bay pitch.
	// The imported glass batch also includes panes of the retired display cars.
	if (pos.z > -2.9) discard;
	bool lobby = pos.z > -3.2;
	bool side = abs(pos.x)>9.;
	float x = side ? pos.z+7. : pos.x;
	float row = floor((pos.y-1.)/2.5);
	float pitch = side ? 1.8 : 2.1714;
	float col = floor(x / pitch + (side ? .5 : 0.));
	float u = x-(col+(side ? 0. : .5))*pitch;
	float v = pos.y-(2.+2.5*row);
	vec2 uv = lobby ? vec2(pos.x, pos.y-1.7) : vec2(u,v);
	vec2 half_size = lobby ? vec2(2.45,1.43) : vec2(side?.64:.74,.89);
	vec3 ray = normalize(pos-(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz);
	vec2 slope = side ? ray.zy/max(.09,abs(ray.x)) : ray.xy/max(.09,abs(ray.z));
	float seed = fract((col+3.)*.618+row*.413);
	float occupied = lobby ? 1. : step(.32,seed);
	vec3 lamp = lobby ? tungsten : mix(tungsten,fluorescent,step(.55,seed));
	// Project a recessed room onto the glazing, including ceiling lights and blind slats.
	vec2 size = half_size+vec2(lobby?.39:.62,.27);
	vec2 plane = (size-sign(slope)*uv)/max(abs(slope),vec2(.001));
	float depth = min(3.8,min(plane.x,plane.y));
	vec2 wall = uv+depth*slope;
	float ceiling = step(size.y-.005,wall.y);
	float floor_mask = step(wall.y,-size.y+.01);
	float panel = patch(vec2(mod(wall.x+.84,1.68)-.84,mod(depth+.11,1.45)-.73),vec2(.48,.14))*ceiling;
	float lit = (.31+.16*wall.y+.08*cos(wall.x*3.1+depth*1.6))*(1.-.58*floor_mask);
	lit += panel*.79 + .09*ceiling;
	vec2 desk = uv+slope*(lobby?2.23:1.07);
	desk.x += seed*.52;
	float monitor = patch(vec2(mod(desk.x+.64,1.28)-.64,desk.y+.27),vec2(.265,.19));
	float desk_mask = max(monitor,step(desk.y,-.51));
	if (lobby) {
		// Recessed oak reception counter with a single display and a lit plinth.
		lit *= .76+.046*cos(30.*wall.x);
		float counter = patch(desk-vec2(.45,-.92),vec2(1.58,.58))*step(2.23,depth);
		float wood = .16+.022*sin(desk.x*47.)+.24*step(-.415,desk.y);
		lit = mix(lit,wood,counter);
		lit *= 1.-.79*patch(desk-vec2(.81,-.185),vec2(.24,.155))*step(2.23,depth);
	} else {
		lit *= 1.-.73*desk_mask*step(1.07,depth);
		lit *= .85+.15*smoothstep(-.2,.4,wall.y);
	}
	float blind = smoothstep(.3+seed*.51,.33+seed*.51,uv.y)*float(!lobby);
	lit = mix(lit,.28+.065*sin(uv.y*95.),blind);
	float frame = smoothstep(0.,.055,min(half_size.x-abs(uv.x),half_size.y-abs(uv.y)));
	float fresnel=pow(1.-abs(dot(normalize(NORMAL),VIEW)),3.);
	vec3 reflected=mix(vec3(.036,.061,.093),vec3(.204,.261,.337),smoothstep(-.14,.7,ray.y));
	reflected *= .67+.33*smoothstep(.01,.18,abs(fract(ray.x*3.+pos.x*.115)-.5));
	float level = occupied*room_energy*(lobby?1.07:.62+seed*.29);
	// Reflect the opposite frontage and bands of windows in the tinted glass.
	vec2 opposite = ray.xy/max(.32,abs(ray.z));
	float roof = .26+.045*floor(2.*cos(opposite.x*8.));
	vec2 windows=fract(opposite*vec2(11.,9.));
	float glazing=patch(windows-.5,vec2(.27,.30));
	reflected += step(opposite.y,roof)*vec3(.079,.087,.096)*(.23+glazing);
	if(lobby){
		float etch = patch(vec2(0.,uv.y+.21),vec2(1.,.052));
		etch+=patch(vec2(0.,uv.y+.303),vec2(1.,.011));
		reflected += vec3(.37,.41,.46)*etch;
	}
	ALBEDO = (lamp*lit*level*(1.-.7*fresnel)+reflected*(.72+fresnel-occupied*.13))*(.29+.71*frame);
}
