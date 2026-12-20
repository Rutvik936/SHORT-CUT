shader_type spatial;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform sampler2D contact_map : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D aggregate : repeat_enable, filter_linear_mipmap;
uniform bool night_paving = false;
uniform bool weather_enabled = false;
uniform bool contact_enabled = false;
varying vec3 world_p;
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec3 p=world_p;
	vec2 baked=texture(contact_map,(p.xz+vec2(12.2,10.2))/vec2(24.4,22.8)).rg;
	float age=baked.g;
	float change=weather_enabled ? mix(.89,1.05,age) : 1.0;
	float damp=weather_enabled ? smoothstep(.49,.83,age) : 0.0;
	float contact=contact_enabled ? baked.r : 1.0;
	ALBEDO=texture(albedo_map,UV).rgb*tint.rgb*change*mix(.84,1.0,contact);
	ROUGHNESS=mix(.83,.69,damp);
	NORMAL_MAP=texture(normal_map,UV).rgb;
	NORMAL_MAP_DEPTH=.68;
	if (night_paving){
		// Small-scale aggregate and worn mortar break up the regular paver seams.
		float grain=texture(aggregate,p.xz*.81).r;
		float stain=texture(aggregate,p.xz*.096).r;
		ALBEDO=(ALBEDO*.82+vec3(.063,.059,.052))*(.63+.68*grain+.37*stain);
		NORMAL_MAP_DEPTH=.42;
		ROUGHNESS=clamp(.72+grain*.26-.19*damp,.54,.94);
	}
	AO=contact;
	AO_LIGHT_AFFECT=.28;
}
