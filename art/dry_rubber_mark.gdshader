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
	float fine=1.0-smoothstep(0.006,0.022,length(fwidth(world_xz)));
	float grain=mix(0.5,hash21(floor(world_xz*95.0)),fine);
	float broken=mix(0.5,hash21(floor(world_xz*19.0)),1.0-smoothstep(0.018,0.070,length(fwidth(world_xz))));
	float band=1.0-smoothstep(0.69+0.08*broken,1.0,side);
	// Longitudinal compression streaks, with the contact edges worn and
	// antialiasing at grazing view. No painted repeated road pattern.
	float stripes=0.5+0.5*sin(UV.y*58.0+1.7*broken);
	float streak=mix(0.5,stripes,1.0-smoothstep(0.015,0.045,abs(fwidth(UV.y))));
	float tread=(0.83+0.17*grain)*mix(0.87,1.09,streak);
	float center=1.0-smoothstep(0.0,0.9,side);
	ALBEDO=mix(vec3(0.012,0.011,0.010),vec3(0.004),center*0.55)*tread;
	float tip=min(UV.x,1.0-UV.x);
	float join=smoothstep(0.0,0.012,tip);
	float fade=1.0-smoothstep(5.0,13.0,trail_time-mark_data.z);
	ALPHA=fade*mark_data.x*band*(0.63+0.27*broken)*mix(0.73,1.0,center)*join;
	ROUGHNESS=mix(0.72,0.91,center);
	SPECULAR=0.13;
	float slope=sign(UV.y-0.5)*sin(side*3.14159265)*0.012*mark_data.x;
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(transverse*slope,0.0)).xyz);
}
