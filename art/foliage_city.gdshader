shader_type spatial;
render_mode cull_disabled;
// Applied only to actual imported source leaf surfaces. Bark remains its
// own material, preserving the source mesh's branch/leaf distinction.
uniform bool shrub = false;
uniform vec3 leaf_color : source_color = vec3(0.22,0.42,0.12);
varying vec3 world_shape;
float leaf_hash(vec3 p) {
	p=fract(p*0.1031);
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
void vertex() {
	world_shape=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float flex=smoothstep(0.4,2.8,VERTEX.y);
	if(shrub) flex=smoothstep(0.05,0.45,VERTEX.y);
	VERTEX.x+=sin(TIME*1.12+world_shape.x*0.19+world_shape.z*0.23)*0.035*flex;
	VERTEX.z+=cos(TIME*1.53+world_shape.z*0.22)*0.019*flex;
}
void fragment() {
	// Irregular fine variations, no large repeating stripes or trunk guess.
	float v=leaf_hash(floor(world_shape*8.0));
	ALBEDO=leaf_color*mix(0.75,1.18,v);
	ROUGHNESS=0.80;
	SPECULAR=0.26;
	RIM=0.13;
	RIM_TINT=0.25;
	BACKLIGHT=ALBEDO*0.15;
}
