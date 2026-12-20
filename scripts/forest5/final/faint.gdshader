shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture,filter_linear_mipmap;
uniform float drift;
void fragment(){
	vec2 uv=SCREEN_UV;
	float blur=drift*(2.6+1.4*length(uv-0.5));
	COLOR=vec4(textureLod(screen,uv,blur).rgb,1.);
}