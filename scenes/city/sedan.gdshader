shader_type spatial;
// Split the existing atlas surface along the driver's window and opening door.
// Coordinates in the imported sedan's mesh space, before the 4.15 m fit.
uniform sampler2D atlas:source_color,filter_linear_mipmap;
uniform bool door_panel=false;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
	bool side=p.x>.21 && p.z>-.126 && p.z<.306 && p.y>-.147 && p.y<.241;
	if(side!=door_panel){discard;}
	if(side && p.y>.051 && p.z<.29-(p.y-.051)*.64 && p.z>-.095){discard;}
	ALBEDO=texture(atlas,UV).rgb*vec3(.86,.91,.97);
	ROUGHNESS=.39;
	METALLIC=.09;
}
