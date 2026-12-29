shader_type spatial;
render_mode cull_back;
// Original bank geometry already contains the source Clouds displacement.
// A new unbranded procedural wet gravel/earth finish replaces the source's
// uncertain tutorial photo texture. Fine irregular grain, not stripes.
varying vec3 world_p;
varying float height_p;
float hash21(vec2 v) {
	vec3 p=fract(vec3(v.xyx)*0.1031);
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float noise21(vec2 v) {
	vec2 i=floor(v), f=fract(v);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	height_p=VERTEX.y;
}
void fragment() {
	vec2 p=world_p.xz;
	float stones=noise21(p*7.5);
	float soil=noise21(p*1.55);
	float wet=1.0-smoothstep(0.24,0.63,height_p);
	vec3 earth=mix(vec3(0.090,0.072,0.052),vec3(0.235,0.197,0.146),soil);
	vec3 gravel=mix(vec3(0.15,0.135,0.11),vec3(0.31,0.28,0.22),stones);
	float gravel_mix=smoothstep(0.40,0.74,stones)*0.64;
	ALBEDO=mix(earth,gravel,gravel_mix)*(1.0-0.31*wet);
	ROUGHNESS=mix(0.91,0.52,wet*0.75);
	SPECULAR=0.28;
}
