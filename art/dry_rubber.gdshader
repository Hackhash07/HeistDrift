shader_type spatial;
render_mode cull_disabled;
// Existing authored LaFerrari tire geometry remains; this material adds
// subtle rubber roughness, longitudinal grooves and micro-siping only.
varying vec3 local_pos;
void vertex(){
	local_pos=VERTEX;
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	// Millimetre-scale contact patch squash; only tire vertices, not alloy rim.
	float lift=max(0.0,0.008-world.y);
	VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(0.0,lift,0.0);
}
float slot(float d,float width){
	return 1.0-smoothstep(width,width+0.002,abs(d));
}
void fragment(){
	float radius=length(local_pos.xy);
	float tread=smoothstep(0.315,0.36,radius)*(1.0-smoothstep(0.15,0.183,abs(local_pos.z)));
	float groove=clamp(slot(local_pos.z,0.0045)+slot(abs(local_pos.z)-0.065,0.0045)+slot(abs(local_pos.z)-0.127,0.003),0.0,1.0);
	float rotation=atan(local_pos.y,local_pos.x);
	float siping=1.0-smoothstep(0.035,0.075,abs(sin(rotation*43.0+local_pos.z*24.0+sin(local_pos.z*19.0))));
	float micro=sin(rotation*123.0+local_pos.z*885.0)*sin(rotation*78.0-local_pos.z*675.0)*0.5+0.5;
	float wear=mix(1.0,0.53,tread*clamp(groove+siping*0.40,0.0,1.0));
	ALBEDO=vec3(0.025,0.026,0.027)*wear*(0.91+micro*0.16);
	ROUGHNESS=mix(0.84,0.70,tread*(1.0-groove));
	SPECULAR=0.28;
}
