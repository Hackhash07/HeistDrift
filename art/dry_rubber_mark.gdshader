shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float trail_time=0.0;
varying vec2 world_xz;
varying vec3 transverse;
varying vec4 mark_data;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void vertex() {
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
	transverse=normalize((MODEL_MATRIX*vec4(0,0,1,0)).xyz);
	mark_data=INSTANCE_CUSTOM;
}
void fragment() {
	// Soft, broken rubber transfer. A slight central compression/normal
	// ramp is an optical shallow wear detail, not a displaced collision mesh.
	float side=abs(UV.y-0.5)*2.0;
	float grain=hash21(floor(world_xz*95.0));
	float broken=hash21(floor(world_xz*19.0));
	float band=1.0-smoothstep(0.69+0.08*broken,1.0,side);
	float tread=0.81+0.19*grain;
	float center=1.0-smoothstep(0.0,0.9,side);
	ALBEDO=mix(vec3(0.012,0.011,0.010),vec3(0.004),center*0.55)*tread;
	float tip=min(UV.x,1.0-UV.x);
	float join=smoothstep(0.0,0.012,tip);
	float fade=1.0-smoothstep(5.0,13.0,trail_time-mark_data.z);
	ALPHA=fade*mark_data.x*band*(0.64+0.24*broken)*join;
	ROUGHNESS=0.91;
	SPECULAR=0.13;
	float slope=sign(UV.y-0.5)*sin(side*3.14159265)*0.012*mark_data.x;
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(transverse*slope,0.0)).xyz);
}
