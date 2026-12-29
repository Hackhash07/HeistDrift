shader_type spatial;
render_mode cull_disabled;
// The underlying geometry is baked from the source Blender Ocean. Add
// small moving ripples to its true normals, not repeating colored stripes.
varying vec2 river_m;
varying vec3 right_world;
varying vec3 flow_world;
void vertex() {
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	right_world=normalize((MODEL_MATRIX*vec4(1.0,0.0,0.0,0.0)).xyz);
	flow_world=normalize((MODEL_MATRIX*vec4(0.0,0.0,1.0,0.0)).xyz);
	river_m=vec2(dot(world,right_world),dot(world,flow_world));
	float surge=sin(river_m.x*1.1+river_m.y*0.55-TIME*1.13);
	float chop=sin(river_m.x*1.7-river_m.y*0.91+TIME*0.8);
	VERTEX.y+=0.012*surge+0.005*chop;
}
void fragment() {
	vec2 p=river_m;
	// Multi-directional, advecting and phase-warped wave slopes. No
	// large amplitude albedo modulation; reflection comes from lighting.
	float phase=sin(dot(p,vec2(0.41,0.82))-TIME*0.61);
	float a=dot(p,vec2(5.3,1.45))-TIME*3.2+phase*1.15;
	float b=dot(p,vec2(-2.8,3.9))-TIME*2.8+sin(p.y*0.77+p.x*0.39)*1.3;
	float c=dot(p,vec2(10.2,-4.3))+TIME*4.1+sin(p.x*1.21-p.y*0.62);
	vec2 slope=vec2(0.094,0.035)*cos(a)+vec2(-0.052,0.071)*cos(b)+vec2(0.038,-0.016)*cos(c);
	vec3 perturb=right_world*slope.x+flow_world*slope.y;
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(perturb,0.0)).xyz);
	float facing=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0);
	float fresnel=pow(1.0-facing,4.0);
	// Muddy water below, cool overcast reflection at grazing angles.
	ALBEDO=mix(vec3(0.055,0.043,0.029),vec3(0.075,0.088,0.096),fresnel*0.70);
	METALLIC=0.0;
	ROUGHNESS=clamp(0.15+0.035*phase+0.025*cos(c),0.095,0.23);
	SPECULAR=0.45;
	EMISSION=vec3(0.0018,0.0022,0.0028)*fresnel;
}
