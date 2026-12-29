shader_type spatial;
render_mode cull_back;
#include "res://art/facade.gdshaderinc"
varying vec3 world;
varying vec3 axis;
void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	axis = normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment() {
	vec3 c = abs(axis.y)>0.8 ? vec3(0.032,0.054,0.105) : facade(world,abs(axis.x)>0.5);
	// Lit concrete/glass, warm window emission retained. No flat unshaded shell.
	ALBEDO = clamp(c*1.45+vec3(0.023,0.025,0.033),vec3(0.018),vec3(0.34));
	EMISSION = max(c-vec3(0.055),vec3(0.0))*0.9;
	ROUGHNESS = 0.63;
	METALLIC = 0.08;
}
