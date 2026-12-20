shader_type canvas_item;
uniform sampler2D scene: hint_screen_texture, filter_linear_mipmap;
uniform float elapsed;
void fragment(){
	float opening=smoothstep(4.,6.,elapsed)*(1.-smoothstep(6.13,6.32,elapsed)+smoothstep(6.34,6.73,elapsed));
	float lid=abs(UV.y-.5)+.19*pow(abs(UV.x-.5),2.);
	float light=smoothstep(lid,lid+.055,.625*opening);
	vec3 image=textureLod(scene,SCREEN_UV,4.2*(1.-smoothstep(4.1,8.,elapsed))).rgb;
	COLOR=vec4(image*light,1.);
}