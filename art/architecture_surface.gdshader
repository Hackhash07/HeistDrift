shader_type spatial;
render_mode cull_back;

// Original procedural masonry finish. The paint remains physically shaded;
// joint courses and fine weather staining are surface detail, not emissive art.
uniform vec3 tint : source_color = vec3(0.4,0.4,0.4);
uniform int pattern = 0; // concrete, cut stone, brick
varying vec3 world;
varying vec3 axis;

float h2(vec2 p) {
	vec3 h = fract(vec3(p.xyx)*vec3(0.1031,0.1030,0.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float field(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(h2(i),h2(i+vec2(1.0,0.0)),f.x),mix(h2(i+vec2(0.0,1.0)),h2(i+vec2(1.0,1.0)),f.x),f.y);
}
void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	axis=normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment() {
	bool top=abs(axis.y)>0.8;
	vec2 uv=top ? world.xz : vec2(abs(axis.x)>abs(axis.z) ? world.z : world.x,world.y);
	float close_detail=1.0-smoothstep(12.0,66.0,length(CAMERA_POSITION_WORLD-world));
	float blotch=field(uv*0.73);
	float grain=h2(floor(uv*35.0));
	float streak=field(uv*vec2(2.9,0.14));
	float value=0.87+0.23*blotch+0.13*close_detail*(grain-0.5);
	value*=1.0-0.17*smoothstep(0.52,0.88,streak)*(1.0-smoothstep(1.0,12.0,world.y));
	if (!top && pattern>0) {
		vec2 step_size = pattern==2 ? vec2(0.36,0.18) : vec2(1.18,0.47);
		float row=floor(uv.y/step_size.y);
		vec2 brick=fract(vec2(uv.x/step_size.x+0.5*mod(row,2.0),uv.y/step_size.y));
		float seam=min(min(brick.x,1.0-brick.x),min(brick.y,1.0-brick.y));
		float grout=(1.0-smoothstep(0.022,0.065,seam))*close_detail;
		value*=1.0-0.32*grout;
		value*=0.94+0.12*h2(floor(vec2(uv.x/step_size.x+0.5*mod(row,2.0),row)));
	}
	ALBEDO=tint*value;
	ROUGHNESS=clamp(0.74+0.17*(blotch-0.5),0.58,0.92);
	METALLIC=0.02;
}
