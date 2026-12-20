shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
void vertex(){
	MODELVIEW_MATRIX=VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0]*length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1]*length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float feather=clamp(1.-dot(p,p),0.,1.);
	ALBEDO=vec3(.39,.313,.243);
	ALPHA=.24*feather*feather;
}
