shader_type canvas_item;
uniform float closed : hint_range(0.,1.) = 0.;
void fragment(){
	float edge = abs(UV.x-.5)*2.;
	float gap = (1.-closed)*(.522-.087*edge*edge*closed);
	float y = UV.y-.5-.04*closed;
	float lid = smoothstep(gap-.018,gap,abs(y));
	COLOR = vec4(0.,0.,0.,max(lid,smoothstep(.975,1.,closed)));
}
