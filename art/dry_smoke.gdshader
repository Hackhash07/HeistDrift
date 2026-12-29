shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D puff_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying vec4 puff_data;

void vertex() {
	puff_data=INSTANCE_CUSTOM;
	// World-space puffs face the camera but retain their physical scale.
	vec3 right=INV_VIEW_MATRIX[0].xyz*length(MODEL_MATRIX[0].xyz);
	vec3 up=INV_VIEW_MATRIX[1].xyz*length(MODEL_MATRIX[1].xyz);
	vec3 toward=INV_VIEW_MATRIX[2].xyz;
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(right,0.0),vec4(up,0.0),vec4(toward,0.0),MODEL_MATRIX[3]);
}

void fragment() {
	float angle=puff_data.w*6.2831853;
	vec2 local=UV-vec2(0.5);
	local=mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*local+vec2(0.5);
	vec2 edge=min(local,1.0-local);
	float inside=smoothstep(0.0,0.045,min(edge.x,edge.y));
	float variant=floor(puff_data.z*3.0+0.5);
	vec2 tile=vec2(mod(variant,2.0),floor(variant/2.0));
	vec2 atlas_uv=(tile+clamp(local,vec2(0.015),vec2(0.985)))*0.5;
	float density=texture(puff_atlas,atlas_uv).a*inside;
	// Soft particle intersection with real depth; smoke does not draw a
	// hard card edge through the tire, road or car body (reverse-Z depth).
	float raw=texture(scene_depth,SCREEN_UV).r;
	// WebGL Compatibility uses NDC Z in [-1,1], Forward+ uses [0,1].
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 scene_view=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,raw*2.0-1.0,1.0);
	#else
		vec4 scene_view=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,raw,1.0);
	#endif
	float opaque_depth=-scene_view.z/max(0.00001,scene_view.w);
	float own_depth=-VERTEX.z;
	float soft=smoothstep(0.0,0.24,opaque_depth-own_depth);
	vec3 fresh=vec3(0.62,0.65,0.67);
	vec3 diffused=vec3(0.81,0.83,0.84);
	ALBEDO=mix(fresh,diffused,puff_data.y*0.65)*mix(0.90,1.0,density);
	ALPHA=density*puff_data.x*soft;
}
